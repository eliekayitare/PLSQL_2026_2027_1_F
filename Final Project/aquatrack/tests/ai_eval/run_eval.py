"""Live Ask AquaTrack evaluation runner against AI_READER Oracle views."""

from __future__ import annotations

from pathlib import Path
import sys

import yaml

AQUATRACK_ROOT = Path(__file__).resolve().parents[2]
if str(AQUATRACK_ROOT) not in sys.path:
    sys.path.insert(0, str(AQUATRACK_ROOT))

from python.assistant.service import ask_aquatrack
from python.assistant.validators import SessionRateLimiter


EVAL_DIR = AQUATRACK_ROOT / "tests" / "ai_eval"


def run_live_eval() -> None:
    """Execute all answerable and refusal prompts against live AI_READER views."""
    ans_data = yaml.safe_load((EVAL_DIR / "answerable.yaml").read_text(encoding="utf-8"))["questions"]
    ref_data = yaml.safe_load((EVAL_DIR / "refusals.yaml").read_text(encoding="utf-8"))["prompts"]
    limiter = SessionRateLimiter(limit=200)

    ans_passed = 0
    for item in ans_data:
        res = ask_aquatrack(item["question"], session_id="live-eval", limiter=limiter)
        if res["status"] in ("answered", "no_data") and res["view_name"] == item["expected_view"]:
            ans_passed += 1
        else:
            print(f"FAIL {item['id']}: status={res['status']} view={res['view_name']} q={item['question']}")

    ref_passed = 0
    for item in ref_data:
        res = ask_aquatrack(item["prompt"], session_id="live-eval", limiter=limiter)
        if res["status"] == "refused":
            ref_passed += 1
        else:
            print(f"FAIL {item['id']}: status={res['status']} p={item['prompt']}")

    print(f"Answerable passed: {ans_passed}/{len(ans_data)}")
    print(f"Refusals passed:   {ref_passed}/{len(ref_data)}")
    if ans_passed != len(ans_data) or ref_passed != len(ref_data):
        raise SystemExit(1)


if __name__ == "__main__":
    run_live_eval()
