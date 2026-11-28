# Rwanda Youth Employment and Labour Market Insights System

**INSY 8311 Database Development with PL/SQL, final project**
Student: Rwigamba Irakoze Corban (20251SEN254). Instructor: Elie Kayitare.

An Oracle 21c / PL/SQL system that loads 9 years of official NISR Labour Force Survey microdata (2017–2025, ~730,000 person records), cleans it in PL/SQL, enforces the business rules of the approved proposal, and helps analysts, employment officers and administrators understand youth unemployment by sex, location and education, follow it over time and predict where it is heading.

> This README is completed step by step. Screenshots are added in the final step.

## Project structure

```
sql/      Oracle scripts, run in number order
tools/    helper scripts (data copy, ERD generator)
docs/     ERD, step guides, report
app/      Streamlit website              (Step 9)
notebook/ charts, prediction, AI          (Steps 6-8)
```

## Progress

| Step | Content | Status |
|---|---|---|
| 0–1 | Users, directory, 21-table design, reference data | ready for validation |
| 2 | External tables, staging, unstructured documents | |
| 3 | PL/SQL cleaning, rejects, load report | |
| 4 | Security and business-rule packages | |
| 5 | Triggers and history | |
| 6 | Answers, charts, findings | |
| 7 | Prediction | |
| 8 | Ask your system (AI) | |
| 9 | Website | |
| 10 | Report and demo | |

## Data source

National Institute of Statistics of Rwanda (NISR), Rwanda Labour Force Survey microdata 2017–2025, https://microdata.statistics.gov.rw (2024 file: https://microdata.statistics.gov.rw/index.php/catalog/114/datafile/F8).

![ERD](docs/ERD.png)
