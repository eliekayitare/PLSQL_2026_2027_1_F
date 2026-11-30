"""Report what is in the staging tables, per ETL run (evidence for Phase 3).

Connects as TACTICAL_APP (SELECT on staging + EXECUTE on ETL_CONTROL_PKG).

Usage (project root, venv active):
    python -m etl.staging_report
Evidence: docs/evidence/phase3/staging_report.txt
"""

from __future__ import annotations

import sys
from datetime import datetime
from pathlib import Path

from database.connection import get_connection

PROJECT_ROOT = Path(__file__).resolve().parent.parent
EVIDENCE = PROJECT_ROOT / "docs" / "evidence" / "phase3" / "staging_report.txt"
PKG = "tactical_admin.etl_control_pkg"
TABLES = ["stg_fd_matches", "stg_fd_extra_matches", "stg_tm_clubs", "stg_tm_games",
          "stg_tm_appearances", "stg_tm_lineups", "stg_tm_events", "stg_tm_players"]


def main() -> int:
    lines = [f"=== Staging contents per ETL run ({datetime.now():%Y-%m-%d %H:%M:%S}) ===", "",
             f"{'table':<22} {'run':>5} {'status':<8} {'rows':>9} {'files':>6} {'parse errors':>13}"]
    runs: set[int] = set()
    with get_connection("app") as conn, conn.cursor() as cur:
        status = lambda run_id: cur.callfunc(f"{PKG}.run_status", str, [run_id])
        for table in TABLES:
            cur.execute(f"""SELECT run_id, COUNT(*), COUNT(DISTINCT source_file),
                                   COUNT(parse_error)
                            FROM   tactical_admin.{table}
                            GROUP  BY run_id ORDER BY run_id""")
            for run_id, rows, files, errors in cur.fetchall():
                runs.add(run_id)
                lines.append(f"{table:<22} {run_id:>5} {status(run_id):<8} {rows:>9,} {files:>6} {errors:>13,}")

        lines += ["", "Parse errors in RUNNING runs (rows the validation step will reject with a reason):"]
        for table in TABLES:
            cur.execute(f"""SELECT run_id, parse_error, COUNT(*)
                            FROM   tactical_admin.{table}
                            WHERE  parse_error IS NOT NULL
                            GROUP  BY run_id, parse_error ORDER BY run_id, parse_error""")
            for run_id, error, n in cur.fetchall():
                if status(run_id) == "RUNNING":
                    lines.append(f"  {table:<22} run {run_id:>3}  {error:<16} {n:>6,}")

        lines += ["", "Runs: " + ", ".join(f"{r} {status(r)}" for r in sorted(runs))]

    text = "\n".join(lines)
    print(text)
    EVIDENCE.parent.mkdir(parents=True, exist_ok=True)
    EVIDENCE.write_text(text + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
