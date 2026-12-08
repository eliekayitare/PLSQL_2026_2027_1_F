"""Unit tests for the AI SQL guard (no database needed).
Run:  python -m pytest app/tests -q"""
import os
import sys

import pandas as pd
import pytest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from ai_assistant import UnsafeQuery, answer_offline, validate_sql  # noqa: E402

ALLOWED = [
    "SELECT * FROM ai_kpis",
    "select business_name, total_violations from AI_TOP_VIOLATORS order by 2 desc",
    "SELECT * FROM sokotrust.ai_violations v WHERE v.violation_type = 'FAKE_REVIEWS'",
    "WITH t AS (SELECT * FROM ai_violations) SELECT COUNT(*) FROM t",
    "SELECT a.seller_id FROM ai_seller_compliance a JOIN ai_trust_score_breakdown b ON a.seller_id = b.seller_id",
    "SELECT * FROM ai_violations WHERE description LIKE '%delete%'",   # keyword inside a string literal is data
]
BLOCKED = [
    ("DELETE FROM ai_violations", "SELECT"),
    ("UPDATE ai_seller_compliance SET seller_status = 'ACTIVE'", "SELECT"),
    ("SELECT * FROM users", "USERS"),
    ("SELECT * FROM sokotrust.audit_logs", "AUDIT_LOGS"),
    ("SELECT * FROM ai_kpis; DROP TABLE sellers", "one statement"),
    ("SELECT * FROM ai_kpis k, users u", "USERS"),
    ("SELECT * FROM ai_kpis FOR UPDATE", "UPDATE"),
    ("SELECT dbms_random.value FROM ai_kpis", "DBMS_RANDOM"),
    ("BEGIN officer_pkg.suspend_seller(1,1,'x'); END;", "statement"),
    ("SELECT * FROM ai_kpis@remote_db", "database links"),
    ("SELECT * FROM ai_kpis WHERE seller_id IN (SELECT seller_id FROM sellers)", "SELLERS"),
    ("", "Empty"),
]


@pytest.mark.parametrize("sql", ALLOWED)
def test_allowed(sql):
    out = validate_sql(sql)
    assert out.startswith("SELECT * FROM (") and out.endswith("FETCH FIRST 200 ROWS ONLY")


@pytest.mark.parametrize("sql,reason", BLOCKED)
def test_blocked(sql, reason):
    with pytest.raises(UnsafeQuery) as e:
        validate_sql(sql)
    assert reason.lower() in str(e.value).lower()


def test_unsupported_question_says_so():
    calls = []
    res = answer_offline("What is the weather in Musanze tomorrow?", lambda s: calls.append(s))
    assert "does not contain" in res["answer"] and calls == []


def test_forecast_question_routes_to_forecast_view():
    seen = []

    def fake(sql):
        seen.append(sql)
        return pd.DataFrame([{"method": "MOVING_AVERAGE", "predicted_value": 1.0}])

    res = answer_offline("How many complaints are expected next month?", fake)
    assert "ai_complaint_forecast" in seen[0].lower() and res["sources"]


def test_empty_result_is_reported_not_invented():
    res = answer_offline("Which sellers break the rules most often?", lambda s: pd.DataFrame())
    assert "no rows" in res["answer"]
