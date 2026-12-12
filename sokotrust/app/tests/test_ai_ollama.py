"""Tests for the Ollama mode's safety check. They need no database and no model."""
import os
import sys

import pytest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from ai_ollama import UnsafeQuery, check_sql, clean_sql  # noqa: E402

VIEWS = {"AI_SELLERS", "AI_VIOLATIONS"}


@pytest.mark.parametrize("sql", [
    "SELECT * FROM ai_sellers",
    "SELECT seller_name FROM sokotrust.ai_sellers FETCH FIRST 5 ROWS ONLY",
    "SELECT s.seller_name, COUNT(*) FROM ai_sellers s JOIN ai_violations v "
    "ON v.seller_id = s.seller_id GROUP BY s.seller_name",
    "WITH t AS (SELECT * FROM ai_sellers) SELECT * FROM t",
    "SELECT * FROM ai_sellers WHERE note = 'delete this'",   # word inside a string is fine
])
def test_safe_queries_pass(sql):
    assert check_sql(sql, VIEWS) == sql


@pytest.mark.parametrize("sql, reason", [
    ("DELETE FROM ai_sellers", "only SELECT"),
    ("UPDATE ai_sellers SET status = 'ACTIVE'", "only SELECT"),
    ("SELECT * FROM ai_sellers; DROP TABLE orders", "one statement"),
    ("SELECT * FROM orders", "not an approved"),
    ("SELECT * FROM sokotrust.app_users", "not an approved"),
    ("SELECT * FROM ai_sellers JOIN audit_log ON 1=1", "not an approved"),
    ("SELECT dbms_random.value FROM ai_sellers", "forbidden"),
    ("SELECT * FROM dual", "forbidden"),
    ("BEGIN NULL; END", "one statement"),
    ("SELECT * FROM ai_sellers s, users u", "USERS is not an approved"),
    ("SELECT * FROM ai_sellers@remote_db", "database links"),
    ("SELECT * FROM ai_sellers FOR UPDATE", "FOR UPDATE"),
    ("", "empty"),
])
def test_unsafe_queries_blocked(sql, reason):
    with pytest.raises(UnsafeQuery, match=reason):
        check_sql(sql, VIEWS)


def test_clean_sql_removes_fences_and_semicolon():
    raw = "```sql\nSELECT * FROM ai_sellers;\n```"
    assert clean_sql(raw) == "SELECT * FROM ai_sellers"
