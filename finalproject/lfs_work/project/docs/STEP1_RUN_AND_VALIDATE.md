# Step 0 + 1: Setup and database design (run and validate)

## What this step delivers

| Requirement in the project guide | Where |
|---|---|
| At least 10 related tables with PK, FK and constraints | `sql/01_tables.sql`: **21 tables, 21 PKs, 20 FKs, 11 unique keys, 38 check constraints, 10 indexes** |
| Designed for the problem | ERD in `docs/ERD.png` and the design notes below |
| Roles (proposal: Analyst, Officer, Admin) | `APP_ROLE`, `APP_ACTION`, `ROLE_PERMISSION`, `APP_USER` (seeded in `02_reference_data.sql`) |
| Business rules can be changed live | `SYSTEM_PARAMETER` (youth ages, alert limits, outlier limit); Admin changes a value and no code changes |

## 1. Put the data where Oracle can read it

Oracle reads the CSV files from a folder **on the database server** (for Oracle 21c XE on Windows, that is the same PC).

```
python tools/prepare_data.py  "<folder with the unzipped 2017-2021 and 2022-2025 folders>"  C:\lfs_data
```

Expected last line: `27 files copied to C:\lfs_data (expected 27 = 9 years x 3 files)`

If your XE runs somewhere else (a VM or another PC), copy the folder there and set `data_dir` at the top of `00_setup_users.sql` to that path.

## 2. Run the scripts (in this order)

```
-- as SYSTEM
sqlplus system/<your_system_password>@localhost:1521/XEPDB1
@sql/00_setup_users.sql

-- as the schema owner
sqlplus lfs_owner/Owner#2026@localhost:1521/XEPDB1
@sql/01_tables.sql
@sql/02_reference_data.sql
@sql/03_test_constraints.sql
```

(In SQL Developer: open each file and press **F5 / Run Script**, not Ctrl+Enter.)

## 3. Expected output (compare yours with this)

**00_setup_users.sql**

```
USERNAME   ACCOUNT_STATUS
---------- --------------
LFS_AI     OPEN
LFS_APP    OPEN
LFS_OWNER  OPEN

DIRECTORY_NAME  DIRECTORY_PATH
--------------  --------------
LFS_DATA_DIR    C:\lfs_data
```

**01_tables.sql**

```
TABLES_CREATED
--------------
            21

C   HOW_MANY        (C = check, P = primary key, R = foreign key, U = unique)
-  --------
C        38
P        21
R        20
U        11
```

**02_reference_data.sql**

```
TABLE_NAME        ROW_COUNT
----------------  ---------
PROVINCE                  5
DISTRICT                 30
EDUCATION_LEVEL           5
LABOUR_STATUS             3
SURVEY                    9
SYSTEM_PARAMETER          7
APP_ROLE                  3
APP_ACTION               16
ROLE_PERMISSION          28
APP_USER                  4

USERNAME  ROLE_NAME              IS_ACTIVE
--------  ---------------------  ---------
admin     System Administrator   Y
analyst1  Labour-Market Analyst  Y
officer1  Employment Officer     Y
analyst2  Labour-Market Analyst  N
```

**03_test_constraints.sql**: all 14 lines must start with `PASS`, for example:

```
PASS  District in wrong province (29 in province 1)     -> ORA-02290: check constraint (LFS_OWNER.CK_DISTRICT_PROV) violated
PASS  District with unknown province (FK)               -> ORA-02291: integrity constraint (LFS_OWNER.FK_DISTRICT_PROVINCE) violated - parent key not found
PASS  Duplicate username                                -> ORA-00001: unique constraint (LFS_OWNER.UQ_USER_USERNAME) violated
...
```

**Send back:** the output of the four scripts (copy and paste, or screenshots). If any line differs or shows an error, paste it and I'll fix it before Step 2.

## 4. Design notes (for the report and the demo questions)

**Why 21 tables and not one big table?** The CSV files are flat (one row per person with ~200 coded columns). The design is normalised to **3NF**:

- Names and descriptions live once in reference tables (`DISTRICT`, `EDUCATION_LEVEL`, `LABOUR_STATUS`), and `RESPONDENT` stores only codes with foreign keys. A district can't be misspelled and can't sit in the wrong province (`ck_district_prov`: first digit of the code = province).
- Only the ~15 columns needed for the 5 questions are kept in `RESPONDENT`. The full original line stays in staging and the reject table, so nothing is lost.

**The six groups of tables**

1. **Reference data:** codes from the NISR codebooks. `SURVEY` records which column is the *annual weight* in each year, because it differs by year (business rule 7).
2. **Users and access:** a role-to-action permission matrix. PL/SQL checks `ROLE_PERMISSION` before every action, so the rule works the same from the website or from SQL Developer.
3. **Loading and cleaning:** `STG_LFS_RAW` keeps raw text (no rules), and `REJECTED_RECORD` keeps every refused row with its reason. `LOAD_BATCH` holds the totals for the load report.
4. **Unstructured data:** README text and codebooks as CLOB. PL/SQL later extracts code labels with regular expressions into `CODE_LABEL` (for example `"11 = Nyarugenge, 12 = Gasabo"`).
5. **Clean data:** `RESPONDENT`, one row per working-age person per survey year.
6. **Outputs and history:** reports (approval workflow), forecasts (two methods side by side), alerts (created by triggers) and `AUDIT_LOG` (who, what, when).

**Tables with no foreign key on purpose:** `STG_LFS_RAW` (staging must accept anything, including bad codes), `AUDIT_LOG` (history must survive even if a user is removed), and `SYSTEM_PARAMETER` (read by PL/SQL, not referenced).

**Proposal business rules → where they are enforced**

| # | Rule (from the approved proposal) | Enforced by |
|---|---|---|
| 1 | Only active, authorised users may act | `APP_USER.is_active` + `ROLE_PERMISSION`, checked in PL/SQL (Step 4) |
| 2 | Required-field and format validation | cleaning package (Step 3) + NOT NULL / CHECK on `RESPONDENT` |
| 3 | Duplicates identified and handled consistently | `row_hash` in staging (Step 3) + `uq_resp_source` |
| 4 | Youth age definition documented | `SYSTEM_PARAMETER` YOUTH_MIN_AGE = 16, YOUTH_MAX_AGE = 30, applied by trigger (Step 5) |
| 5 | Employment status uses valid source categories | `LABOUR_STATUS` FK + `ck_status_id` |
| 6 | Rejected records retained with reasons | `REJECTED_RECORD` (a trigger blocks deleting it, Step 5) |
| 7 | Indicators use survey weights | `SURVEY.weight_column`, `RESPONDENT.survey_weight > 0`, weighted functions (Step 6) |
