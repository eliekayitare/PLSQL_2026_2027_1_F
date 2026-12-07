# AquaTrack Demo Runbook (3:30–3:45 Target, H.264 1920x1080)

Follow these steps in order before and during recording (`CLAUDE.md` Parts 19 & 25). Keep all passwords in a private note outside the screen capture area.

## Pre-Recording Fresh-Database Setup

1. Verify Git branch and clean working tree:
   ```powershell
   cd C:\Users\manzi\PLSQL_2026_2027_1_F
   git branch --show-current
   git status
   ```
2. In **Oracle SQL Developer**, run `sql/00_users_grants.sql` as `FREEPDB1_DBA` (`F5`), then run `sql/01_tables.sql` through `sql/10_ai_views.sql` in exact order as `AQUATRACK` (`F5` on each).
3. Stage and load the genuine WPdx Rwanda CSV (from `Final Project\`):
   ```powershell
   cd "C:\Users\manzi\PLSQL_2026_2027_1_F\Final Project"
   .\.venv\Scripts\python.exe aquatrack\python\loader\stage.py
   ```
   Note the printed `load_run_id` (e.g., `1`), then in SQL Developer run:
   ```sql
   EXEC pkg_load.run_load(1);
   ```
4. Train & store ML risk scores (`PREDICTION` + TR4 `PREDICTED_RISK` alerts):
   ```powershell
   .\.venv\Scripts\python.exe aquatrack\python\ml\train_and_score.py
   ```
5. Execute the notebook cells in `Final Project/aquatrack/notebooks/analysis.ipynb`.
6. Start Ollama (`ollama serve` / verify `llama3.2:3b` is pulled) and launch the Flask app:
   ```powershell
   cd "C:\Users\manzi\PLSQL_2026_2027_1_F\Final Project\aquatrack"
   ..\.venv\Scripts\python.exe -m flask --app python.app run
   ```
   Open `http://127.0.0.1:5000`.

---

## Segment-by-Segment Demo Script (Part 19)

| Time | Screen / Tool | Exact Commands & Clicks |
|---|---|---|
| `0:00 – 0:15` | Title slide | Show project title (**AquaTrack**), `INSY 8311`, **Munyurangabo Manzi Sonny (20251SEN186)**, and one-sentence problem summary. |
| `0:15 – 0:35` | PowerShell terminal | Run `git branch --show-current` and `git log --oneline --date=short` showing work only on `20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project`. |
| `0:35 – 0:55` | `docs/ER_DIAGRAM.png` + SQL Developer | Display ER diagram, then run the `USER_CONSTRAINTS` count query from `01_tables.sql` showing 16 tables and named PK/FK/CK/UQ counts. |
| `0:55 – 1:20` | SQL Developer | Show `EXEC pkg_load.run_load(1)` output, `SELECT * FROM data_source;`, `SELECT * FROM load_run;`, and 2 rows from `REJECTED_ROWS` (`INVALID_INSTALL_YEAR`). |
| `1:20 – 1:45` | SQL Developer | Run `tests/sql/test_br07_inactive_user.sql` and `tests/sql/test_br04_role_permissions.sql` showing `ORA-20001` and `ORA-20002` friendly messages. |
| `1:45 – 2:10` | Browser + SQL Developer | Log in as Citizen (`citizen.demo@aquatrack.test`), open a fault request at `/requests/new`, then query `WATER_POINT`, `ALERT`, and `AUDIT_LOG` in SQL Developer showing TR1, TR2, and TR5 results. |
| `2:10 – 2:35` | `notebooks/analysis.ipynb` | Scroll to Q1 & Q2/Q3 charts and state the 3 quantified findings with their exact source tables/views. |
| `2:35 – 2:55` | Notebook + Browser `/dashboard` | Show baseline vs. logistic regression ROC-AUC (`0.7683` vs. `0.8547`), then `/dashboard` top 10 predicted-risk water points. |
| `2:55 – 3:15` | Browser `/requests/new` & `/requests` | Attempt an outside-district request as Citizen to show the red `ORA-20005` alert banner; log in as Technician (`tech.demo@aquatrack.test`) and assign/close the Rulindo request on `/requests`. |
| `3:15 – 3:35` | Browser `/ask` (**Ask INTITI**) | Click the FAQ chip `"What is the non-functional rate by district?"` or `"Which districts have the most non-functional water points?"` (showing `typing...`, bold direct sentence, clean table, and `Source:` attribution with zero `v_ai_*` internals shown), then enter `"what is my password?"` (showing polite refusal) and click **New chat**. |
| `3:35 – 3:50` | Code editor | Briefly show `pkg_load` (`BULK COLLECT ... LIMIT 1000` + `FORALL`) and `trg_mr_after_upd_closed` (TR3 compound trigger), explaining each in one sentence. |
| `3:50 – 4:00` | Final slide | Thank the reviewer and show `git rev-parse --short HEAD`. |
