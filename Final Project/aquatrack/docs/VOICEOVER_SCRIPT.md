# AquaTrack Video Voiceover Script (Exact Match for `AquaTrack_Demo_Silent.mp4` — `4:04`)

Read smoothly along with **`AquaTrack_Demo_Silent.mp4`** (`1920x1080`, `25 fps`). Every timestamp below matches the exact scene transitions in the rendered video.

---

### `0:00 – 0:15` — Title & Problem Statement *(Title Slide)*
> "Hello! I'm **Munyurangabo Manzi Sonny**, Student ID `20251SEN186`, presenting **AquaTrack** — our Oracle PL/SQL and Python rural water point management, auditing, and risk prediction system for INSY 8311 at AUCA. AquaTrack centralizes Rwanda water-point records and fault workflows inside Oracle PL/SQL so maintenance teams know which points need repair first without unverified manual edits."

### `0:15 – 0:35` — Git Safety & Verified Dataset *(Git + Dataset Slide)*
> "All work stayed strictly in my project branch, protected by a pre-push hook blocking pushes to `main`. Every record comes from the genuine Humanitarian Data Exchange WPdx Rwanda dataset — verified by SHA-256 checksum with **6,114 water-point rows** after skipping the HXL tag row, accepted below the 10,000-row threshold with zero invented history."

### `0:35 – 0:55` — Relational Architecture & Least Privilege *(ER Diagram Slide)*
> "The `AQUATRACK` schema consists of **16 normalized tables** plus staging table `STG_WPDX_RAW`, with every constraint explicitly named. Notice `AQUATRACK_APP` has zero direct table-write privileges on core tables and operates only through PL/SQL packages and views, while `AI_READER` can only select from read-only AI summary views."

### `0:55 – 1:20` — Batch Staging, Cleaning & Reconciliation *(ETL Reconciliation Slide)*
> "Using Python batch staging and `pkg_load.run_load` inside Oracle, all **6,114 staged records** reconciled cleanly: **6,108 clean points** loaded as `WPDX_IMPORT`, while **6 pre-1950 points** in Rulindo (`1924` to `1948`) were archived in `REJECTED_ROWS` with `INVALID_INSTALL_YEAR`. Blank installation years (`42.4%`) remain `NULL` so valid records are preserved."

### `1:20 – 1:40` — PL/SQL Rules & Security Verification *(PL/SQL Rules & Tests Slide)*
> "All 11 business rules and triggers (`BR1–BR11`, `TR1–TR7`) passed live verification in SQL Developer (`12/12` scripts, `9/9` triggers enabled): inactive users raise `ORA-20001`, unauthorized role actions raise `ORA-20002`, outside-district actions raise `ORA-20005`, immutable audit rows raise `ORA-20008`, and `AI_READER` `INSERT` attempts fail with `ORA-00942`."

### `1:40 – 2:10` — Exploratory Analysis & Quantified Findings *(Charts Q1, Q2, Q3, Q5)*
> "From `analysis.ipynb`, three findings stand out. First (`1:40`), Northern Province holds **76.1%** of clean points (`4,650`), while Ruhango (`308/308`) and several southern and western districts record **100.0%** non-functional rates, and Boreholes show **100.0%** failure versus **13.6%** for Protected Wells. Next (`1:55`), `2010s` installations exhibit **94.7%** failure versus **19.6%** in the `2020s`, and **100%** of coordinates lie inside Rwanda while **42.4%** miss install year."

### `2:10 – 2:22` — ML Risk Scoring Overview *(ML Evaluation Slide)*
> "Our Logistic Regression risk model improves test ROC-AUC from **0.7683** (district baseline) to **0.8547** (`+0.0864` gain), lifting F1 at threshold `0.70` to `0.7417`. All **6,108 scored points** are saved via `pkg_predict.store_predictions`, automatically raising **1,253** `PREDICTED_RISK` alerts through trigger `TR4`."

### `2:22 – 2:57` — Live Citizen Workflow *(Browser Capture: Login, Dashboard, Points, Boundary Rule)*
> "Now in the live web app, signing in as Citizen opens the interactive **Dashboard** with KPI cards, charts, and top high-risk points. On **Water Points**, imported vs app-submitted records carry clear provenance badges. On **Report Fault**, picking a point outside Rulindo triggers PL/SQL's friendly `ORA-20005` error alert on screen, whereas submitting inside Rulindo opens the fault cleanly (`TR1` and `TR2`)."

### `2:57 – 3:11` — Live Technician Workflow *(Browser Capture: Requests Board)*
> "Switching to the Technician account on the **Requests Board**, we assign the Rulindo fault request and close it with a closing note of at least 10 characters — automatically updating status via trigger `TR3` and recording the immutable `AUDIT_LOG` trail."

### `3:11 – 3:44` — Ask INTITI AI Assistant & Admin Governance *(Browser Capture: Chat & Admin Views)*
> "Finally, **Ask INTITI** greets us with clickable FAQ chips. Tapping Rwanda water-point totals shows the typing indicator, **6,109** points with clean bullets and plain source attribution; tapping top districts renders a full formatted table (`25.0%` Rulindo, `100.0%` Ruhango) with zero SQL or view names exposed. Asking `'what is my password?'` is politely refused, and **New chat** resets the thread. Switching to **Admin**, we inspect the immutable **Audit Log** and batch **Load Report & Rejects**."

### `3:44 – 3:56` — PL/SQL Engineering Highlights *(Code Slide)*
> "Under the hood, `pkg_load.run_load` processes staged rows efficiently using `BULK COLLECT ... LIMIT 1000` and `FORALL`, while `trg_mr_after_upd_closed` uses a PL/SQL `COMPOUND TRIGGER` to prevent mutating-table `ORA-04091` errors when updating water points per closed statement."

### `3:56 – 4:04` — Closing *(Final Slide)*
> "Thank you for watching — all verified SQL scripts, Python pipelines, live tests, and documentation are pushed cleanly to my student branch."
