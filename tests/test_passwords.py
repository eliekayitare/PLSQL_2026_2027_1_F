"""Unit tests for database/passwords.py (no database needed).

Run from the project root (venv active):
    python -m tests.test_passwords
Evidence: docs/evidence/phase5/test_passwords.txt
"""

from __future__ import annotations

import hashlib
import re
import sys
from pathlib import Path

from database.passwords import (ALGORITHM, ITERATIONS, hash_password, hash_with_params,
                                password_problems)

EVIDENCE = Path(__file__).resolve().parent.parent / "docs" / "evidence" / "phase5" / "test_passwords.txt"
# The CHECK constraint CK_APP_USERS_PASSWORD_FORMAT, as a Python regex
DB_FORMAT = re.compile(r"^pbkdf2_sha256\$[0-9]{5,7}\$[^$]{16,}\$[^$]{32,}$")


def main() -> int:
    results: list[tuple[bool, str, str]] = []

    def check(name: str, ok: bool, detail: str = "") -> None:
        results.append((ok, name, detail))

    # 1. The primitive matches the published test vector (RFC 7914, section 11)
    vector = hashlib.pbkdf2_hmac("sha256", b"passwd", b"salt", 1, 64).hex()
    check("PBKDF2-HMAC-SHA256 = RFC 7914 test vector",
          vector.startswith("55ac046e56e3089fec1691c22544b605"), vector[:32] + "...")

    # 2. Format accepted by the database constraint
    h = hash_password("correct horse battery staple")
    check("hash matches the APP_USERS CHECK format", bool(DB_FORMAT.match(h)), h[:30] + "...")
    check(f"uses {ALGORITHM} with {ITERATIONS:,} iterations", h.startswith(f"{ALGORITHM}${ITERATIONS}$"))
    check("hash does not contain the password", "correct horse" not in h)

    # 3. Salt: same password -> different hashes; login recomputation matches
    h2 = hash_password("correct horse battery staple")
    check("random salt: same password, different hashes", h != h2)
    params = h.rsplit("$", 1)[0]
    check("login recomputation with the stored params matches",
          hash_with_params("correct horse battery staple", params) == h)
    check("a wrong password does not match",
          hash_with_params("correct horse battery stapl3", params) != h)

    # 4. Password policy
    check("short password refused", bool(password_problems("Short1!", "coach")))
    check("password containing the username refused",
          bool(password_problems("my-coach1-password", "coach1")))
    check("long passphrase accepted", password_problems("blue river under the bridge", "coach1") == [])

    lines = ["=== database/passwords.py tests ==="]
    lines += [f"{'PASS' if ok else 'FAIL'}  {name:<52}{detail}" for ok, name, detail in results]
    failed = sum(not ok for ok, _, _ in results)
    lines.append(f"=== Result: {len(results) - failed} passed, {failed} failed ===")
    text = "\n".join(lines)
    print(text)
    EVIDENCE.parent.mkdir(parents=True, exist_ok=True)
    EVIDENCE.write_text(text + "\n", encoding="utf-8")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
