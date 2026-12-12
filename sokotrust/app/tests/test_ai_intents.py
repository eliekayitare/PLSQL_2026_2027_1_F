"""Tests for the fast mode's phrase rules and answer helpers. They need no database and no model."""
import os
import sys

import pandas as pd
import pytest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import ai_assistant as ai  # noqa: E402
import ai_intents as x  # noqa: E402


@pytest.mark.parametrize("question, intent", [
    ("what store closed", "closed_sellers"),
    ("Which shops were shut down?", "closed_sellers"),
    ("How many sellers are suspended and how many complaints are unanswered?", "kpis"),
    ("how many sellers are suspended", "kpis"),                 # a count, not a list
    ("Give me an overview", "kpis"),
    ("Which sellers break the rules most often, and which rules?", "top_violators"),
    ("Why does seller 12 have its current Trust Score?", "seller_trust"),
    ("How many complaints are expected next month?", "forecast"),
    ("Which districts have the most late deliveries?", "late_by_district"),
    ("Show sellers with fake reviews", "suspicious_reviews"),
    ("Which sellers are unlicensed?", "unlicensed_sellers"),
])
def test_phrase_rules(question, intent):
    assert x.classify_offline(question)["intent"] == intent


@pytest.mark.parametrize("question", [
    "hello",
    "What is the capital of Rwanda?",
    "How many sellers have a Trust Score between 60 and 79?",   # must not be taken as the headline figures
])
def test_left_to_the_model(question):
    assert x.classify_offline(question) is None


@pytest.mark.parametrize("question, sid", [
    ("Why does seller 12 have its current Trust Score?", 12),
    ("why is seller number 7 scored like that", 7),
    ("trust score of seller #305", 305),
    ("which seller is the worst", None),
])
def test_seller_number_is_read_from_the_question(question, sid):
    assert x._seller_id(question) == sid


def test_every_fixed_query_passes_the_guard():
    for name, (_, _, sql, _) in x.INTENTS.items():
        ai.validate_sql(sql(12))
    for sql in x.GROUPS.values():
        ai.validate_sql(sql)


def test_list_totals_come_from_all_rows_not_the_rows_shown():
    shown = pd.DataFrame({"business_name": ["A", "B"], "seller_status": ["SUSPENDED", "BLOCKED"],
                          "total_count": [389, 389]})
    shown.attrs["groups"] = {"SUSPENDED": 18, "BLOCKED": 371}
    text = x.INTENTS["closed_sellers"][3](shown, None)
    assert "389 sellers" in text and "18 suspended" in text and "371 blocked" in text
    assert "The first 2 are listed below" in text


def test_numbers():
    assert x._n(3109) == "3,109" and x._n(96.3) == "96.30" and x._n(None) == "not available"


def test_questions_outside_the_data_get_the_fixed_message():
    def no_database(sql):
        raise AssertionError("the database must not be queried for this question")
    res = x.answer(x.NOT_IN_DATA, None, no_database)
    assert res["answer"].startswith("The SokoTrust database does not contain this information.")
    assert res["sources"] == [] and res["tables"] == []


def test_no_general_knowledge_answers():
    import ai_ollama
    assert not hasattr(ai_ollama, "answer_general") and not hasattr(ai_ollama, "GENERAL_PROMPT")
