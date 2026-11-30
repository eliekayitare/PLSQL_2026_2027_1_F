# Step 6: Answers to all questions, charts and findings (run and validate)

## The 6 questions (proposal questions merged with the added ones)

| # | Question | Comes from | Views | Charts |
|---|---|---|---|---|
| Q1 | What is youth unemployment today, and how has it changed since 2017? | P2 + "latest year" | `v_q1_trend` | `q1_trend.png`, `q1_participation.png` |
| Q2 | How does unemployment differ by sex and location? | P1 + "by sex" + "geographical areas" | `v_q2_by_sex`, `v_q2_by_area`, `v_q2_by_province`, `v_q2_by_district` | `q2_sex.png`, `q2_area.png`, `q2_district_2025.png` |
| Q3 | How do employment outcomes differ by education level? | P3 + "education" | `v_q3_by_education` | `q3_education.png` |
| Q4 | Which groups of young people face the highest unemployment? | P4 | `v_q4_high_risk_groups` | `q4_groups_2025.png` |
| Q5 | Which sectors are creating jobs for young people, and what evidence supports investing in them? | "sectors" + "investor evidence" | `v_q5_jobs_by_sector`, `v_q5_sector_evidence` | `q5_sector_evidence.png` |
| Q6 | What future trend does the history suggest, and which forecasting method is more reliable? | P5 + "backtesting" | Step 7 | Step 7 |

The sector questions need the **economic sector** of each job (NISR variable `indd03` = ISIC Rev.4 section, present in all 9 years). That adds one table (`SECTOR`), one staging column, one `RESPONDENT` column and a 15th cleaning rule (`INVALID_SECTOR`).

## How to run

The sector needs a new table and columns, so the database is rebuilt from zero with
**`sql/install_all.sql`** (F5 as LFS_OWNER, about 12 minutes). It runs, in order:

`01_tables` → `02_reference_data` → `04_external_tables` → `05_staging_pkg` → `07_util_pkg` →
`08_clean_pkg` → `11_security_pkg` → `12_business_pkgs` → `14_triggers` → `06_run_staging` →
`09_run_cleaning` → `16_analysis_views` → `17_answers` → `18_check_step6`

The last file prints the **STEP 6 CHECK PANEL**, which must say `ALL CHECKS PASSED`.
Optional afterwards: `10_test_cleaning.sql` (17 test rows, including a bad sector code).
Then the charts: `notebook/analysis.ipynb` → **Run All**.

## Expected

**05_staging_pkg:** mapped columns per year now 15 / 15 / 12 / 13 / 15 / 15 / 15 / 15 / 15.

**06 + 09:** **exactly the same numbers as before**: 724,015 staged; loaded / rejected / excluded per year as in Step 3 (433,443 / 166 / 290,406); the 2021 official check `7718871 4166625 3287697 878929`; the same unemployment rates.

Extra check (Ctrl+Enter):
```sql
SELECT COUNT(*) AS employed, COUNT(sector_id) AS with_sector FROM respondent WHERE status_id = 1;
```
Expected: `214850  214850` (every employed person has a sector).

**10_test_cleaning:** the same 16 results as before, plus `900017 sector code 99 → INVALID / INVALID_SECTOR`. With test rows: `102579 = 61825 + 15 + 40739 → OK`. After clean-up: `102562 = 61824 + 0 + 40738 → OK`.

**16_analysis_views:** 10 views (`V_LF_BASE`, `V_Q1_TREND` … `V_Q5_SECTOR_EVIDENCE`) + `ANALYSIS_PKG`, all `VALID`.

**17_answers, main answers (2025):**

| Question | Answer |
|---|---|
| Q1 latest | youth **14.70%**, all ages 12.41% |
| Q2 sex | women 14.15% vs men 10.84% (all ages); young women 17.44% vs young men 12.26% |
| Q2 provinces | Southern 13.59, Northern 13.21, Western 12.95, Kigali 12.05, Eastern 10.87 (all ages) |
| Q2 districts (youth) | Gicumbi 23.82, Nyaruguru 22.87, Nyamasheke 21.68, Kamonyi 19.38, Rutsiro 18.47 |
| Q3 education (youth) | none 12.82 · primary 12.74 · lower sec 15.67 · **upper sec 22.55** · university 17.13 |
| Q1 trend | youth rate 21.31 (2017) → **26.50 (2021)** → 14.70 (2025); participation 50.30 → 61.10; employment ratio 36.97 → 52.12 (2021 → 2025) |
| Q5 biggest sectors | Agriculture 1,864,630 jobs; Trade 714,312; Construction 422,536; Transport 332,013; Manufacturing 266,954 |
| Q5 benchmarks | 2021 → 2025, national job growth **45.2%**, youth share **40.2%**, median income **39,000 RWF** |
| Q5 score 3/3 | Transport (+111.7%, 54.0% youth, 52,000), Manufacturing (+69.0%, 45.7%, 52,000), Other services (+78.5%, 51.9%, 52,000), Mining (+185.7%, 52.8%, 52,000) |
| Q5 score 2/3 | Accommodation & food (+242.2%), Trade (+103.5%), Admin & support, Education, Finance, Construction |
| Q5 score 0/3 | Agriculture (+19.0%, 32.8% youth, 26,000) |
| Q5 not scored | sectors with fewer than 300 people (ICT, Real estate, Professional, Arts, Water, Electricity, Extraterritorial) |

**Notebook findings:**
```
1. Young women are more unemployed than young men in 9 of 9 years (average gap 6.6 points; 2025: 17.4% vs 12.3%).
2. Upper-secondary graduates have the highest youth unemployment in 8 of 9 years (2025: 22.6% vs 12.8% for no schooling).
3. Youth unemployment peaked at 26.5% in 2021 and fell to 14.7% in 2025, the lowest of the 9 years; youth are still 1.4x more unemployed than adults. The fall is real job growth: youth participation rose from 50.3% to 61.1% and the share of youth with a job from 37.0% to 52.1%.
4. Strongest evidence for job-creating investment: Transportation and storage, Manufacturing, Other service activities, Mining and quarrying - each grew faster than all jobs (45%), employs more youth than average (40%) and pays at least the national median (39,000 RWF/month).
```

## How to explain it in the demo

- **One formula:** `V_LF_BASE` puts each person's weight into "population", "labour force", "employed" and "unemployed" columns, and every rate is a ratio of those sums. Business rule 7 is applied the same way everywhere.
- **Sample size:** rates from small groups are shown with their sample size; group rankings use only groups of 100+ people, and sector evidence only sectors with 300+ people.
- **Investment evidence (Q5):** three transparent criteria, each compared with the national figure. Growth shows where jobs are being created, youth share shows who gets them, and median income shows whether the jobs pay. The score is evidence for decision makers, **not financial advice**: it doesn't include costs, profits or risks.
- **Income caveat:** the median uses employees who reported cash income, outliers (>3M RWF) excluded, unweighted.
