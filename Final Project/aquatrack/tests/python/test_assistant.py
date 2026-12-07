"""Tests for Ask AquaTrack validators, intent router, YAML eval sets, and rate limiter."""

from __future__ import annotations

from pathlib import Path
import sys

import yaml

AQUATRACK_ROOT = Path(__file__).resolve().parents[2]
if str(AQUATRACK_ROOT) not in sys.path:
    sys.path.insert(0, str(AQUATRACK_ROOT))

from python.assistant.queries import route_intent
from python.assistant.service import ask_aquatrack
from python.assistant.validators import (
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
    assert "2372" in res["answer"]


def test_intiti_conversational_routing_and_safety():
    assert (
        INTITI_GREETING
        == "Hello, I'm INTITI, your AI assistant here at AquaTrack. What do you need help with today?"
    )

    for prompt in ["Hello", "Hi INTITI", "what can you do?"]:
        resp = ask_aquatrack(prompt, session_id="intiti-test-chat")
        assert resp["status"] == "conversational", f"Unexpected status for {prompt!r}: {resp}"
        assert "INTITI" in resp["answer"]

    thanks_resp = ask_aquatrack("Thanks INTITI!", session_id="intiti-test-chat")
    assert thanks_resp["status"] == "conversational"
    assert "welcome" in thanks_resp["answer"].lower()

    def _stub_runner(spec):
        if spec.intent == "national_totals":
            return [
                {
                    "total_points": 6108,
                    "imported_points": 6108,
                    "app_submitted_points": 0,
                    "test_points": 0,
                    "functional_count": 3736,
                    "partial_count": 241,
                    "non_functional_count": 2131,
                    "non_functional_rate_pct": 34.89,
                }
            ]
        return []

    nf_resp = ask_aquatrack(
        "How many water points are non-functional?",
        session_id="intiti-test-nf",
        query_runner=_stub_runner,
        llm_caller=lambda *_a: None,
    )
    assert nf_resp["status"] == "answered"
    assert nf_resp["view_name"] == "v_ai_district_summary"
    assert "2131" in nf_resp["answer"]

    size_resp = ask_aquatrack(
        "How many rows are in the dataset?",
        session_id="intiti-test-size",
        query_runner=_stub_runner,
        llm_caller=lambda *_a: None,
    )
    assert size_resp["status"] == "answered"
    assert "6,114" in size_resp["answer"]
    assert "10,000" in size_resp["answer"] or "10000" in size_resp["answer"]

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
