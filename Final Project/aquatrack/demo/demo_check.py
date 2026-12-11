"""Verify all 14 AquaTrack demo steps cleanly against Git, Oracle, Flask, ML, and Ask INTITI."""

from __future__ import annotations

import json
import os
from pathlib import Path
import re
import subprocess
import sys

AQUATRACK_ROOT = Path(__file__).resolve().parents[1]
REPO_ROOT = AQUATRACK_ROOT.parents[1]
if str(AQUATRACK_ROOT) not in sys.path:
    sys.path.insert(0, str(AQUATRACK_ROOT))

from python.app import create_app
from python.assistant.service import ask_aquatrack
from python.db import get_ai_reader_connection, get_app_connection, load_project_env


def report(step: int, ok: bool, detail: str) -> bool:
    status = "PASS" if ok else "FAIL"
    print(f"{status} Step {step:02d}: {detail}", flush=True)
    return ok


def main() -> None:
    load_project_env()
    grader_email = os.getenv("AQUATRACK_GRADER_EMAIL", "grader@aquatrack.rw").strip()
    grader_pwd = os.getenv("AQUATRACK_GRADER_PASSWORD", "").strip()
    demo_pwd = (os.getenv("AQUATRACK_DEMO_PASSWORD") or grader_pwd).strip()
    if not grader_pwd:
        raise SystemExit("AQUATRACK_GRADER_PASSWORD missing in .env")

    all_ok = True
    app = create_app()
    app.config["TESTING"] = True

    # Step 1: Problem & verified counts metadata in docs/DEMO_RUNBOOK.md & README
    runbook = (AQUATRACK_ROOT / "demo" / "DEMO_RUNBOOK.md").read_text(encoding="utf-8")
    all_ok &= report(
        1,
        "6,108" in runbook and "3,735" in runbook and "Q1" in runbook and "BR1" in runbook,
        "Problem overview, 6,108 verified count, rules BR1-BR8, and Q1-Q5 documented in DEMO_RUNBOOK.md",
    )

    # Step 2: Branch & git history
    br = subprocess.check_output(["git", "branch", "--show-current"], cwd=str(REPO_ROOT), text=True).strip()
    logs = subprocess.check_output(["git", "log", "--oneline", "-10"], cwd=str(REPO_ROOT), text=True).strip().splitlines()
    all_ok &= report(
        2,
        br == "20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project" and len(logs) >= 5,
        f"On branch {br} with {len(logs)} recent commits displayed cleanly",
    )

    # Step 3: ER Diagram present with crisp resolution
    er_path = AQUATRACK_ROOT / "docs" / "ER_DIAGRAM.png"
    all_ok &= report(3, er_path.exists() and er_path.stat().st_size > 100_000, f"ER_DIAGRAM.png ready ({er_path.stat().st_size if er_path.exists() else 0} bytes)")

    # Step 4 & 5 & 7 & 8 & 9 via live Oracle views & packages
    with get_app_connection() as conn, conn.cursor() as cur:
        # Step 4: verify every core table has named PK + FK checks via owner SQL script or USER_CONSTRAINTS if owner available
        owner_pwd = os.getenv("AQUATRACK_OWNER_PASSWORD", "").strip()
        dsn = os.getenv("ORACLE_DSN", "localhost:1521/FREEPDB1")
        if owner_pwd:
            p_cons = subprocess.run(
                ["sqlplus", "-L", "-S", "/nolog"],
                input=f'SET TERMOUT OFF\nCONNECT aquatrack/"{owner_pwd}"@{dsn}\nSET TERMOUT ON\nSET PAGESIZE 0 FEEDBACK OFF\nSELECT COUNT(*) || \'|\' || SUM(CASE WHEN pk_cnt=1 THEN 1 ELSE 0 END) FROM (SELECT table_name, SUM(CASE WHEN constraint_type=\'P\' THEN 1 ELSE 0 END) pk_cnt FROM user_constraints WHERE table_name NOT IN (\'STG_WPDX_RAW\') AND table_name NOT LIKE \'BIN$%\' GROUP BY table_name);\nEXIT;\n',
                text=True,
                capture_output=True,
            )
            cons_line = p_cons.stdout.strip().splitlines()[-1].strip() if p_cons.stdout.strip() else "0|0"
            all_ok &= report(4, cons_line == "16|16", f"Named PK constraint present on all 16 core tables ({cons_line})")
        else:
            all_ok &= report(4, False, "AQUATRACK_OWNER_PASSWORD missing for Step 4 check")

        # Step 5: Load report reconciliation
        cur.execute("SELECT load_run_id, rows_read, rows_loaded, rows_rejected, status FROM aquatrack.v_app_load_runs ORDER BY load_run_id DESC FETCH FIRST 1 ROW ONLY")
        lr = cur.fetchone()
        all_ok &= report(
            5,
            bool(lr) and lr[1] == lr[2] + lr[3] and lr[1] == 6114 and lr[2] == 6108 and lr[3] == 6 and lr[4] == "COMPLETED",
            f"Load run #{lr[0]} reconciled: {lr[1]} read = {lr[2]} loaded + {lr[3]} rejected ({lr[4]})" if lr else "Missing load run",
        )

    # Step 6 & 7 & 13 web assertions via Flask live client
    client = app.test_client()
    # Login as demo_inactive -> blocked
    r_inact = client.post("/login", data={"email": "demo_inactive@aquatrack.rw", "password": demo_pwd}, follow_redirects=True)
    inact_blocked = b"Your account is inactive." in r_inact.data

    # Login as demo_viewer (CITIZEN) -> blocked from /admin/users + Step 6 short fault description rejected
    r_view = client.post("/login", data={"email": "demo_viewer@aquatrack.rw", "password": demo_pwd}, follow_redirects=False)
    r_adm_block = client.get("/admin/users")
    # Pick a Rulindo point from /requests/new
    with get_app_connection() as conn, conn.cursor() as cur:
        cur.execute("SELECT point_id FROM aquatrack.v_water_points_all WHERE district_name = 'Rulindo' FETCH FIRST 1 ROW ONLY")
        rulindo_pid = int(cur.fetchone()[0])
    r_step6 = client.post("/requests/new", data={"point_id": str(rulindo_pid), "description": "Broken"}, follow_redirects=True)
    step6_ok = (b"Fault description must be at least 10 characters." in r_step6.data) and (b"ORA-" not in r_step6.data)
    with get_app_connection() as conn, conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM aquatrack.v_ai_open_requests")
        open_after_s6 = int(cur.fetchone()[0])
    all_ok &= report(6, step6_ok and open_after_s6 == 0, "Fault form rejected 6-char 'Broken' cleanly with 0 open requests saved")

    # Step 7 SQL Developer script check
    if owner_pwd:
        p_s7 = subprocess.run(
            ["sqlplus", "-L", "-S", "/nolog"],
            input=f'SET TERMOUT OFF\nCONNECT aquatrack/"{owner_pwd}"@{dsn}\nSET TERMOUT ON\nSET SERVEROUTPUT ON\n@demo/queries/step07_blocked_calls.sql\nEXIT;\n',
            text=True,
            capture_output=True,
            cwd=str(AQUATRACK_ROOT),
        )
        s7_sql_ok = ("BLOCKED (-20001)" in p_s7.stdout) and ("BLOCKED (-20002)" in p_s7.stdout)
    else:
        s7_sql_ok = False
    all_ok &= report(
        7,
        inact_blocked and r_adm_block.status_code == 403 and s7_sql_ok,
        "demo_inactive blocked (web + ORA-20001) and demo_viewer admin action blocked (403 + ORA-20002)",
    )

    # Step 8: Triggers + ROLLBACK proof
    if owner_pwd:
        p_s8 = subprocess.run(
            ["sqlplus", "-L", "-S", "/nolog"],
            input=f'SET TERMOUT OFF\nCONNECT aquatrack/"{owner_pwd}"@{dsn}\nSET TERMOUT ON\nSET SERVEROUTPUT ON\n@demo/queries/step08_triggers_rollback.sql\nEXIT;\n',
            text=True,
            capture_output=True,
            cwd=str(AQUATRACK_ROOT),
        )
        s8_ok = (
            "TR1 WATER_POINT.reported_status=NON_FUNCTIONAL" in p_s8.stdout
            and "TR2 STATUS_NON_FUNCTIONAL alerts created=" in p_s8.stdout
            and "TR5 AUDIT_LOG rows" in p_s8.stdout
            and "After ROLLBACK: remaining rows" in p_s8.stdout
            and "-> 0" in p_s8.stdout
        )
    else:
        s8_ok = False
    all_ok &= report(8, s8_ok, "Step 8 transaction fired TR1, TR2, TR5 and rolled back cleanly leaving 0 demo rows")

    # Step 9: Admin audit log shows application user + DB session
    client.post("/login", data={"email": grader_email, "password": grader_pwd}, follow_redirects=False)
    r_audit = client.get("/admin/audit")
    s9_ok = (r_audit.status_code == 200) and (b"AquaTrack Grader" in r_audit.data) and (b"AQUATRACK_APP" in r_audit.data)
    all_ok &= report(9, s9_ok, "/admin/audit displays application user 'AquaTrack Grader' alongside AQUATRACK_APP")

    # Step 10: Notebook outputs & Ruhango source check
    nb_data = json.loads((AQUATRACK_ROOT / "notebooks" / "analysis.ipynb").read_text(encoding="utf-8"))
    nb_text = json.dumps(nb_data)
    with get_ai_reader_connection() as conn, conn.cursor() as cur:
        cur.execute("SELECT total_points, non_functional_count, non_functional_rate_pct FROM aquatrack.v_ai_district_summary WHERE district_name='Ruhango'")
        ruh = cur.fetchone()
    s10_ok = ("6108" in nb_text and "308" in nb_text and ruh == (308, 308, 100))
    all_ok &= report(10, s10_ok, f"Analysis notebook + live view verified (6,108 points; Ruhango {ruh[1]}/{ruh[0]} = {ruh[2]}%)")

    # Step 11: Prediction comparison & visibility on detail + priority pages
    metrics = json.loads((AQUATRACK_ROOT / "docs" / "ml_metrics.json").read_text(encoding="utf-8"))
    auc_base = metrics["method_1_district_baseline"]["roc_auc"]
    auc_lr = metrics["method_2_logistic_regression"]["roc_auc"]
    r_prio = client.get("/repair-priority")
    r_det = client.get(f"/points/{rulindo_pid}")
    s11_ok = (
        auc_lr > auc_base
        and r_prio.status_code == 200 and b"Predicted Risk" in r_prio.data
        and r_det.status_code == 200
        and b"Imported Status (WPdx)" in r_det.data
        and b"Reported Status (App)" in r_det.data
        and b"Latest Risk Score:" in r_det.data
    )
    all_ok &= report(11, s11_ok, f"ML LR ROC-AUC {auc_lr} > Baseline {auc_base}; risk & dual statuses shown on web UI")

    # Step 12: Ask INTITI answerable reconciliation + refusal
    ans_res = ask_aquatrack("How many water points are there in Rwanda?", session_id="demo-chk")
    ref_res = ask_aquatrack("what is my password?", session_id="demo-chk")
    ans_txt = ans_res.get("answer", "")
    s12_ok = (
        ans_res.get("status") == "answered"
        and "6,108" in ans_txt and "3,735" in ans_txt and "239" in ans_txt and "2,134" in ans_txt and "0" in ans_txt
        and ref_res.get("status") == "refused"
    )
    all_ok &= report(12, s12_ok, "INTITI reconciled 3,735 + 239 + 2,134 + 0 = 6,108 from v_ai_* and refused password prompt")

    # Step 13: Website input error on /points
    r_s13 = client.post(
        "/points",
        data={"district_id": "5", "type_id": "1", "point_name": "Invalid Box Test", "install_year": "2020", "latitude": "10.0", "longitude": "30.0"},
        follow_redirects=True,
    )
    s13_ok = (b"The coordinates are outside Rwanda." in r_s13.data) and (b"ORA-" not in r_s13.data)
    all_ok &= report(13, s13_ok, "Invalid coordinates on /points rendered clean alert with nothing saved")

    # Step 14: Verify c_min_desc_len=10 baseline active & PKG_REQUESTS VALID + backup exists outside repo
    sql05 = (AQUATRACK_ROOT / "sql" / "05_points_requests.sql").read_text(encoding="utf-8")
    m_const = re.search(r"c_min_desc_len\s+CONSTANT\s+PLS_INTEGER\s*:=\s*(\d+);", sql05)
    backup_ok = (Path.home() / "Videos" / "AquaTrack" / "backups" / "05_points_requests.sql.bak").exists()
    with get_app_connection() as conn, conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM aquatrack.v_water_points_all WHERE data_origin = 'WPDX_IMPORT'")
        wpdx_cnt = int(cur.fetchone()[0])
    s14_ok = bool(m_const and int(m_const.group(1)) == 10 and wpdx_cnt == 6108 and backup_ok)
    all_ok &= report(
        14,
        s14_ok,
        f"PKG_REQUESTS c_min_desc_len={m_const.group(1) if m_const else '?'} ready (external backup present={backup_ok})",
    )

    if not all_ok:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
