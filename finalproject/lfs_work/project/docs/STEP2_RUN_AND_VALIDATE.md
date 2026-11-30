# Step 2: Staging, raw data and unstructured documents (run and validate)

## What this step delivers

| Guide / instructor requirement | Where |
|---|---|
| "Load the raw data into staging tables first (an external table works best for large files)" | `04_external_tables.sql`: 9 external tables plus 1 for codebooks |
| "Show the original data before you cleaned them" | `06_run_staging.sql`, sections 3a–3c |
| "Structured and unstructured" data | `SURVEY_DOCUMENT` (README and codebook as CLOB), `CODE_LABEL` (codes extracted from free text with REGEXP), Kinyarwanda free-text answers kept in `raw_record` |
| Find the real problems in the data | `06_run_staging.sql`, section 4 (fixed in Step 3) |
| PL/SQL: package, explicit cursor, custom error codes, dynamic SQL, LOB handling, REGEXP | `05_staging_pkg.sql` (`STAGE_PKG`) |

## Run (connection XE_LFS_OWNER, F5 each time)

| # | File | Takes | What it does |
|---|---|---|---|
| 1 | `sql/03_test_constraints.sql` | 1 s | Re-run only if you like: line 4 now tests a real foreign key (ORA-02291) |
| 2 | `sql/04_external_tables.sql` | 5 s | Creates `EXT_LFS_2017` … `EXT_LFS_2025` and `EXT_CODEBOOK` |
| 3 | `sql/05_staging_pkg.sql` | 3 s | Creates `SOURCE_COLUMN_MAP` (121 rows) and package `STAGE_PKG` |
| 4 | `sql/06_run_staging.sql` | 1–3 min | Loads 724,015 raw rows and 18 documents, then shows the checks |

Turn on **View → Dbms Output** (green +, XE_LFS_OWNER) before #4. The summaries print there.

## Expected results

**#2 (04):** 10 rows, `EXT_CODEBOOK` → `metadata_2024.csv`, `EXT_LFS_2017` → `labour_force_2017.csv` … `EXT_LFS_2025`.

**#3 (05):** `STAGE_PKG` PACKAGE and PACKAGE BODY both `VALID`, `SOURCE_COLUMN_MAP` TABLE. Mapped columns per year:
2017 14 · 2018 14 · 2019 11 · 2020 12 · 2021 14 · 2022 14 · 2023 14 · 2024 14 · 2025 14

**#4 (06), Dbms Output:**
```
Year      Rows staged
2017           77,761
2018           76,670
2019           81,778
2020           70,172
2021           71,947
2022           70,424
2023           71,849
2024          102,562
2025          100,852
TOTAL         724,015

Year     Documents   Variables    Labels
2017             2         231        60
2018             2         190        60
2019             2         239       120
2020             2          52        30
2021             2         247       120
2022             2         240       120
2023             2         240       120
2024             2         198       252
2025             2         208       120
```

**#4 (06), Script Output:**

Section 2: all 9 years `OK`.

Section 4 (problems in the raw data):

| Year | under_16 | no_labour_status | duplicate_copies | no_urban_rural | edu_to_derive | no_person_id |
|---|---|---|---|---|---|---|
| 2017 | 32,235 | 32,235 | 0 | 0 | 49,108 | 0 |
| 2018 | 31,373 | 31,373 | 0 | 0 | 48,931 | 0 |
| 2019 | 33,037 | 33,037 | 0 | **81,778** | 3,811 | 0 |
| 2020 | 28,066 | 25,133 | **3,068** | 0 | 0 | **32,853** |
| 2021 | 28,894 | 25,385 | 0 | 0 | 8 | 0 |
| 2022 | 28,122 | 24,644 | 0 | 0 | 0 | 0 |
| 2023 | 28,431 | 25,148 | 0 | 0 | 0 | 0 |
| 2024 | 40,738 | 36,259 | 0 | 0 | 0 | 0 |
| 2025 | 39,510 | 35,131 | **247** | 0 | 0 | 0 |

Section 4c (income above 3 million RWF/month): 2017 12 · 2018 11 · 2020 12 · 2022 9 · 2023 7 · 2024 7 · 2025 12 (max **41,751,668**).

Section 5d (reconciliation): `DISTRICTS 30, NAMES_MATCHING 30, MISSING_IN_CODEBOOK 0`. This proves the 30 district names typed in Step 1 are exactly the ones in the NISR codebook text.

Section 5e (rows containing free text): 2018 9,544 · 2019 39,519 · 2020 64 · 2021 32,301 · 2022 168 · 2023 122 · 2024 178 · 2025 381.

**Send back:** the Dbms Output and screenshots of sections 2, 4 and 5d. Paste any red error lines exactly.

## How to explain it in the demo

- **Why external tables?** Oracle reads the CSV in place with `SELECT`. Nothing is copied or changed, so `SELECT * FROM ext_lfs_2024` shows the file exactly as NISR published it.
- **Why is staging all text?** If staging had rules, bad rows would be refused there and lost. All text means every row arrives, and Step 3 decides row by row: load, or reject with a reason.
- **Why `SOURCE_COLUMN_MAP`?** The same value has different column names in different years (`DISTRICT` vs `CODE_DIS`, `WEIGHT` vs `WEIGHT2`). The mapping is data, so one PL/SQL procedure handles every year. A new year means new mapping rows, not new code.
- **What is `row_hash`?** A SHA-256 fingerprint of all columns except the row id. Two rows with the same fingerprint are exact duplicates. We don't use the person id, because NISR interviews each household up to 3 times a year.
- **Unstructured data:** README and codebook files are stored whole as CLOB. `parse_code_labels` turns sentences like "11 = Nyarugenge, 12 = Gasabo" into rows with `REGEXP_SUBSTR`. Check 5d then shows our reference table agrees with NISR's text.
