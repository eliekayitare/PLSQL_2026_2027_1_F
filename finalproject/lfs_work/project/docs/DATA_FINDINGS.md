# What the data and its documentation tell us (used for cleaning decisions)

Sources read: 9 survey CSV files (2017–2025), 9 codebooks (`metadata.csv`), 9 READMEs, 9 survey documentation PDFs, 9 questionnaires (PDF/XLS) and the 2021 *Methodology and data quality* annex.

## Survey design facts that affect the database

| Fact (from the documentation) | Consequence in our system |
|---|---|
| Two-stage stratified sample; all household members interviewed | Every person row carries a **weight**; indicators must be weighted (business rule 7) |
| Bi-annual 2016–2018, quarterly from 2019 | `SURVEY.frequency`, `rounds_per_year` |
| Rotation 1-1-1: a household is interviewed **3 times** in the year | The same `pid` can appear several times in one year **legitimately**. Duplicates are therefore detected on the **whole row** (all columns except the row id), never on `pid` alone |
| Annual weight = weight calibrated to population projections and divided across rounds | Use `weight2` (annual) for 2017, 2018 and 2020–2025, and `weight` for 2019 (its only weight, already annual) |
| Questions on work are asked from age 14 (2020 onward); earlier files use 16+ | Working age fixed at **16+** for all years (parameter `WORKING_AGE_MIN`) so years are comparable |
| `status1`: 1 Employed, 2 Unemployed, 3 Outside labour force | `LABOUR_STATUS` table |
| `attained`: 1 None/incomplete primary … 5 University (confirmed against B02A/B02B) | `EDUCATION_LEVEL` table; for 2017–2018 it is derived from B02A/B02B |
| Cash income derived from amount × payment-period factor | Extreme values exist (up to 41.7 M RWF/month), so they are flagged as outliers and kept |
| Youth: NISR "young" = 16–30, "youth" = 16–24 | Youth = 16–30 (parameters `YOUTH_MIN_AGE`/`YOUTH_MAX_AGE`) |

## Proof that our weights and codes are right

Weighted totals computed from the raw 2021 file with our rules match the **official NISR table B.6** (LFS 2021 Methodology annex) exactly:

| Indicator | NISR official | Our calculation |
|---|---|---|
| Population 16+ | 7,718,871 | 7,718,871 |
| Labour force | 4,166,625 | 4,166,625 |
| Employed | 3,287,697 | 3,287,697 |
| Unemployed | 878,929 | 878,929 |

The weighted youth unemployment rate for 2024 (18.5 %) also equals the mean of NISR's own `yur1` variable.

## Data problems found (and the decision for each)

| Problem | Where | Decision |
|---|---|---|
| Different column names for the same thing (`district`/`code_dis`, `ur`/`code_ur`, upper-case names in 2024) | all years | External table per year maps each file to the same staging columns |
| Numbers stored as text with "." decimals (weights like `58.8530502319336`, income like `43333.33203125`) | all years | `TO_NUMBER` with the session decimal point forced to "." (a PC set to French uses ","); non-numeric values are rejected (FORMAT) |
| Garbled characters from double encoding (`Ã¢Â€Â“` instead of a dash) in free-text answers | 2019, 2021 | Kept as found in `raw_record` (free text is not used in calculations) |
| Children under 16 (no labour questions) | all years | Kept in reject table as `OUT_OF_SCOPE` (not errors) |
| 14–15 year-olds have a labour status (2020+) | 2020–2025 | `OUT_OF_SCOPE`, for comparability with 2017–2019 |
| Exact duplicate rows (all columns except id identical) | 2020: 3,068 rows (164 aged 16+); 2025: 247 rows (2 aged 16+) | Keep the first copy and reject the others as `DUPLICATE`. Effect on the unemployment rate is at most 0.03 points (2020: 17.85 % → 17.82 %) |
| Missing person id (`pid`) | 2020: 32,853 rows; 2025: no `pid` column | `person_ref` falls back to household id; not a reason to reject |
| No urban/rural column | 2019 | `area_type` left NULL ("not recorded"); 2019 is excluded only from urban/rural comparisons |
| No education-completed column | 2017, 2018 | Derived from B02A (level) and B02B (years). Rule checked against NISR's own `attained`: 100 % agreement in 2024–2025, 99.1 % in 2019–2023 |
| Income outliers | e.g. 2025 max 41,751,668 RWF/month | Flag `cash_outlier = 'Y'` above `CASH_OUTLIER_RWF` (3,000,000); kept, but excluded from income averages |
| Free text in Kinyarwanda with commas inside quotes (e.g. "UBUHINZI BW,ICYAYI") | 2018, 2019, 2021, 2024, 2025 | External table uses `OPTIONALLY ENCLOSED BY '"'`; this is unstructured text kept in `raw_record` |

## Headline series (weighted, our rules): input for trends and prediction

| Year | Unemployment rate 16+ | Youth (16–30) unemployment rate |
|---|---|---|
| 2017 | 17.3 % | 21.3 % |
| 2018 | 15.1 % | 18.7 % |
| 2019 | 15.2 % | 19.4 % |
| 2020 | 17.9 % | 22.4 % |
| 2021 | 21.1 % | 26.5 % |
| 2022 | 20.5 % | 25.6 % |
| 2023 | 17.2 % | 20.8 % |
| 2024 | 14.9 % | 18.5 % |
| 2025 | 12.4 % | 14.7 % |
