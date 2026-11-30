# Step 3: PL/SQL cleaning, rejects and load report (run and validate)

## What this step delivers

| Guide requirement | Where |
|---|---|
| "Use PL/SQL to clean the data" | `CLEAN_PKG` (`08_clean_pkg.sql`) |
| "Use BULK COLLECT and FORALL" | cursor `c_stg` + `BULK COLLECT … LIMIT 5000`; two `FORALL` inserts (good rows, bad rows); `SAVE EXCEPTIONS` turns a row refused by a constraint into a reject |
| "Bad rows go to a reject table with the reason" (proposal BR6) | `REJECTED_RECORD`: category, reason code, readable reason, original line |
| "A report showing how many rows were loaded and rejected" | view `V_LOAD_REPORT` (with balance check) and `V_REJECT_SUMMARY` |
| Proposal BR2 (required fields / format), BR3 (duplicates), BR5 (valid status), BR7 (weights) | function `check_row` (14 rules) |
| Trigger that fills calculated values (first of the ≥4 automatic actions) | `TRG_RESPONDENT_DERIVE` (`07_util_pkg.sql`) |
| Show rules failing on purpose | `10_test_cleaning.sql` (16 test rows, then cleaned away) |

## Run (XE_LFS_OWNER, F5, Dbms Output panel on)

| # | File | Takes | What it does |
|---|---|---|---|
| 1 | `sql/07_util_pkg.sql` | 2 s | Helper functions + the calculated-values trigger |
| 2 | `sql/08_clean_pkg.sql` | 2 s | Cleaning package + 2 report views |
| 3 | `sql/09_run_cleaning.sql` | 2–6 min | Cleans all 9 years, shows the load report and proof |
| 4 | `sql/10_test_cleaning.sql` | ~1 min | Bad test rows, then clean-up |

## Expected results

**#1 (07):** `UTIL_PKG` package and body and `TRG_RESPONDENT_DERIVE` all `VALID`. Function test row:
`Y  N  26-30  65+  Y  N  2  1  5  4`

**#2 (08):** `CLEAN_PKG` package and body, `V_LOAD_REPORT`, `V_REJECT_SUMMARY` all `VALID`, and `No errors.`

**#3 (09), Dbms Output** (batch numbers and seconds may differ):
```
Year   Batch    Staged    Loaded  Rejected  Excluded   Balance     Sec
2017       1     77761     45526         0     32235        OK      ..
2018       2     76670     45297         0     31373        OK
2019       3     81778     48741         0     33037        OK
2020       4     70172     41942       164     28066        OK
2021       5     71947     43053         0     28894        OK
2022       6     70424     42302         0     28122        OK
2023       7     71849     43418         0     28431        OK
2024       8    102562     61824         0     40738        OK
2025       9    100852     61340         2     39510        OK
```
Totals: **staged 724,015 = loaded 433,443 + rejected 166 + excluded 290,406** → `OK`

Reject reasons: `OUT_OF_SCOPE / AGE_BELOW_WORKING_AGE` every year, `DUPLICATE / EXACT_DUPLICATE` 164 (2020) and 2 (2025). No `INVALID` rows: the official data has no broken codes. Step #4 proves those rules work.

Section 3 (clean table):

| Year | respondents | youth_16_30 | education_derived | education_unknown | area_not_recorded | income_outliers |
|---|---|---|---|---|---|---|
| 2017 | 45,526 | 21,878 | 45,526 | 0 | 0 | 12 |
| 2018 | 45,297 | 21,409 | 45,297 | 0 | 0 | 11 |
| 2019 | 48,741 | 22,809 | 2 | 0 | 48,741 | 0 |
| 2020 | 41,942 | 19,704 | 0 | 2 | 0 | 12 |
| 2021 | 43,053 | 19,604 | 8 | 0 | 0 | 0 |
| 2022 | 42,302 | 18,841 | 0 | 0 | 0 | 9 |
| 2023 | 43,418 | 18,981 | 0 | 0 | 0 | 7 |
| 2024 | 61,824 | 27,213 | 0 | 0 | 0 | 7 |
| 2025 | 61,340 | 26,289 | 0 | 0 | 0 | 12 |

Section 4, **official check 2021:** `7718871  4166625  3287697  878929` (equals NISR table B.6)

Unemployment rate / youth unemployment rate:
2017 17.27 / 21.31 · 2018 15.13 / 18.73 · 2019 15.24 / 19.45 · 2020 17.82 / 22.42 · 2021 21.09 / 26.50 · 2022 20.54 / 25.62 · 2023 17.24 / 20.81 · 2024 14.93 / 18.50 · 2025 12.41 / 14.70

**#4 (10), test rows:**

| test_id | test case | result | reason_code |
|---|---|---|---|
| 900001 | age is text | INVALID | FORMAT_ERROR |
| 900002 | sex missing | INVALID | MISSING_REQUIRED |
| 900003 | child aged 12 | OUT_OF_SCOPE | AGE_BELOW_WORKING_AGE |
| 900004 | copy of row 1 | DUPLICATE | EXACT_DUPLICATE |
| 900005 | no labour status | INVALID | MISSING_STATUS |
| 900006 | sex code 3 | INVALID | INVALID_SEX |
| 900007 | age 150 | INVALID | INVALID_AGE |
| 900008 | district 99 | INVALID | INVALID_DISTRICT |
| 900009 | province 5 + district 11 | INVALID | PROVINCE_MISMATCH |
| 900010 | labour status 7 | INVALID | INVALID_STATUS |
| 900011 | weight 0 | INVALID | INVALID_WEIGHT |
| 900012 | urban/rural code 3 | INVALID | INVALID_AREA |
| 900013 | education code 9 | INVALID | INVALID_EDUCATION |
| 900014 | negative income | INVALID | INVALID_CASH |
| 900015 | round too big for column | INVALID | DB_CONSTRAINT (ORA-01438) |
| 900016 | VALID youth, high income | LOADED | |

Valid test row: `age 25, is_youth Y, age_group 21-25, cash 5000000, cash_outlier Y` (filled by the trigger).
Batch with test rows: `102578 staged = 61825 loaded + 14 rejected + 40739 excluded → OK`.
After clean-up: `102562 = 61824 + 0 + 40738 → OK`.

**Send back:** the Dbms Output of #3, screenshots of sections 1, 2 and 4 of #3, and the test table of #4.

## How to explain it in the demo

- **How does it work?** The cursor turns text into numbers (`TO_NUMBER … DEFAULT NULL ON CONVERSION ERROR`) and looks up district and status. `check_row` returns the first broken rule, or NULL. The loop puts each row in a "good" or "bad" list, and two FORALL statements write them.
- **Why validate in PL/SQL and not only with constraints?** A constraint just refuses a row. The package knows *why* and keeps the row with a readable reason. Constraints remain as a second safety net: row 900015 passed the 14 checks but its round number is too big for the column, and `SAVE EXCEPTIONS` still kept it as a reject (`DB_CONSTRAINT`) instead of stopping the whole load.
- **Why BULK COLLECT + FORALL?** About 724,000 rows. Fetching 5,000 at a time and inserting in bulk avoids 724,000 separate context switches between PL/SQL and SQL.
- **Excluded vs rejected:** a 12-year-old is not an error, just outside the study (working age is 16+). That's why the category is `OUT_OF_SCOPE`, kept apart from `INVALID`.
- **Duplicates:** the first copy is kept and later copies are rejected, with the id of the first copy in the reason. Removing them changes the 2020 rate by only 0.03 points.
- **Proof of correctness:** the clean 2021 data gives exactly NISR's published totals.
