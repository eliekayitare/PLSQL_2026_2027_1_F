"""Turns raw query rows into what the template shows. Pure functions (no database access)."""

import re

RISK_ORDER = ["LOW", "MEDIUM", "HIGH", "CRITICAL"]
STATUS_ORDER = ["PLANNED", "IN_PROGRESS", "COMPLETED", "CANCELLED"]


def _n(v):
    return int(v or 0)


def _date(v):
    return v.strftime("%Y-%m-%d") if hasattr(v, "strftime") else ("—" if v in (None, "") else str(v))


def _label(prefix, code):
    return "Blank / missing" if code == "(blank)" else f"{prefix} {code}"


def _code_chart(rows, prefix, total, top):
    """Top codes + an 'Other' bucket computed from the known total."""
    if not rows:
        return {"labels": [], "data": [], "note": ""}
    rows = rows[:top]
    labels = [_label(prefix, r["code"]) for r in rows]
    data = [_n(r["n"]) for r in rows]
    raw_distinct = rows[0].get("distinct_n")
    if raw_distinct is None:  # query did not report it: show the bars, claim nothing about the code count
        return {"labels": labels, "data": data, "note": ""}
    distinct = _n(raw_distinct)
    note = f"{distinct} distinct codes"
    if total is not None and distinct > len(rows):
        other = total - sum(data)
        if other > 0:
            labels.append(f"Other ({distinct - len(rows)} codes)")
            data.append(other)
    return {"labels": labels, "data": data, "note": note}


def _fixed_chart(rows, order, key):
    counts = {str(r[key]).strip().upper(): _n(r["n"]) for r in rows}
    labels = list(order) + sorted(set(counts) - set(order))
    return {"labels": [l.replace("_", " ").title() for l in labels], "data": [counts.get(l, 0) for l in labels]}


# ---------------------------------------------------------------------------------------------
# Rule-based helpers (transparent arithmetic - NOT machine learning)
# ---------------------------------------------------------------------------------------------
SEVERITY_POINTS = {"CRITICAL": 40, "HIGH": 30, "MEDIUM": 15, "LOW": 5}


def action_urgency(severity, days_past_due, assigned_to):
    """Urgency score for an outstanding corrective action, with the reasons spelled out."""
    sev = str(severity or "").strip().upper()
    pts, why = SEVERITY_POINTS.get(sev, 0), [f"{sev.title() or 'Unknown'} severity (+{SEVERITY_POINTS.get(sev, 0)})"]
    days = _n(days_past_due)
    if days > 0:
        add = min(days, 20) * 2
        pts += add
        why.append(f"{days} day(s) overdue (+{add})")
    if not (assigned_to or "").strip():
        pts += 10
        why.append("no responsible person (+10)")
    tone = "over" if pts >= 60 else ("high" if pts >= 35 else "med")
    return pts, "; ".join(why), tone


# Weights copied from the existing Oracle procedure CALCULATE_INSPECTION_RISK (read from its source).
RISK_WEIGHTS = [("Critical findings", 50), ("High findings", 40), ("Medium findings", 25), ("Low findings", 10),
                ("Failed checklist items", 20), ("Actions required", 10), ("Corrective actions not completed", 5)]
_EXPL = {label: re.compile(re.escape(label) + r":\s*(\d+)") for label, _ in RISK_WEIGHTS}


def risk_breakdown(explanation, stored_score):
    """Rebuild the score from the stored RULE_BASED_V1 explanation text using the procedure's weights.
    Returns None when the text is not in that format (e.g. the illustrative DEMO row)."""
    text = explanation or ""
    parts, total = [], 0
    for label, weight in RISK_WEIGHTS:
        m = _EXPL[label].search(text)
        if not m:
            return None
        count = int(m.group(1))
        if count:
            parts.append(dict(label=label, count=count, weight=weight, points=count * weight))
        total += count * weight
    return dict(parts=parts, raw_total=total, capped=min(100, total),
                matches_stored=abs(min(100, total) - float(stored_score or 0)) < 0.01)


LEVEL_RANK = {"critical": 0, "high": 1, "medium": 2, "info": 3, "ok": 4}


def build_insights(att, act, fin, risk_hi):
    """Management recommendations from live counts. Each item: level, title, detail, slug (module to open)."""
    items = []

    def add(level, title, detail, slug):
        items.append(dict(level=level, title=title, detail=detail, slug=slug))

    if act and _n(act["overdue_n"]):
        n = _n(act["overdue_n"])
        add("critical", f"{n} overdue corrective action(s)",
            "The due date has passed and the action is not completed. Contact the responsible person and escalate to the supervisor.", "actions")
    if fin and _n(fin["open_critical_n"]):
        add("critical", f"{_n(fin['open_critical_n'])} open critical finding(s)",
            "Critical fire-safety findings are still open. Confirm that interim protective measures are in place.", "findings")
    if fin and _n(fin["open_high_n"]):
        add("high", f"{_n(fin['open_high_n'])} open high-severity finding(s)",
            "Schedule a follow-up inspection to verify the corrective actions for these findings.", "findings")
    if risk_hi:
        add("high", f"{risk_hi} inspection(s) with HIGH or CRITICAL latest risk",
            "Review the score breakdown below and prioritise these establishments for follow-up.", "risk")
    if att:
        if _n(att["no_action_n"]):
            add("high", f"{_n(att['no_action_n'])} open finding(s) need action but have no corrective action",
                "Create a corrective action with a responsible person and due date.", "actions")
        if _n(att["unapproved_n"]):
            add("medium", f"{_n(att['unapproved_n'])} completed inspection(s) awaiting supervisor approval",
                "An Inspection Supervisor should review and approve the report.", "inspections")
        if _n(att["late_planned_n"]):
            add("medium", f"{_n(att['late_planned_n'])} planned inspection(s) past their scheduled date",
                "Reschedule or start these inspections.", "inspections")
        if _n(att["unassessed_n"]):
            add("medium", f"{_n(att['unassessed_n'])} inspection(s) have no risk assessment",
                "A Data Analyst can run the rule-based risk calculation.", "risk")
        if _n(att["unverified_n"]):
            add("medium", f"{_n(att['unverified_n'])} completed action(s) have no follow-up verification",
                "Record a follow-up inspection to confirm the fix.", "followup")
    if act and _n(act["inconsistent_n"]):
        add("info", f"{_n(act['inconsistent_n'])} corrective action(s) with inconsistent status/completion date",
            "Data-quality issue: correct the status or completion date.", "actions")
    if not items:
        add("ok", "Nothing needs management attention right now", "All monitored conditions are clear in the live data.", None)
    items.sort(key=lambda i: LEVEL_RANK[i["level"]])
    return items


def build_view(raw, errors, expected_census):
    """raw: {query_name: rows}; errors: {query_name or '_connection': message}."""
    def ok(*names):
        return all(n in raw and n not in errors for n in names)

    view = {"errors": errors, "notices": [], "census": {}, "inspection": {}}

    # ---------------- census ----------------
    total = _n(raw["census_total"][0]["total"]) if ok("census_total") and raw["census_total"] else None
    census = {"total": total, "expected": expected_census}
    if total is not None:
        census["matches_brief"] = (total == expected_census)
    census["province"] = _code_chart(raw.get("census_province", []), "Province", total, 10) if ok("census_province") else None
    census["district"] = _code_chart(raw.get("census_district", []), "District", total, 15) if ok("census_district") else None
    census["size"] = _code_chart(raw.get("census_size", []), "Size code", total, 10) if ok("census_size") else None
    census["activity"] = _code_chart(raw.get("census_activity", []), "Activity code", total, 10) if ok("census_activity") else None
    view["census"] = census

    # ---------------- inspection workflow ----------------
    insp = {}
    kpis = []

    if ok("insp_status"):
        by = {str(r["status"]).strip().upper(): r for r in raw["insp_status"]}
        total_i = sum(_n(r["n"]) for r in raw["insp_status"])
        synth_i = sum(_n(r["synthetic_n"]) for r in raw["insp_status"])
        get = lambda k: (_n(by[k]["n"]), _n(by[k]["synthetic_n"])) if k in by else (0, 0)
        comp, comp_s = get("COMPLETED")
        prog, prog_s = get("IN_PROGRESS")
        insp["status_chart"] = _fixed_chart(raw["insp_status"], STATUS_ORDER, "status")
        insp["total_inspections"], insp["synthetic_inspections"] = total_i, synth_i
        kpis += [
            dict(label="Total inspections", value=total_i, synth=synth_i, tone=""),
            dict(label="Completed inspections", value=comp, synth=comp_s, tone="g"),
            dict(label="In progress", value=prog, synth=prog_s, tone=""),
        ]
    else:
        insp["status_chart"] = None
        kpis += [dict(label=l, value=None, synth=None, tone="") for l in ("Total inspections", "Completed inspections", "In progress")]

    if ok("actions"):
        a = raw["actions"][0]
        out_n, over_n = _n(a["outstanding_n"]), _n(a["overdue_n"])
        kpis.append(dict(label="Outstanding actions", value=out_n, synth=_n(a["outstanding_synth_n"]), tone="o",
                         extra=f"{over_n} overdue (due date passed)"))
        if _n(a["inconsistent_n"]):
            view["notices"].append(f"{_n(a['inconsistent_n'])} corrective action(s) have a status that disagrees with their completion date (data-quality note).")
    else:
        kpis.append(dict(label="Outstanding actions", value=None, synth=None, tone="o"))

    if ok("risk_latest"):
        rows = raw["risk_latest"]
        hi = sum(_n(r["n"]) for r in rows if str(r["risk_level"]).strip().upper() in ("HIGH", "CRITICAL"))
        hi_s = sum(_n(r["synthetic_n"]) for r in rows if str(r["risk_level"]).strip().upper() in ("HIGH", "CRITICAL"))
        kpis.append(dict(label="High / critical risk (latest per inspection)", value=hi, synth=hi_s, tone="o"))
        insp["risk_chart"] = _fixed_chart(rows, RISK_ORDER, "risk_level")
    else:
        kpis.append(dict(label="High / critical risk (latest per inspection)", value=None, synth=None, tone="o"))
        insp["risk_chart"] = None

    if ok("findings"):
        f = raw["findings"][0]
        extra = f"{_n(f['open_high_n'])} open high-severity"
        kpis.append(dict(label="Open critical findings", value=_n(f["open_critical_n"]),
                         synth=_n(f["open_critical_synth_n"]), tone="r", extra=extra))
    else:
        kpis.append(dict(label="Open critical findings", value=None, synth=None, tone="r"))

    if ok("risk_rows"):
        r = raw["risk_rows"][0]
        if _n(r["demo_method_n"]):
            view["notices"].append(
                f"{_n(r['demo_method_n'])} of {_n(r['total_n'])} stored risk assessment row(s) use a DEMO method "
                "(illustrative). KPIs use only the latest assessment per inspection.")

    insp["kpis"] = kpis

    if ok("recent_inspections"):
        insp["recent"] = [dict(
            id=_n(r["inspection_id"]), establishment=_n(r["establishment_id"]),
            province=r.get("province_code"), district=r.get("district_code"),
            type=r["inspection_type"], date=_date(r["inspection_date"] or r["scheduled_date"]),
            status=str(r["inspection_status"]).replace("_", " ").title(),
            result=str(r["overall_result"] or "—").replace("_", " ").title(),
            synthetic=bool(_n(r["is_synthetic"]))) for r in raw["recent_inspections"]]
    else:
        insp["recent"] = None

    if ok("outstanding_actions"):
        acts = []
        for r in raw["outstanding_actions"]:
            score, why, tone = action_urgency(r["severity"], r["days_past_due"], r["assigned_to"])
            acts.append(dict(
                id=_n(r["action_id"]), description=r["description"], assigned_to=r["assigned_to"] or "—",
                due=_date(r["due_date"]), status="Overdue" if _n(r["is_overdue"]) else str(r["action_status"]).replace("_", " ").title(),
                overdue=bool(_n(r["is_overdue"])), severity=r["severity"], inspection=_n(r["inspection_id"]),
                synthetic=bool(_n(r["is_synthetic"])), urgency=score, why=why, tone=tone))
        acts.sort(key=lambda a: (-a["urgency"], a["id"]))
        insp["actions"] = acts[:8]
        insp["actions_total_listed"] = len(acts)
    else:
        insp["actions"] = None

    if ok("risk_top"):
        insp["risk_top"] = []
        for r in raw["risk_top"]:
            insp["risk_top"].append(dict(
                inspection=_n(r["inspection_id"]), score=float(r["risk_score"] or 0), level=str(r["risk_level"]).strip().upper(),
                method=r["assessment_method"], explanation=r["risk_explanation"] or "", date=_date(r["assessed_at"]),
                synthetic=bool(_n(r["is_synthetic"])), breakdown=risk_breakdown(r["risk_explanation"], r["risk_score"])))
    else:
        insp["risk_top"] = None

    hi_count = 0
    if ok("risk_latest"):
        hi_count = sum(_n(r["n"]) for r in raw["risk_latest"] if str(r["risk_level"]).strip().upper() in ("HIGH", "CRITICAL"))
    view["insights"] = build_insights(
        raw["attention"][0] if ok("attention") and raw.get("attention") else None,
        raw["actions"][0] if ok("actions") and raw.get("actions") else None,
        raw["findings"][0] if ok("findings") and raw.get("findings") else None, hi_count)

    view["inspection"] = insp
    return view
