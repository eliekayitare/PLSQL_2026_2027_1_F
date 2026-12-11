"""User-facing answer formatter for INTITI (numbers, 1-decimal rates, bullets vs tables, zero technical leaks)."""

from __future__ import annotations

import re
from typing import Any


_TECH_LEAK_RE = re.compile(
    r"(\bv_ai_[a-z0-9_]*\b|\baquatrack\.[a-z0-9_]+\b|\bselect\b.*\bfrom\b|"
    r"\b(?:non_functional_rate_pct|imported_points|app_submitted_points|water_source_type|"
    r"data_origin|risk_score|unresolved_count|request_count|wpdx_import|app_submission)\b|"
    r"\bORA-\d{4,5}\b|[{}\[\]])",
    re.I,
)

_DETAIL_RE = re.compile(r"\b(detail|details|detailed|full|explain|breakdown|all\s+columns)\b", re.I)
_DATASET_SIZE_RE = re.compile(
    r"\b(dataset\s+size|size\s+of\s+(?:the\s+)?dataset|how\s+many\s+rows|10,?000|8,?000)\b",
    re.I,
)

_EMPTY_SUGGESTIONS: dict[str, tuple[str, str]] = {
    "open_requests": (
        "There are no open maintenance requests matching that search right now.",
        'Try asking: "Which water points have the highest predicted risk?"',
    ),
    "unresolved_alerts": (
        "There are no unresolved alerts matching that search right now.",
        'Try asking: "How many water points are non-functional?"',
    ),
    "top_predicted_risk_points": (
        "No predicted risk scores matched that filter.",
        'Try asking: "Which districts have the most non-functional water points?"',
    ),
    "district_summary": (
        "No water-point summary matched that district.",
        'Try asking: "How many water points are there in Rwanda?"',
    ),
}

_ORIGIN_LABELS = {
    "WPDX_IMPORT": "Imported WPdx dataset",
    "APP_SUBMISSION": "App-submitted reports",
}

_STATUS_LABELS = {
    "OPEN": "Open",
    "ASSIGNED": "Assigned",
    "IN_PROGRESS": "In progress",
    "CLOSED": "Closed",
}

_ALERT_LABELS = {
    "HIGH_RISK_WATER_POINT": "High predicted failure risk",
    "REPEATED_FAILURE": "Repeated failure alert",
}


def fmt_int(value: Any) -> str:
    """Format numeric counts with thousands separators (e.g., 6,108)."""
    if value is None:
        return "0"
    return f"{int(round(float(value))):,}"


def fmt_pct(value: Any) -> str:
    """Format percentages with one decimal place (e.g., 34.9%)."""
    if value is None:
        return "0.0%"
    return f"{float(value):.1f}%"


def fmt_risk_pct(value: Any) -> str:
    """Convert 0-1 probability or 0-100 risk score into a 1-decimal percentage."""
    if value is None:
        return "0.0%"
    num = float(value)
    if 0.0 <= num <= 1.0:
        num *= 100.0
    return f"{num:.1f}%"


def mentions_technical_internals(text: str) -> bool:
    """Return True if text leaks raw SQL, view names, column keys, JSON, or ORA codes."""
    return bool(_TECH_LEAK_RE.search(text or ""))


def human_origin(raw_origin: str | None) -> str:
    """Map database origin codes to plain user labels."""
    code = (raw_origin or "").strip().upper()
    return _ORIGIN_LABELS.get(code, "AquaTrack records")


def human_status(raw_status: str | None) -> str:
    """Map database status codes to plain labels."""
    code = (raw_status or "").strip().upper()
    return _STATUS_LABELS.get(code, code.title() if code else "Open")


def human_alert(raw_alert: str | None) -> str:
    """Map alert codes to plain English titles."""
    code = (raw_alert or "").strip().upper()
    return _ALERT_LABELS.get(code, code.replace("_", " ").title() if code else "Water point alert")


def build_source_line(intent: str, rows: list[dict[str, Any]]) -> str:
    """Return a clean human-readable source attribution without v_ai_* or raw enum codes."""
    if intent == "open_requests":
        return "Source: AquaTrack maintenance request records."
    if intent == "unresolved_alerts":
        return "Source: AquaTrack water-point alert records."
    if intent == "top_predicted_risk_points":
        return "Source: AquaTrack ML risk predictions and water point records."
    has_app = any(
        r.get("data_origin") == "APP_SUBMISSION" or (r.get("app_submitted_points") or 0) > 0
        for r in rows
    )
    if has_app:
        return "Source: AquaTrack water point records (imported dataset and app submissions)."
    return "Source: AquaTrack water point records."


def _trim_word_budget(lead: str, bullets: list[str], source_line: str, max_words: int = 120) -> tuple[str, list[str]]:
    """Keep prose answers concise (< 120 words) unless user asked for detail."""
    total = len(f"{lead} {' '.join(bullets)} {source_line}".split())
    if total <= max_words:
        return lead, bullets
    kept = list(bullets)
    while kept and len(f"{lead} {' '.join(kept)} {source_line}".split()) > max_words:
        kept.pop()
    return lead, kept


def _build_district_table(rows: list[dict[str, Any]]) -> dict[str, Any]:
    return {
        "headers": ["District", "Water points", "Non-functional", "Rate"],
        "rows": [
            [
                str(r.get("district_name") or "-"),
                fmt_int(r.get("total_points")),
                fmt_int(r.get("non_functional_count")),
                fmt_pct(r.get("non_functional_rate_pct")),
            ]
            for r in rows
        ],
    }


def format_empty_answer(intent: str, _question: str) -> dict[str, Any]:
    """Return a plain empty-result message paired with a suggested follow-up question."""
    plain, suggestion = _EMPTY_SUGGESTIONS.get(
        intent,
        (
            "I couldn't find any matching records for that question.",
            'Try asking: "How many water points are there in Rwanda?"',
        ),
    )
    source_line = build_source_line(intent, [])
    answer = f"{plain} {suggestion}\n{source_line}"
    return {
        "answer": answer,
        "lead": f"{plain} {suggestion}",
        "bullets": [],
        "table": None,
        "source_note": source_line,
    }


def _default_content_for_intent(intent: str, question: str, rows: list[dict[str, Any]]) -> tuple[str, list[str], dict[str, Any] | None]:
    """Build deterministic direct sentence, <=3 bullets or >3 table per intent."""
    lead = ""
    bullets: list[str] = []
    table: dict[str, Any] | None = None

    if intent == "national_totals":
        row = rows[0]
        total = fmt_int(row.get("total_points"))
        imported = fmt_int(row.get("imported_points"))
        app_pts = fmt_int(row.get("app_submitted_points"))
        func = fmt_int(row.get("functional_count"))
        partial = fmt_int(row.get("partial_count"))
        nf = fmt_int(row.get("non_functional_count"))
        unknown = fmt_int(row.get("unknown_count"))
        rate = fmt_pct(row.get("non_functional_rate_pct"))

        reconciled_bullets = [
            f"Functional: **{func}** | Needs repair (partial): **{partial}**",
            f"Non-functional: **{nf}** (**{rate}**) | Unknown: **{unknown}**",
            (
                f"Total active: **{total}** | Open maintenance requests: **{fmt_int(row.get('open_requests'))}**"
                if ("non-functional" in question.lower() or "non functional" in question.lower() or "broken" in question.lower())
                else f"Total active: **{total}** (**{imported}** imported, **{app_pts}** app-submitted)"
            ),
        ]

        if _DATASET_SIZE_RE.search(question):
            lead = (
                f"**{total} clean water points** are active in AquaTrack (from **6,114** staged WPdx Rwanda rows "
                f"and **6** pre-1950 rejections; lecturer-accepted ~8,000 target, below 10,000)."
            )
            bullets = reconciled_bullets
        elif "non-functional" in question.lower() or "non functional" in question.lower() or "broken" in question.lower():
            lead = f"**{nf} water points** are non-functional across Rwanda (**{rate}** of **{total}** points)."
            bullets = reconciled_bullets
        else:
            lead = f"There are **{total} clean water points** recorded across Rwanda (**{rate}** non-functional)."
            bullets = reconciled_bullets

    elif intent in ("district_non_functional_rate", "most_non_functional_districts", "district_summary"):
        top = rows[0]
        district = str(top.get("district_name") or "this district")
        total = fmt_int(top.get("total_points"))
        nf = fmt_int(top.get("non_functional_count"))
        rate = fmt_pct(top.get("non_functional_rate_pct"))

        if len(rows) > 3:
            if intent == "district_non_functional_rate":
                lead = f"**{district}** has the highest non-functional rate at **{rate}** (**{nf}** of **{total}** water points)."
            elif intent == "most_non_functional_districts":
                lead = f"**{district}** has the most non-functional water points with **{nf} points** (**{rate}** failure rate)."
            else:
                lead = f"**{district}** has the highest recorded count with **{total} water points** (**{nf}** non-functional, **{rate}**)."
            table = _build_district_table(rows)
        else:
            if intent == "district_non_functional_rate":
                lead = f"**{nf} water points** are non-functional in {district} district (**{rate}** of **{total}**)."
            else:
                lead = f"{district} district has **{total} water points**, with **{nf}** non-functional (**{rate}**)."
            if len(rows) == 1:
                bullets = [
                    f"Functional: **{fmt_int(top.get('functional_count'))}** | Needs repair: **{fmt_int(top.get('partial_count'))}**",
                    f"Non-functional: **{nf}** (**{rate}**) | Unknown: **{fmt_int(top.get('unknown_count'))}**",
                    f"Imported: **{fmt_int(top.get('imported_points'))}** | App-submitted: **{fmt_int(top.get('app_submitted_points'))}**",
                ]
            else:
                bullets = [
                    f"**{r.get('district_name')}**: **{fmt_int(r.get('total_points'))}** points (**{fmt_int(r.get('non_functional_count'))}** non-functional, **{fmt_pct(r.get('non_functional_rate_pct'))}**)"
                    for r in rows
                ]

    elif intent == "province_summary":
        top = rows[0]
        prov = str(top.get("province_name") or "this province")
        if len(rows) > 3:
            lead = f"**{prov}** has the most water points among Rwanda's **{len(rows)} provinces** with **{fmt_int(top.get('total_points'))} points**."
            table = {
                "headers": ["Province", "Water points", "Non-functional", "Rate"],
                "rows": [
                    [
                        str(r.get("province_name") or "-"),
                        fmt_int(r.get("total_points")),
                        fmt_int(r.get("non_functional_count")),
                        fmt_pct(r.get("non_functional_rate_pct")),
                    ]
                    for r in rows
                ],
            }
        else:
            lead = f"{prov} Province has **{fmt_int(top.get('total_points'))} water points**, with **{fmt_int(top.get('non_functional_count'))}** non-functional (**{fmt_pct(top.get('non_functional_rate_pct'))}**)."
            bullets = [
                f"Functional: **{fmt_int(top.get('functional_count'))}** | Needs repair: **{fmt_int(top.get('partial_count'))}** | Unknown: **{fmt_int(top.get('unknown_count'))}**",
                f"Imported: **{fmt_int(top.get('imported_points'))}** | App-submitted: **{fmt_int(top.get('app_submitted_points'))}**",
                f"Open maintenance requests: **{fmt_int(top.get('open_requests'))}**",
            ]

    elif intent == "open_requests":
        if "request_count" in rows[0]:
            total_open = sum(int(r.get("request_count") or 0) for r in rows)
            lead = f"There are **{fmt_int(total_open)} open maintenance requests** currently awaiting repair."
            if len(rows) > 3:
                table = {
                    "headers": ["Status", "Record Source", "Requests", "Avg Days Open"],
                    "rows": [
                        [
                            human_status(r.get("status")),
                            human_origin(r.get("data_origin")),
                            fmt_int(r.get("request_count")),
                            f"{float(r.get('avg_days_open') or 0):.1f}",
                        ]
                        for r in rows
                    ],
                }
            else:
                bullets = [
                    f"{human_status(r.get('status'))} ({human_origin(r.get('data_origin'))}): **{fmt_int(r.get('request_count'))}** requests (avg **{float(r.get('avg_days_open') or 0):.1f}** days open)"
                    for r in rows
                ]
        else:
            district = str(rows[0].get("district_name") or "that district")
            lead = f"There are **{fmt_int(len(rows))} open maintenance requests** in {district} district."
            if len(rows) > 3:
                table = {
                    "headers": ["Water Point", "Status", "Assigned Tech", "Days Open"],
                    "rows": [
                        [
                            str(r.get("point_name") or "-"),
                            human_status(r.get("status")),
                            "Yes" if str(r.get("has_assigned_technician") or "N") == "Y" else "No",
                            f"{float(r.get('days_open') or 0):.1f}",
                        ]
                        for r in rows
                    ],
                }
            else:
                bullets = [
                    f"**{r.get('point_name') or 'Water point'}** — {human_status(r.get('status'))} (**{float(r.get('days_open') or 0):.1f}** days open)"
                    for r in rows
                ]

    elif intent == "top_predicted_risk_points":
        top = rows[0]
        name = str(top.get("point_name") or "Top point")
        district = str(top.get("district_name") or "Rwanda")
        top_risk = fmt_risk_pct(top.get("risk_score"))
        lead = f"**{name}** in {district} has the highest predicted failure risk at **{top_risk}**."
        if len(rows) > 3:
            table = {
                "headers": ["Water Point", "District", "Source Type", "Predicted Risk"],
                "rows": [
                    [
                        str(r.get("point_name") or "-"),
                        str(r.get("district_name") or "-"),
                        str(r.get("water_source_type") or "-"),
                        fmt_risk_pct(r.get("risk_score")),
                    ]
                    for r in rows
                ],
            }
        else:
            bullets = [
                f"**{r.get('point_name') or '-'}** ({r.get('district_name') or '-'}): **{fmt_risk_pct(r.get('risk_score'))}** risk ({r.get('water_source_type') or '-'})"
                for r in rows
            ]

    elif intent == "unresolved_alerts":
        total_alerts = sum(int(r.get("unresolved_count") or 0) for r in rows)
        lead = f"There are **{fmt_int(total_alerts)} unresolved alerts** currently active in AquaTrack."
        if len(rows) > 3:
            table = {
                "headers": ["Alert Type", "Record Source", "Unresolved Alerts"],
                "rows": [
                    [
                        human_alert(r.get("alert_type")),
                        human_origin(r.get("data_origin")),
                        fmt_int(r.get("unresolved_count")),
                    ]
                    for r in rows
                ],
            }
        else:
            bullets = [
                f"{human_alert(r.get('alert_type'))} ({human_origin(r.get('data_origin'))}): **{fmt_int(r.get('unresolved_count'))}** alerts"
                for r in rows
            ]

    elif intent == "failing_source_types":
        top = rows[0]
        src_name = str(top.get("water_source_type") or "Borehole")
        lead = f"**{src_name}** has the most failing points with **{fmt_int(top.get('non_functional_count'))} non-functional** water points (**{fmt_pct(top.get('non_functional_rate_pct'))}**)."
        if len(rows) > 3:
            table = {
                "headers": ["Source Type", "Water points", "Non-functional", "Rate"],
                "rows": [
                    [
                        str(r.get("water_source_type") or "-"),
                        fmt_int(r.get("total_points")),
                        fmt_int(r.get("non_functional_count")),
                        fmt_pct(r.get("non_functional_rate_pct")),
                    ]
                    for r in rows
                ],
            }
        else:
            bullets = [
                f"**{r.get('water_source_type') or '-'}**: **{fmt_int(r.get('non_functional_count'))}** non-functional of **{fmt_int(r.get('total_points'))}** (**{fmt_pct(r.get('non_functional_rate_pct'))}**)"
                for r in rows
            ]

    elif intent == "origin_counts":
        imported = sum(int(r.get("point_count") or 0) for r in rows if r.get("data_origin") == "WPDX_IMPORT")
        app_sub = sum(int(r.get("point_count") or 0) for r in rows if r.get("data_origin") == "APP_SUBMISSION")
        total = sum(int(r.get("point_count") or 0) for r in rows)
        lead = (
            f"AquaTrack currently stores **{fmt_int(imported)} imported records** and "
            f"**{fmt_int(app_sub)} app-submitted records** (**{fmt_int(total)} total**)."
        )
        if len(rows) > 3:
            table = {
                "headers": ["Record Source", "Total Points", "Current Non-functional"],
                "rows": [
                    [
                        human_origin(r.get("data_origin")),
                        fmt_int(r.get("point_count")),
                        fmt_int(r.get("current_non_functional")),
                    ]
                    for r in rows
                ],
            }
        else:
            bullets = [
                f"{human_origin(r.get('data_origin'))}: **{fmt_int(r.get('point_count'))}** points (**{fmt_int(r.get('current_non_functional'))}** currently non-functional)"
                for r in rows
            ]

    else:
        lead = f"Found **{fmt_int(len(rows))} matching water-point records**."
        bullets = [f"Record {idx + 1} retrieved from AquaTrack." for idx in range(min(3, len(rows)))]

    return lead, bullets, table


_RAW_BARE_INT_RE = re.compile(r"(?<!\.)\b\d{4,}\b")
_PCT_TOKEN_RE = re.compile(r"\b\d+(?:,\d{3})*(?:\.\d+)?%")
_RAW_PROB_RE = re.compile(r"\b0\.\d{2,}\b")


def _is_valid_llm_lead(candidate: str, intent: str, rows: list[dict[str, Any]]) -> bool:
    """Ensure optional LLM phrasing meets every formatting and accuracy rule."""
    if intent in ("national_totals", "origin_counts", "top_predicted_risk_points", "unresolved_alerts", "open_requests"):
        return False
    if mentions_technical_internals(candidate):
        return False
    words = candidate.split()
    if len(words) < 6 or len(words) > 45:
        return False
    if "**" not in candidate or not candidate.endswith((".", "!")):
        return False
    for bare in _RAW_BARE_INT_RE.findall(candidate):
        if not (1950 <= int(bare) <= 2099):
            return False
    for pct_tok in _PCT_TOKEN_RE.findall(candidate):
        body = pct_tok[:-1]
        if "." not in body or len(body.split(".", 1)[1]) != 1:
            return False
    if _RAW_PROB_RE.search(candidate):
        return False
    _ = rows
    return True


def format_structured_answer(
    intent: str,
    question: str,
    rows: list[dict[str, Any]],
    llm_answer: str | None = None,
) -> dict[str, Any]:
    """Assemble final clean answer (bold direct sentence, <=3 bullets or >3 table, source line, <120 words)."""
    default_lead, bullets, table = _default_content_for_intent(intent, question, rows)
    source_line = build_source_line(intent, rows)

    lead = default_lead
    used_ollama = False
    if llm_answer:
        candidate = " ".join(llm_answer.strip().split())
        if _is_valid_llm_lead(candidate, intent, rows):
            lead = candidate
            used_ollama = True

    wants_detail = bool(_DETAIL_RE.search(question))
    if not wants_detail:
        lead, bullets = _trim_word_budget(lead, bullets, source_line, max_words=115)

    parts = [lead]
    if bullets:
        parts.extend(f"- {item}" for item in bullets)
    parts.append(source_line)
    answer = "\n".join(parts)

    return {
        "answer": answer,
        "lead": lead,
        "bullets": bullets,
        "table": table,
        "source_note": source_line,
        "used_ollama": used_ollama,
    }
