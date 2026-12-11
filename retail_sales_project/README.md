# Retail Sales Analysis System

INSY 8311 - Database Development with PL/SQL - Final Project

- Student: Inema Sentama Laure (ID 28954), Group F
- Instructor: Elie Kayitare
- Dataset: Online Retail, UCI Machine Learning Repository
  https://archive.ics.uci.edu/dataset/352/online-retail (CC BY 4.0)
- Database: Oracle 21c Express Edition (schema `retail_proj`)
- Interface: Option B (PL/SQL packages, SQL Developer, DBMS_OUTPUT)

## 1. Problem

A retail business needs to know which products sell the most, how sales change
each month, which countries bring in the most sales, and which products may be
in demand next month. This system loads the sales records, cleans them, applies
business rules, and answers these questions for three kinds of users.

## 2. Roles

| Role | What it can do |
|---|---|
| ADMINISTRATOR | add and deactivate users, run the data load |
| SALES_MANAGER | view sales reports and forecasts, close alerts |
| SALES_ANALYST | view reports, record sales, run the forecast, close alerts |

Test users: `admin_laure`, `manager_david`, `analyst_grace`, and `old_analyst`
(inactive, used to prove that inactive users are blocked).

## 3. The data

- 541,909 raw rows (1 Dec 2010 to 9 Dec 2011) loaded into `staging_retail` as text.
- Cleaning is done by the view `v_staging_checked` (marks each raw row as good or rejected, with the reason),
  the view `v_good_rows` (the cleaned good rows) and the package `pkg_data_load`.

| Result of the load | Rows |
|---|---|
| Rows read | 541,909 |
| Rows loaded | 535,301 |
| Rows rejected (kept with the reason in `rejected_rows`) | 6,608 |

Rejected rows: 5,270 duplicates, 1,336 negative quantities on normal invoices,
2 negative prices.

Loaded data: 24,562 invoices (20,726 normal, 3,836 cancelled), 38 countries,
3,845 products, 1,174 free lines (price 0, flagged).

How each data problem was handled:

| Problem | Decision |
|---|---|
| Duplicate rows | rejected, first copy kept |
| Negative quantity on a normal invoice | rejected (rule 2) |
| Negative price | rejected (rule 3) |
| Cancelled invoices (start with C) | loaded and marked cancelled, never counted as sales (rule 5) |
| Missing customer id (about 135,000 rows) | kept, the invoice and country are still valid |
| Fee codes such as POST and BANK CHARGES | loaded as non-products, kept out of product answers |
| Price 0 | kept and flagged as free |
| Junk descriptions | each product keeps its most common description |

Screenshots: `03_data_problems.png`, `04_duplicates.png`, `05_checked_view.png`,
`06_load_report.png`, `15_fix_descriptions.png`.

## 4. Database design

16 tables: `staging_retail`, `load_runs`, `rejected_rows`, `countries`,
`customers`, `products`, `invoices`, `sales_lines`, `app_roles`, `app_users`,
`user_roles`, `permissions`, `role_permissions`, `forecast_results`, `alerts`,
`audit_log`. All have primary keys, and foreign keys and checks where needed.

Screenshot: `01_tables_and_constraints.png`. Full design: `sql/00_tables_ddl.sql`.

## 5. Business rules

| # | Rule | Where it is enforced |
|---|---|---|
| 1 | Every transaction has an invoice number and product code | NOT NULL columns, `pkg_sales_actions` |
| 2 | Quantity must not be zero | check constraint, `pkg_sales_actions` (ORA-20021) |
| 3 | Unit price cannot be negative | check constraint, `pkg_sales_actions` (ORA-20023) |
| 4 | Every invoice needs a valid date | `pkg_invoice_actions` (ORA-20051, ORA-20052) |
| 5 | Cancelled invoices are not normal sales | trigger, view `v_normal_sales`, blocked edits (ORA-20010, ORA-20025) |
| 6 | Only active users with the right permission can act | `pkg_security.check_access` (ORA-20001, 20002, 20003) |
| 7 | Line total = quantity x unit price | trigger `trg_sales_lines_total` |

Screenshots: `07_security_tests.png`, `12_sales_actions.png`,
`13_actions_1.png`, `13_actions_2.png`, `19_load_access.png`,
`20_invoice_alert_actions_1.png`, `20_invoice_alert_actions_2.png`.

## 6. Triggers and history

Four triggers: line total, cancelled flag, blocked edit on cancelled invoices,
alert for a quantity above 5,000. Three history triggers write to `audit_log`
(who, what, old value, new value, when) for users, roles and alert decisions.
The user recorded is the application user, for example `admin_laure`.

Screenshots: `08_triggers_part1.png`, `09_triggers_part2.png`, `10_audit_history.png`.

## 7. Packages (the interface)

| Package | Used by |
|---|---|
| `pkg_data_load` | administrator: load, clear, report |
| `pkg_security` | checks every action |
| `pkg_sales_actions` | analyst: record a sale line |
| `pkg_user_actions` | administrator: add and deactivate users |
| `pkg_report_actions` | manager, analyst: top products, monthly sales, sales by country |
| `pkg_invoice_actions` | add an invoice (rule 4) |
| `pkg_alert_actions` | show and close alerts |
| `pkg_forecast` | analyst: run and compare the forecast |
| `pkg_rules` | the limits of the rules, in one place |

## 7b. Changing a rule

The limits that can change are in one package, `pkg_rules` (`sql/18_rules_package.sql`):
`c_large_quantity` (5,000 units) for the large-quantity alert, and
`c_forecast_change_pct` (50) for the forecast alerts. The trigger and the forecast
read these numbers, so to change a limit you change one number and recompile.

Live test (`sql/19_live_change_demo.sql`): with the forecast limit at 30 instead of 50,
the same data gives 10 alerts instead of 2. The script then puts the limit back to 50.

Screenshots: `21_rule_change_30.png`, `21_rule_change_back_50.png`.

## 8. Questions and answers

| Question | View |
|---|---|
| Products with the highest quantities | `v_top_products_qty` |
| Total sales value for each month | `v_monthly_sales` |
| Countries with the highest sales | `v_sales_by_country` |
| Products with the highest sales value | `v_top_products_value` |
| Demand over time and next period | `v_monthly_product_demand`, `v_demand_series`, `pkg_forecast` |

All of them read from `v_normal_sales`, which leaves out cancelled invoices (rule 5)
and fee codes, so rule 5 is applied in one place.

Screenshots: `11_question_answers_1.png`, `11_question_answers_2.png`.

## 9. Charts and three findings

Notebook: `notebook/analysis.ipynb` (charts read from the views).

- Finding 1: United Kingdom brings in 85.1% of all sales (8,723,892 GBP out of 10,246,667 GBP).
- Finding 2: November 2011 was the best complete month with 1,451,579 GBP, 118% above the average of the first 8 months (665,593 GBP). Sales grow towards the end of the year.
- Finding 3: 3,836 of 24,562 invoices (15.6%) are cancelled, worth 893,980 GBP, which is 8.7% of the normal sales value (10,246,667 GBP). Rule 5 keeps them out of the sales totals.

Charts: `chart_q1_top_products_quantity.png`, `chart_q2_monthly_sales.png`,
`chart_q3_countries.png`, `chart_q4_top_products_value.png`,
`chart_q5_demand_and_forecast.png`. Findings: `16_findings.png`.

Data note: the two largest orders (74,215 and 80,995 units of two products)
were cancelled the same day, so they inflate the top of the quantity ranking.

## 10. Prediction

Two simple methods predict each of the 20 best-selling products, using the
12 complete months (December 2010 to November 2011):

- `moving_avg`: average of the 3 months before
- `trend`: straight line through the 6 months before

Both were tested on four months already known (Aug to Nov 2011), 80 forecasts each:

| Method | Average real quantity | Average error |
|---|---|---|
| moving_avg | 2,138 | 1,028 |
| trend | 2,138 | 1,080 |

`moving_avg` is slightly better. The error is large (about 48%) because
neither method can predict the November 2011 rush with only 12 months of data.
When the better method expects demand to rise or fall by more than 50%
compared with last month, an alert is created automatically.

Screenshots: `14_forecast_1.png`, `14_forecast_2.png`.

## 11. Ask your system (AI)

Notebook: `notebook/ask_your_system.ipynb`, using a local model (Ollama, llama3.2).

- The database user `ai_reader` can only read 5 views (`v_ai_...`). It cannot
  read any table or change data. The database enforces this.
- The AI never writes SQL. Python reads the views and gives the AI the data.
- The AI must answer only from that data, or say it does not have the information.
- Limit found while testing: the model counted 24 countries instead of 38.
  Fix: Python now counts the rows and the AI copies the number.

Screenshots: `16_ai_views.png`, `18_ask_your_system.png`.

## 12. How to run

Run each file in SQL Developer as the `retail_proj` user (F5, Run Script), in this order:

1. The original tables, then `01b_schema_changes.sql`, then `01c_role_permissions.sql`
   (`00_tables_ddl.sql` is an export of the final design, for reference)
2. Import `Online Retail.csv` into `staging_retail` (SQL Developer import wizard)
3. `03_checked_view.sql`, `04_good_views.sql`
4. `05_load_package.sql`, then `exec pkg_data_load.run_load('admin_laure');`
5. `06_test_users.sql`, `07_security_package.sql`
6. `08_triggers_part1.sql`, `09_triggers_part2.sql`, `10_audit_triggers.sql`
7. `11_question_views.sql`, `12_sales_actions.sql`, `13_user_and_report_actions.sql`
8. `14_forecast.sql`, `15_fix_descriptions.sql`
9. `16_ai_views.sql`, `17_invoice_and_alert_actions.sql`
10. `18_rules_package.sql` (run it before `09_triggers_part2.sql` and `14_forecast.sql` if you rebuild from scratch,
    because the trigger and the forecast read it)
11. `19_live_change_demo.sql` (demo of changing a rule, run in parts)

The data file is not in this repository. Download it from the UCI link above.
Passwords are never stored in the repository; the notebooks ask for them.