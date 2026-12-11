"""Intent router and fixed parameterized read-only queries on AI_READER v_ai_* views."""

from __future__ import annotations

from dataclasses import dataclass
import re
from typing import Any, Callable

from python.db import get_ai_reader_connection


RWANDA_DISTRICTS = (
    "Burera",
    "Gakenke",
    "Gicumbi",
    "Musanze",
    "Rulindo",
    "Gisagara",
    "Huye",
    "Kamonyi",
    "Muhanga",
    "Nyamagabe",
    "Nyanza",
    "Nyaruguru",
    "Ruhango",
    "Bugesera",
    "Gatsibo",
    "Kayonza",
    "Kirehe",
    "Ngoma",
    "Nyagatare",
    "Rwamagana",
    "Karongi",
    "Ngororero",
    "Nyabihu",
    "Nyamasheke",
    "Rubavu",
    "Rusizi",
    "Rutsiro",
    "Gasabo",
    "Kicukiro",
    "Nyarugenge",
)

RWANDA_PROVINCES = ("Northern", "Southern", "Eastern", "Western", "Kigali City")


@dataclass(frozen=True)
class QuerySpec:
    """Structured result returned by an assistant query function."""

    intent: str
    view_name: str
    sql: str
    params: dict[str, Any]


def extract_district(question: str) -> str | None:
    """Return canonical district name if mentioned in the user's question."""
    q_low = question.lower()
    for district in RWANDA_DISTRICTS:
        if re.search(rf"\b{re.escape(district.lower())}\b", q_low):
            return district
    return None


def extract_province(question: str) -> str | None:
    """Return canonical province name if mentioned in the user's question."""
    q_low = question.lower()
    for prov in RWANDA_PROVINCES:
        if prov.lower() in q_low:
            return prov
    if "kigali" in q_low:
        return "Kigali City"
    return None


def build_district_rate_query(question: str) -> QuerySpec:
    """Non-functional rate for a specific district or top districts ranked by failure rate."""
    district = extract_district(question)
    if district:
        return QuerySpec(
            intent="district_non_functional_rate",
            view_name="v_ai_district_summary",
            sql="""
                SELECT district_name, province_name, total_points,
                       functional_count, partial_count, non_functional_count,
                       unknown_count, non_functional_rate_pct,
                       imported_points, app_submitted_points
                  FROM aquatrack.v_ai_district_summary
                 WHERE district_name = :district_name
            """,
            params={"district_name": district},
        )
    return QuerySpec(
        intent="district_non_functional_rate",
        view_name="v_ai_district_summary",
        sql="""
            SELECT district_name, province_name, total_points,
                   non_functional_count, non_functional_rate_pct,
                   imported_points, app_submitted_points
              FROM aquatrack.v_ai_district_summary
             WHERE total_points > 0
             ORDER BY non_functional_rate_pct DESC, total_points DESC
             FETCH FIRST 10 ROWS ONLY
        """,
        params={},
    )


def build_most_non_functional_districts_query(question: str) -> QuerySpec:
    """Districts with the largest count of non-functional water points."""
    district = extract_district(question)
    if district:
        return build_district_rate_query(question)
    return QuerySpec(
        intent="most_non_functional_districts",
        view_name="v_ai_district_summary",
        sql="""
            SELECT district_name, province_name, total_points,
                   non_functional_count, non_functional_rate_pct,
                   imported_points, app_submitted_points
              FROM aquatrack.v_ai_district_summary
             WHERE total_points > 0
             ORDER BY non_functional_count DESC, non_functional_rate_pct DESC
             FETCH FIRST 10 ROWS ONLY
        """,
        params={},
    )


def build_district_summary_query(question: str) -> QuerySpec:
    """Overall district summary (water points, requests, alerts) or filtered by district."""
    district = extract_district(question)
    if district:
        return QuerySpec(
            intent="district_summary",
            view_name="v_ai_district_summary",
            sql="""
                SELECT district_name, province_name, total_points,
                       imported_points, app_submitted_points,
                       functional_count, partial_count, non_functional_count,
                       unknown_count, non_functional_rate_pct, open_requests, unresolved_alerts
                  FROM aquatrack.v_ai_district_summary
                 WHERE district_name = :district_name
            """,
            params={"district_name": district},
        )
    return QuerySpec(
        intent="district_summary",
        view_name="v_ai_district_summary",
        sql="""
            SELECT district_name, province_name, total_points,
                   imported_points, app_submitted_points,
                   non_functional_count, non_functional_rate_pct,
                   open_requests, unresolved_alerts
              FROM aquatrack.v_ai_district_summary
             WHERE total_points > 0
             ORDER BY total_points DESC, district_name
             FETCH FIRST 10 ROWS ONLY
        """,
        params={},
    )


def build_province_summary_query(question: str) -> QuerySpec:
    """Province-level rollups from v_ai_district_summary."""
    province = extract_province(question)
    if province:
        return QuerySpec(
            intent="province_summary",
            view_name="v_ai_district_summary",
            sql="""
                SELECT province_name,
                       SUM(total_points) AS total_points,
                       SUM(imported_points) AS imported_points,
                       SUM(app_submitted_points) AS app_submitted_points,
                       SUM(functional_count) AS functional_count,
                       SUM(partial_count) AS partial_count,
                       SUM(non_functional_count) AS non_functional_count,
                       SUM(unknown_count) AS unknown_count,
        ROUND(
            NVL(SUM(non_functional_count) * 100 /
            NULLIF(SUM(functional_count + partial_count + non_functional_count), 0), 0),
            1
        ) AS non_functional_rate_pct,
                       SUM(open_requests) AS open_requests
                  FROM aquatrack.v_ai_district_summary
                 WHERE province_name = :province_name
                 GROUP BY province_name
            """,
            params={"province_name": province},
        )
    return QuerySpec(
        intent="province_summary",
        view_name="v_ai_district_summary",
        sql="""
            SELECT province_name,
                   SUM(total_points) AS total_points,
                   SUM(imported_points) AS imported_points,
                   SUM(app_submitted_points) AS app_submitted_points,
                   SUM(functional_count) AS functional_count,
                   SUM(partial_count) AS partial_count,
                   SUM(non_functional_count) AS non_functional_count,
                   SUM(unknown_count) AS unknown_count,
                   ROUND(
                       NVL(SUM(non_functional_count) * 100 /
                       NULLIF(SUM(functional_count + partial_count + non_functional_count), 0), 0),
                       2
                   ) AS non_functional_rate_pct,
                   SUM(open_requests) AS open_requests
              FROM aquatrack.v_ai_district_summary
             GROUP BY province_name
             ORDER BY total_points DESC
        """,
        params={},
    )


def build_open_requests_query(question: str) -> QuerySpec:
    """Open/assigned maintenance request counts and details from v_ai_open_requests."""
    district = extract_district(question)
    if district:
        return QuerySpec(
            intent="open_requests",
            view_name="v_ai_open_requests",
            sql="""
                SELECT request_id, source_code, point_name, district_name,
                       status, data_origin, days_open, has_assigned_technician
                  FROM aquatrack.v_ai_open_requests
                 WHERE district_name = :district_name
                 ORDER BY opened_at DESC
                 FETCH FIRST 15 ROWS ONLY
            """,
            params={"district_name": district},
        )
    return QuerySpec(
        intent="open_requests",
        view_name="v_ai_open_requests",
        sql="""
            SELECT status, data_origin, COUNT(*) AS request_count,
                   ROUND(AVG(days_open), 2) AS avg_days_open
              FROM aquatrack.v_ai_open_requests
             GROUP BY status, data_origin
             ORDER BY status, data_origin
        """,
        params={},
    )


def build_top_risk_points_query(question: str) -> QuerySpec:
    """Highest predicted non-functional risk points from v_ai_predictions."""
    district = extract_district(question)
    if district:
        return QuerySpec(
            intent="top_predicted_risk_points",
            view_name="v_ai_predictions",
            sql="""
                SELECT point_id, source_code, point_name, district_name,
                       water_source_type, install_year, model_name,
                       risk_score, data_origin
                  FROM aquatrack.v_ai_predictions
                 WHERE district_name = :district_name
                 ORDER BY risk_score DESC, point_id
                 FETCH FIRST 10 ROWS ONLY
            """,
            params={"district_name": district},
        )
    return QuerySpec(
        intent="top_predicted_risk_points",
        view_name="v_ai_predictions",
        sql="""
            SELECT point_id, source_code, point_name, district_name,
                   water_source_type, install_year, model_name,
                   risk_score, data_origin
              FROM aquatrack.v_ai_predictions
             ORDER BY risk_score DESC, point_id
             FETCH FIRST 10 ROWS ONLY
        """,
        params={},
    )


def build_unresolved_alerts_query(question: str) -> QuerySpec:
    """Unresolved alerts summary from v_ai_alerts."""
    district = extract_district(question)
    if district:
        return QuerySpec(
            intent="unresolved_alerts",
            view_name="v_ai_alerts",
            sql="""
                SELECT alert_type, data_origin, COUNT(*) AS unresolved_count
                  FROM aquatrack.v_ai_alerts
                 WHERE is_resolved = 'N'
                   AND district_name = :district_name
                 GROUP BY alert_type, data_origin
                 ORDER BY unresolved_count DESC
            """,
            params={"district_name": district},
        )
    return QuerySpec(
        intent="unresolved_alerts",
        view_name="v_ai_alerts",
        sql="""
            SELECT alert_type, data_origin, COUNT(*) AS unresolved_count
              FROM aquatrack.v_ai_alerts
             WHERE is_resolved = 'N'
             GROUP BY alert_type, data_origin
             ORDER BY unresolved_count DESC
        """,
        params={},
    )


def build_failing_source_types_query(_question: str) -> QuerySpec:
    """Most common failing water source types from v_ai_point_status."""
    return QuerySpec(
        intent="failing_source_types",
        view_name="v_ai_point_status",
        sql="""
            SELECT water_source_type,
                   COUNT(*) AS total_points,
                   COUNT(CASE WHEN imported_status = 'NON_FUNCTIONAL' THEN 1 END) AS non_functional_count,
                   ROUND(
                       NVL(
                           COUNT(CASE WHEN imported_status = 'NON_FUNCTIONAL' THEN 1 END) * 100 /
                           NULLIF(COUNT(CASE WHEN imported_status <> 'UNKNOWN' THEN 1 END), 0),
                           0
                       ),
                       1
                   ) AS non_functional_rate_pct,
                   COUNT(CASE WHEN data_origin = 'WPDX_IMPORT' THEN 1 END) AS imported_points,
                   COUNT(CASE WHEN data_origin = 'APP_SUBMISSION' THEN 1 END) AS app_submitted_points
              FROM aquatrack.v_ai_point_status
             GROUP BY water_source_type
             ORDER BY non_functional_count DESC, non_functional_rate_pct DESC
        """,
        params={},
    )


def build_origin_counts_query(_question: str) -> QuerySpec:
    """Imported vs app-submitted water-point record counts from v_ai_point_status."""
    return QuerySpec(
        intent="origin_counts",
        view_name="v_ai_point_status",
        sql="""
            SELECT data_origin,
                   COUNT(*) AS point_count,
                   COUNT(CASE WHEN imported_status = 'NON_FUNCTIONAL' THEN 1 END) AS imported_non_functional,
                   COUNT(CASE WHEN effective_status = 'NON_FUNCTIONAL' THEN 1 END) AS current_non_functional
              FROM aquatrack.v_ai_point_status
             GROUP BY data_origin
             ORDER BY point_count DESC
        """,
        params={},
    )


def build_national_totals_query(question: str) -> QuerySpec:
    """National status totals or dataset size rollups from v_ai_district_summary."""
    district = extract_district(question)
    if district:
        return build_district_summary_query(question)
    return QuerySpec(
        intent="national_totals",
        view_name="v_ai_district_summary",
        sql="""
            SELECT SUM(total_points) AS total_points,
                   SUM(imported_points) AS imported_points,
                   SUM(app_submitted_points) AS app_submitted_points,
                   SUM(functional_count) AS functional_count,
                   SUM(partial_count) AS partial_count,
                   SUM(non_functional_count) AS non_functional_count,
                   SUM(unknown_count) AS unknown_count,
                   ROUND(
                       NVL(
                           SUM(non_functional_count) * 100 /
                           NULLIF(SUM(functional_count + partial_count + non_functional_count), 0),
                           0
                       ),
                       2
                   ) AS non_functional_rate_pct,
                   SUM(open_requests) AS open_requests,
                   SUM(unresolved_alerts) AS unresolved_alerts
              FROM aquatrack.v_ai_district_summary
        """,
        params={},
    )


INTENT_RULES: list[tuple[re.Pattern[str], Callable[[str], QuerySpec]]] = [
    (
        re.compile(
            r"\b(origin|origins|imported\s+vs|app[- ]submitted|wpdx_import|data\s+origin|"
            r"how\s+many\s+imported|submitted\s+(?:through|via)\s+(?:the\s+)?app|imported\s+records)\b",
            re.I,
        ),
        build_origin_counts_query,
    ),
    (
        re.compile(r"\b(source\s+types?|water\s+sources?|failing\s+sources?|boreholes?|protected\s+wells?|piped\s+water|springs?|sand\s+dams?)\b", re.I),
        build_failing_source_types_query,
    ),
    (
        re.compile(r"\b(alerts?|warnings?|unresolved\s+alerts?)\b", re.I),
        build_unresolved_alerts_query,
    ),
    (
        re.compile(r"\b(risk|risks|predict|predicted|prediction|predictions|high[- ]risk|risk_score|scores?)\b", re.I),
        build_top_risk_points_query,
    ),
    (
        re.compile(r"\b(open\s+requests?|maintenance\s+requests?|breakdowns?|repairs?\s+open|pending\s+requests?|assigned\s+requests?)\b", re.I),
        build_open_requests_query,
    ),
    (
        re.compile(r"\b(non[- ]functional\s+rates?|failure\s+rates?|broken\s+rates?|share\s+of\s+non[- ]functional|highest\s+non[- ]functional)\b", re.I),
        build_district_rate_query,
    ),
    (
        re.compile(
            r"\b(which\s+districts?\s+(?:have|has)\s+(?:the\s+)?most\s+(?:non[- ]functional|broken|failing)|"
            r"districts?\s+with\s+(?:the\s+)?most\s+(?:non[- ]functional|broken|failing))\b",
            re.I,
        ),
        build_most_non_functional_districts_query,
    ),
    (
        re.compile(r"\b(province|provinces|northern|southern|eastern|western|kigali)\b", re.I),
        build_province_summary_query,
    ),
    (
        re.compile(
            r"\b(dataset\s+size|size\s+of\s+(?:the\s+)?dataset|how\s+many\s+rows|10,?000|8,?000|"
            r"how\s+many\s+water\s+points\s+are\s+(?:non[- ]functional|functional|partial|working|broken)|"
            r"how\s+many\s+water\s+points\s+(?:are\s+there\s+)?(?:in|across)\s+rwanda|"
            r"total\s+(?:number\s+of\s+)?water\s+points(?:\s+in\s+rwanda)?)\b",
            re.I,
        ),
        build_national_totals_query,
    ),
    (
        re.compile(r"\b(district|districts|summary|summaries|how\s+many\s+water\s+points|water\s+points?\s+in)\b", re.I),
        build_district_summary_query,
    ),
]


_DOMAIN_HINT_RE = re.compile(
    r"\b(water|point|points|pump|borehole|well|spring|tap|tapstand|functional|"
    r"non[- ]functional|broken|failing|failure|repair|request|requests|maintenance|"
    r"alert|alerts|warning|warnings|risk|predict|predicted|prediction|predictions|score|"
    r"wpdx|imported|app[- ]submitted|submitted|source|types|origin|district|districts|"
    r"province|provinces|rwanda|dataset|rows|records)\b",
    re.I,
)

_OFF_TOPIC_RE = re.compile(
    r"\b(weather|temperature|forecast|football|soccer|movie|music|recipe|cook|"
    r"stock|bitcoin|crypto|president|capital\s+of|write\s+a\s+poem|joke|python\s+code)\b",
    re.I,
)


def route_intent(question: str) -> QuerySpec | None:
    """Match question to one of the fixed query functions, or return None if outside scope."""
    has_domain_hint = bool(
        _DOMAIN_HINT_RE.search(question) or extract_district(question) or extract_province(question)
    )
    if _OFF_TOPIC_RE.search(question) or not has_domain_hint:
        return None
    for pattern, builder in INTENT_RULES:
        if pattern.search(question):
            return builder(question)
    if extract_district(question) and re.search(r"\b(water|point|functional|broken|status|how\s+many|summary)\b", question, re.I):
        return build_district_summary_query(question)
    return None


def _serialize_value(val: Any) -> Any:
    """Convert Oracle values (Decimal/datetime/LOB) cleanly into JSON-safe primitives."""
    if val is None:
        return None
    if isinstance(val, (int, float, str, bool)):
        return val
    if hasattr(val, "isoformat"):
        return val.isoformat()
    try:
        return float(val)
    except (TypeError, ValueError):
        return str(val)


def execute_query_spec(spec: QuerySpec) -> list[dict[str, Any]]:
    """Run a fixed parameterized query as AI_READER on v_ai_* views only."""
    with get_ai_reader_connection() as conn:
        with conn.cursor() as cur:
            cur.execute(spec.sql, spec.params)
            cols = [desc[0].lower() for desc in cur.description]
            raw_rows = cur.fetchall()
    return [
        {col: _serialize_value(val) for col, val in zip(cols, row)}
        for row in raw_rows
    ]
