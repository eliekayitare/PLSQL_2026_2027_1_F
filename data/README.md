# Data

**Source:** NYC Department of Health (DOHMH) - New York City Restaurant Inspection Results, 2017-2021  
**Link:** https://www.kaggle.com/datasets/minisam/new-york-city-restaurant-inspection20172021

The CSV file (`DOHMH_New_York_City_Restaurant_Inspection_Results.csv`, 144 MB) is **not** stored in Git
because GitHub does not accept files larger than 100 MB. Download it from the link above and place it in the
Oracle directory folder (see `sql/00_setup_as_system.sql`).

## What the full file contains

| Item | Value |
|---|---|
| Rows | 329,120 (one row = one violation cited during one inspection) |
| Columns | 26 (CAMIS, DBA, BORO, BUILDING, STREET, ZIPCODE, PHONE, CUISINE DESCRIPTION, INSPECTION DATE, ACTION, VIOLATION CODE, VIOLATION DESCRIPTION, CRITICAL FLAG, SCORE, GRADE, GRADE DATE, RECORD DATE, INSPECTION TYPE, Latitude, Longitude, ...) |
| Boroughs | Manhattan 129,103 - Brooklyn 81,198 - Queens 76,252 - Bronx 32,135 - Staten Island 10,339 - "0" 93 |

## Scope loaded into the system

**Bronx + Staten Island = 42,474 raw rows** -> 3,676 restaurants, 14,218 inspections.
The borough list is a parameter of the load procedure, so other boroughs can be added later.

## Data problems found (profiled before designing the load)

| Problem | Count (Bronx + SI) | Decision |
|---|---|---|
| Inspection date `01/01/1900` (placeholder: restaurant not yet inspected) | 471 | Reject - reason "placeholder date" |
| Missing score | 1,737 | Keep the restaurant; reject the inspection row - reason "missing score" |
| Exact duplicate rows | 2,416 | Load once; count duplicates in the load report |
| Missing violation code ("No violations recorded") | 432 | Load the inspection with zero violations |
| Latitude/longitude = 0 | 723 | Store as NULL (unknown location), not rejected |
| Score above 100 (outlier) | 42 | Kept but flagged in the load report (real severe inspections exist) |
| Source grade N / Z / P (pending, not A/B/C) | 1,287 | Ignored - our system computes the grade from the score (rule 4) |
| Borough "0" | 93 (full file) | Outside scope; would be rejected - reason "unknown borough" |

Checks done: score and grade never differ inside one inspection, a restaurant ID always has the same name
and cuisine, and a violation code always has the same description and critical flag. This means the
raw file can safely be split into restaurants, inspections, and violations.
