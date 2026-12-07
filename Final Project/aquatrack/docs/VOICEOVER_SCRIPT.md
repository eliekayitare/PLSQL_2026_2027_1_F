# AquaTrack Video Voiceover Script (Target: ~3:55, Silent MP4 Included)

Read smoothly along with **`AquaTrack_Demo_Silent.mp4`** (`1920x1080`). Each timestamp aligns with the on-screen scene cuts.

---

### `0:00 – 0:15` — Title & Problem Statement *(Title Slide)*
> "Hello! I'm **Munyurangabo Manzi Sonny**, Student ID `20251SEN186`, presenting **AquaTrack** — our Oracle PL/SQL and Python rural water point management, auditing, and risk prediction system for INSY 8311 at AUCA. AquaTrack centralizes Rwanda water-point records and fault workflows inside Oracle PL/SQL so teams know which points need maintenance first without unverified manual edits."

### `0:15 – 0:35` — Git Safety & Genuine Dataset *(Git + Dataset Verification Slide)*
> "All development took place strictly on my project branch, guarded by a pre-push hook that blocks pushes to `main`. Every record comes from the genuine Humanitarian Data Exchange WPdx Rwanda dataset — verified by SHA-256 checksum with **6,114 water-point rows** after skipping the HXL tag row, accepted as our verified dataset below 10,000 rows with zero fabricated history."

### `0:35 – 0:55` — Relational Architecture & Least Privilege *(ER Diagram Slide)*
> "The database schema under `AQUATRACK` spans **16 normalized tables** plus staging table `STG_WPDX_RAW`. Every primary key, foreign key, check constraint, and unique index is explicitly named. Notice `AQUATRACK_APP` holds zero direct table-write privileges on the 16 core tables — it only executes PL/SQL packages and reads views — while `AI_READER` can only select from read-only AI summary views."

### `0:55 – 1:20` — Batch Staging, Cleaning & Reconciliation *(ETL Reconciliation Slide)*
> "Using Python `executemany` and `pkg_load.run_load` inside Oracle, all **6,114 staged records** reconciled cleanly: **6,108 clean points** loaded as `WPDX_IMPORT`, while **6 pre-1950 points** in Rulindo dating from 1924 to 1948 were rejected to `REJECTED_ROWS` with `INVALID_INSTALL_YEAR`. Blank installation years (`42.4%`) remain preserved as `NULL` so valid points aren't discarded."

### `1:20 – 1:40` — PL/SQL Rules & Security Verification *(PL/SQL Rules & Tests Slide)*
> "All 11 business rules and triggers (`BR1–BR11`, `TR1–TR7`) were verified live in Oracle: inactive users trigger `ORA-20001`, unauthorized role calls trigger `ORA-20002`, outside-district actions raise `ORA-20005`, immutable audit logs raise `ORA-20008`, and direct `INSERT` attempts as `AI_READER` fail with `ORA-00942`."

### `1:40 – 2:10` — Exploratory Analysis & Quantified Findings *(Q1–Q5 Charts)*
> "From `analysis.ipynb`, three clear findings stand out. First, Northern Province holds **76.1%** of clean points (`4,650`), while southern and western districts like Ruhango (`308/308`) and Karongi (`54/54`) show **100.0%** recorded non-functional rates. Second, **100.0%** of Borehole records and **96.4%** of Piped Water records are non-functional versus only **13.6%** of Protected Wells, and `2010s` installations show **94.7%** failure versus **19.6%** in the `2020s`. Third, **100%** of staged coordinates sit cleanly inside Rwanda's bounds while **42.4%** lack an install year."

### `2:10 – 2:30` — ML Risk Scoring & Live Dashboard *(ROC-AUC Chart + `/dashboard`)*
> "Our Logistic Regression risk model improves test ROC-AUC from **0.7683** (district baseline) to **0.8547** (`+0.0864`), lifting F1 at threshold `0.70` from `0.4604` to `0.7417`. All **6,108 scored points** are written via `pkg_predict.store_predictions`, automatically raising **1,253** `PREDICTED_RISK` alerts via trigger `TR4` — visible right on our live Dashboard."

### `2:30 – 3:05` — Citizen & Technician Workflows *(Live Browser Demo)*
> "Switching to the live web app: after signing in as Citizen in Rulindo, we inspect water points clearly badged `WPDX_IMPORT` versus `APP_SUBMISSION`. Trying to report a fault outside Rulindo triggers PL/SQL's friendly `ORA-20005` alert cleanly on screen. Submitting a fault inside Rulindo succeeds, triggering `TR1` and `TR2`. Then, signed in as Technician, we assign the request and close it with a closing note of at least 10 characters — automatically restoring status via trigger `TR3`."

### `3:05 – 3:35` — Ask INTITI AI Assistant & Admin Governance *(Live Browser Demo)*
> "Next, **Ask INTITI** opens with a friendly greeting and clickable FAQ chips. Clicking chips like Rwanda water-point totals or districts with the most non-functional points streams a `typing...` indicator, then presents concise, bold direct numbers, readable tables, 1-decimal percentages, and plain source attribution with zero database internals exposed. Adversarial prompts like `'what is my password?'` are politely refused, and **New chat** resets the thread. Finally, the Admin portal verifies user activation, the immutable audit log, and batch load reconciliation."

### `3:35 – 3:55` — PL/SQL Highlights & Closing *(Code Highlights & Closing Slide)*
> "To close, here are two core PL/SQL patterns under the hood: `pkg_load.run_load` processing staged records in batches of 1,000 via `BULK COLLECT ... LIMIT 1000` and `FORALL`, and our `COMPOUND TRIGGER` `trg_mr_after_upd_closed`, which aggregates closed points per statement to avoid mutating-table `ORA-04091` errors. Thank you for watching — all verified work is committed to my student branch."
