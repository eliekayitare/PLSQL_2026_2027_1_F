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

## Structured and unstructured parts of the data

The file is **structured** (26 fixed columns), but several columns hold **free text written by people**
(unstructured). These needed their own cleaning:

| Free-text column | Problem found (Bronx + Staten Island) | Cleaning in PL/SQL (`fn_clean_text`, `pkg_load`) |
|---|---|---|
| VIOLATION DESCRIPTION | Curly quotes and apostrophes, the ordinal sign used for degrees ("41oF"), double spaces - 8,173 rows with special characters, 3,105 with double spaces | Replace with straight quotes, the word "degrees", single spaces |
| DBA (restaurant name) | 591 rows in mixed/lower case, 45 with double spaces | Upper case, single spaces |
| STREET | 6,391 rows with double spaces; street types written two ways (AVE / AVENUE, ST / STREET, BLVD / BOULEVARD, RD / ROAD) | Single spaces, upper case, street type written in full (only at the end of the name, so "ST NICHOLAS" = Saint is kept) |
| CUISINE DESCRIPTION | "Not Listed/Not Applicable" used as if it were a cuisine (6 rows) | Stored as unknown (NULL) |

**From unstructured to structured:** the violation description is free text, so it cannot be grouped
or counted directly. `fn_violation_category` reads each description and looks for key words
(mice, roaches, temperature, hand wash, permit, ...) to give it one of 6 categories. The category is a new
structured column (`VIOLATION_CODES.CATEGORY`) that the questions and charts can use.

| Category | Codes | Times cited (expected) |
|---|---|---|
| Pests and animals | 7 | 12,271 |
| Facility and equipment | 15 | 10,597 |
| Food temperature | 13 | 6,417 |
| Food handling and source | 12 | 5,927 |
| Permits, signs and paperwork | 7 | 1,532 |
| Worker hygiene | 5 | 1,383 |
