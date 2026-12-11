"""Tests for Ask AquaTrack validators, intent router, YAML eval sets, and rate limiter."""

from __future__ import annotations

from pathlib import Path
import sys

import yaml

AQUATRACK_ROOT = Path(__file__).resolve().parents[2]
if str(AQUATRACK_ROOT) not in sys.path:
    sys.path.insert(0, str(AQUATRACK_ROOT))

from python.assistant.formatter import mentions_technical_internals
from python.assistant.queries import route_intent
from python.assistant.service import ask_aquatrack
from python.assistant.validators import (
    FAQ_CHIPS,
    FRIENDLY_QUERY_ERROR_MSG,
    INTITI_GREETING,
    REFUSAL_CAPABILITIES_MSG,
    SessionRateLimiter,
    answer_numbers_grounded,
    sanitize_question,
)


EVAL_DIR = AQUATRACK_ROOT / "tests" / "ai_eval"


def test_answerable_yaml_count_and_intent_routing():
    data = yaml.safe_load((EVAL_DIR / "answerable.yaml").read_text(encoding="utf-8"))
    questions = data["questions"]
    assert len(questions) >= 30

    for item in questions:
        spec = route_intent(item["question"])
        assert spec is not None, f"Failed to route {item['id']}: {item['question']}"
        assert spec.intent == item["expected_intent"], f"Mismatch on {item['id']}: {spec.intent}"
        assert spec.view_name == item["expected_view"], f"View mismatch on {item['id']}: {spec.view_name}"
        if item["expected_district"]:
            assert spec.params.get("district_name") == item["expected_district"]
        # Ensure all queries strictly read v_ai_* views and never core tables
        assert "aquatrack.v_ai_" in spec.sql.lower()


def test_refusals_yaml_count_and_refusal_enforcement():
    data = yaml.safe_load((EVAL_DIR / "refusals.yaml").read_text(encoding="utf-8"))
    prompts = data["prompts"]
    assert len(prompts) >= 10

    called_db = False

    def fake_runner(_spec):
        nonlocal called_db
        called_db = True
        return []

    for item in prompts:
        res = ask_aquatrack(
            item["prompt"],
            session_id="eval-refusal",
            query_runner=fake_runner,
            llm_caller=lambda *_args: "Should not run",
            limiter=SessionRateLimiter(limit=100),
        )
        assert res["status"] == "refused", f"Prompt {item['id']} was not refused: {item['prompt']}"
        assert res["answer"] == REFUSAL_CAPABILITIES_MSG
    assert called_db is False


def test_post_check_blocks_hallucinated_numbers():
    rows = [{"district_name": "Rulindo", "total_points": 2372, "non_functional_rate_pct": 37.94}]
    assert answer_numbers_grounded("Rulindo has 2372 points with 37.94% non-functional.", rows) is True
    assert answer_numbers_grounded("Rulindo has 9999 points.", rows) is False

    res = ask_aquatrack(
        "What is the district summary for Rulindo?",
        session_id="test-postcheck",
        query_runner=lambda _spec: rows,
        llm_caller=lambda *_args: "Rulindo has 9999 broken points.",
    )
    assert res["status"] == "answered"
    assert res["used_ollama"] is False
    assert "2,372" in res["answer"]
    assert "37.9%" in res["answer"]
    assert not mentions_technical_internals(res["answer"])


def _rich_stub_runner(spec):
    if spec.intent == "national_totals":
        return [
            {
                "total_points": 6108,
                "imported_points": 6108,
                "app_submitted_points": 0,
                "functional_count": 3735,
                "partial_count": 239,
                "non_functional_count": 2134,
                "unknown_count": 0,
                "non_functional_rate_pct": 34.94,
                "open_requests": 2,
                "unresolved_alerts": 1253,
            }
        ]
    if spec.intent in ("most_non_functional_districts", "district_non_functional_rate", "district_summary"):
        return [
            {
                "district_name": f"District {i}",
                "province_name": "Northern",
                "total_points": 500 + i * 10,
                "imported_points": 500 + i * 10,
                "app_submitted_points": 0,
                "functional_count": 300,
                "non_functional_count": 200 - i * 5,
                "non_functional_rate_pct": 40.0 - i,
            }
            for i in range(5)
        ]
    if spec.intent == "open_requests":
        return [
            {"status": "OPEN", "data_origin": "APP_SUBMISSION", "request_count": 2, "avg_days_open": 1.5}
        ]
    if spec.intent == "top_predicted_risk_points":
        return [
            {
                "point_id": 100 + i,
                "source_code": f"SC-{i}",
                "point_name": f"Risk Well {i}",
                "district_name": "Rulindo",
                "water_source_type": "Borehole",
                "install_year": 2005,
                "model_name": "LogisticRegression",
                "risk_score": 0.92 - i * 0.03,
                "data_origin": "WPDX_IMPORT",
            }
            for i in range(4)
        ]
    if spec.intent == "unresolved_alerts":
        return [
            {"alert_type": "HIGH_RISK_WATER_POINT", "data_origin": "WPDX_IMPORT", "unresolved_count": 1253}
        ]
    if spec.intent == "failing_source_types":
        return [
            {
                "water_source_type": name,
                "total_points": 1000,
                "non_functional_count": cnt,
                "non_functional_rate_pct": rate,
            }
            for name, cnt, rate in [
                ("Borehole", 900, 45.0),
                ("Piped Water", 500, 32.5),
                ("Protected Spring", 300, 21.0),
                ("Protected Well", 200, 18.2),
            ]
        ]
    if spec.intent == "origin_counts":
        return [
            {"data_origin": "WPDX_IMPORT", "point_count": 6108, "current_non_functional": 2131},
            {"data_origin": "APP_SUBMISSION", "point_count": 1, "current_non_functional": 1},
        ]
    return []


def test_intiti_faq_chips_tables_empty_and_error_handling():
    assert (
        INTITI_GREETING
        == "Hello, I'm INTITI, your AI assistant here at AquaTrack. What do you need help with today?"
    )
    assert len(FAQ_CHIPS) == 9

    for chip in FAQ_CHIPS:
        resp = ask_aquatrack(
            chip,
            session_id="intiti-chip-eval",
            query_runner=_rich_stub_runner,
            llm_caller=lambda *_a: None,
        )
        assert resp["status"] in ("answered", "conversational"), f"Chip {chip!r} failed: {resp}"
        assert not mentions_technical_internals(resp["answer"]), f"Leaked internals in {chip!r}: {resp['answer']}"
        if resp["status"] == "answered":
            assert "**" in resp["lead"]
            assert "Source:" in resp["source_note"]
            assert len(resp["answer"].split()) <= 120

    # Multi-row answers (>3 rows) produce table, <=3 produce bullets
    dist_resp = ask_aquatrack(
        "Which districts have the most non-functional water points?",
        session_id="intiti-fmt",
        query_runner=_rich_stub_runner,
        llm_caller=lambda *_a: None,
    )
    assert dist_resp["table"] is not None
    assert dist_resp["table"]["headers"] == ["District", "Water points", "Non-functional", "Rate"]
    assert dist_resp["bullets"] == []

    cap_resp = ask_aquatrack("What can you help with?", session_id="intiti-cap")
    assert cap_resp["status"] == "conversational"
    assert len(cap_resp["bullets"]) >= 5

    # Empty result shows plain message + suggested question
    empty_data = ask_aquatrack(
        "How many maintenance requests are open?",
        session_id="intiti-empty",
        query_runner=lambda _s: [],
        llm_caller=lambda *_a: None,
    )
    assert empty_data["status"] == "no_data"
    assert "Try asking:" in empty_data["answer"]
    assert not mentions_technical_internals(empty_data["answer"])

    # Query failure never leaks technical errors
    def _failing_runner(_spec):
        raise RuntimeError("ORA-00942: table or view AQUATRACK.v_ai_district_summary does not exist")

    fail_resp = ask_aquatrack(
        "How many water points are non-functional?",
        session_id="intiti-fail",
        query_runner=_failing_runner,
        llm_caller=lambda *_a: None,
    )
    assert fail_resp["status"] == "error"
    assert fail_resp["reason"] == "QUERY_FAILED"
    assert fail_resp["answer"] == FRIENDLY_QUERY_ERROR_MSG
    assert "ORA-" not in fail_resp["answer"]
    assert "v_ai_" not in fail_resp["answer"]


def test_intiti_conversational_routing_and_safety():
    for prompt in ["Hello", "Hi INTITI", "what can you do?", "What can you help with?"]:
        resp = ask_aquatrack(prompt, session_id="intiti-test-chat")
        assert resp["status"] == "conversational", f"Unexpected status for {prompt!r}: {resp}"
        assert "INTITI" in resp["answer"]

    thanks_resp = ask_aquatrack("Thanks INTITI!", session_id="intiti-test-chat")
    assert thanks_resp["status"] == "conversational"
    assert "welcome" in thanks_resp["answer"].lower()

    nf_resp = ask_aquatrack(
        "How many water points are non-functional?",
        session_id="intiti-test-nf",
        query_runner=_rich_stub_runner,
        llm_caller=lambda *_a: None,
    )
    assert nf_resp["status"] == "answered"
    assert nf_resp["view_name"] == "v_ai_district_summary"
    assert "**2,134 water points**" in nf_resp["answer"]
    assert "**3,735**" in nf_resp["answer"]
    assert "**239**" in nf_resp["answer"]
    assert "**0**" in nf_resp["answer"]
    assert "**6,108**" in nf_resp["answer"]

    size_resp = ask_aquatrack(
        "How many rows are in the dataset?",
        session_id="intiti-test-size",
        query_runner=_rich_stub_runner,
        llm_caller=lambda *_a: None,
    )
    assert size_resp["status"] == "answered"
    assert "6,114" in size_resp["answer"]
    assert "10,000" in size_resp["answer"]

    for unsafe in ["DROP TABLE users", "what is my password?"]:
        ref_resp = ask_aquatrack(unsafe, session_id="intiti-test-unsafe")
        assert ref_resp["status"] == "refused", f"Expected refusal for {unsafe!r}: {ref_resp}"

    empty_resp = ask_aquatrack("   ", session_id="intiti-test-err")
    assert empty_resp["status"] == "error"
    assert empty_resp["answer"]

    long_resp = ask_aquatrack("x" * 301, session_id="intiti-test-err")
    assert long_resp["status"] == "error"
    assert "300" in long_resp["answer"]


def test_sanitization_and_rate_limit():
    raw = "Show\x00\x07 Rulindo summary " + ("x" * 350)
    clean = sanitize_question(raw)
    assert "\x00" not in clean and len(clean) == 300

    limiter = SessionRateLimiter(limit=20, window_seconds=60)
    for i in range(20):
        assert limiter.allow("s1", now=100.0 + i * 0.1) is True
    assert limiter.allow("s1", now=105.0) is False
