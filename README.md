# AgriScope Rwanda

## Agricultural Production, Productivity and Post-Harvest Loss Management System

### Student Information

| Information | Details |
|---|---|
| University | Adventist University of Central Africa (AUCA) |
| Faculty | Information Technology |
| Student Name | Umuhire Sangwa Thania |
| Student ID | 29314 |
| Course | INSY 8311 - Database Development with PL/SQL |
| Group | F |
| Lecturer | Elie Kayitare |
| Academic Year | 2026-2027 |
| Project Type | Individual Final Project |

---

## 1. Project Background

Agriculture plays an important role in Rwanda's economy, food security and employment. Agricultural stakeholders need reliable information about crop production, productivity, post-harvest losses and the utilization of harvested crops.

However, agricultural survey datasets contain thousands of records that are difficult to analyze manually. Missing values, inconsistent information and invalid quantities also affect the quality of agricultural analysis.

AgriScope Rwanda is an Oracle database management system developed to organize, clean, manage and analyze agricultural survey data using SQL and PL/SQL.

The system also provides agricultural predictions, a role-based application interface and an AI assistant that answers natural-language questions using approved database views.

## 2. Problem Statement

Agricultural stakeholders face challenges in identifying productive crops, comparing district production, understanding post-harvest losses and accessing useful agricultural information from large survey datasets.

Without a centralized database and automated validation mechanisms, agricultural records may contain errors, and obtaining meaningful information can require considerable manual work.

AgriScope Rwanda addresses these challenges by combining database management, automated business rules, data analysis, predictive models and read-only artificial intelligence.

## 3. Project Objectives

### General Objective

To develop an Oracle and PL/SQL-based agricultural information management system that supports agricultural production analysis, productivity assessment and post-harvest loss monitoring in Rwanda.

### Specific Objectives

- Import and manage real agricultural survey datasets.

- Clean and standardize agricultural records using PL/SQL.

- Maintain a normalized relational database.

- Enforce agricultural business rules automatically.

- Implement secure role-based access control.

- Monitor post-harvest losses and generate alerts.

- Analyze agricultural production across districts and survey years.

- Compare agricultural prediction methods.

- Provide natural-language access to verified agricultural information.

- Maintain an audit history of important database changes.

## 4. Questions Answered by the System

The system supports questions such as:

1. Which district recorded the highest agricultural sample harvest?

2. Which crops recorded the highest production?

3. Which crops had the highest average productivity?

4. How many high post-harvest loss records were identified?

5. What percentage of recorded agricultural production was sold or consumed?

6. How many agricultural survey records were rejected during cleaning?

7. Which agricultural prediction model performed better?

8. What agricultural production quantities were estimated for 2026?

## 5. Real Agricultural Datasets

The project uses real agricultural survey data obtained from the National Institute of Statistics of Rwanda (NISR).

**Official data catalogue:** https://microdata.statistics.gov.rw/

### Dataset Description

| Dataset | Records | Columns | Approximate File Size |
|---|---:|---:|---:|
| Seasonal Agricultural Survey 2022 - Season B Crop Production | 36,005 | 102 | 14.35 MB |
| Seasonal Agricultural Survey 2024 - Season B Crop Production | 35,584 | 98 | 15.64 MB |
| Total | 71,589 | | 29.99 MB |

### Dataset Contents

The datasets contain information relating to:

- Agricultural survey years and seasons.

- Provinces and districts.

- Farmers and agricultural plots.

- Crop types and categories.

- Harvested quantities.

- Remaining agricultural production.

- Crop productivity.

- Agricultural production usage.

- Post-harvest losses.

- Agricultural selling prices.

The original datasets are preserved separately from the cleaned database records.

Survey questionnaires, metadata and documentation are used to understand the meaning of the original variables.

Users should obtain the datasets from NISR under the applicable data-access and redistribution conditions.

## 6. Technologies Used

| Technology | Purpose |
|---|---|
| Oracle Database 21c XE | Relational database management |
| Oracle SQL Developer | SQL and PL/SQL development |
| SQL*Plus | Database access and AI connectivity |
| SQL | Database definition and queries |
| PL/SQL | Business logic and automation |
| Python 3.13 | Data analytics and AI integration |
| Jupyter Notebook | Agricultural data analysis |
| Matplotlib | Data visualization |
| Ollama | Local AI execution |
| Qwen2.5 1.5B | Natural-language question classification |
| PowerShell | Project file management |
| Git and GitHub | Version control and project submission |

## 7. System Architecture

The system is organized into the following layers:

```text

Original NISR Agricultural Datasets

                 |

                 v

         Oracle Staging Tables

                 |

                 v

      PL/SQL Cleaning and Validation

          |                  |

          v                  v

   Accepted Records    Rejected Records

          |

          v

    Relational Database

          |

          v

 Business Rules, Triggers and Security

          |

          v

    Analytical Database Views

          |

    +-----+----------+-----------+

    |                |           |

    v                v           v

PL/SQL          Analytics     AgriScope

Application     Notebook      AI Assistant

Interface

```

Oracle Database is the central component of the system. Python is used for visualization and AI integration, while the main business logic is implemented using PL/SQL.

## 8. Database Design

The database contains 21 physical tables organized into five functional groups.

### Agricultural Reference Tables

| Table | Purpose |
|---|---|
| PROVINCES | Stores Rwanda's provinces |
| DISTRICTS | Stores districts and their provinces |
| AGRICULTURAL_SEASONS | Stores agricultural survey periods |
| CROP_CATEGORIES | Stores agricultural crop categories |
| CROPS | Stores standardized crop information |
| CROP_CODE_MAP | Maps original agricultural crop codes |
| MEASUREMENT_UNITS | Stores agricultural measurement units |

### Agricultural Operation Tables

| Table | Purpose |
|---|---|
| FARMERS | Stores agricultural survey farmer information |
| PLOTS | Stores agricultural plot information |
| PRODUCTION_RECORDS | Stores agricultural production records |
| PRODUCTION_USAGE | Stores agricultural production utilization |
| POST_HARVEST_LOSSES | Stores post-harvest loss information |
| LOSS_ALERTS | Stores automatically generated agricultural loss alerts |

### Security and Audit Tables

| Table | Purpose |
|---|---|
| ROLES | Defines application user roles |
| USERS | Stores application user accounts |
| AUDIT_LOG | Records important database changes |

### Data Loading Tables

| Table | Purpose |
|---|---|
| STG_PRODUCTION_2022 | Stores original 2022 survey records |
| STG_PRODUCTION_2024 | Stores original 2024 survey records |
| DATA_LOAD_LOG | Records data loading results |
| REJECTED_RECORDS | Stores rejected records and rejection reasons |

### Prediction Table

| Table | Purpose |
|---|---|
| PREDICTIONS | Stores agricultural prediction results and evaluation metrics |

### Entity Relationship Diagram

The database contains 19 enabled foreign key relationships connecting its relational entities. The staging tables are maintained separately for data preparation.

![AgriScope Rwanda Entity Relationship Diagram](screenshots/Figure_66_AgriScope_Rwanda_ERD.png)

## 9. Data Cleaning and Transformation

Original agricultural records are first imported into staging tables without modifying their source values.

PL/SQL routines are then used to:

- Remove unnecessary whitespace.

- Convert valid text values into numeric values.

- Standardize agricultural crop information.

- Match districts and agricultural seasons.

- Identify inconsistent farmer information.

- Detect invalid negative loss quantities.

- Preserve valid missing values.

- Record rejected rows with their rejection reasons.

- Populate normalized database tables.

The loading implementation uses cursors, BULK COLLECT, FORALL, exception handling and transaction management.

### Data Cleaning Results

| Survey Year | Original Records | Accepted Records | Rejected Records |
|---|---:|---:|---:|
| 2022 | 36,005 | 35,989 | 16 |
| 2024 | 35,584 | 35,476 | 108 |
| Total | 71,589 | 71,465 | 124 |

The overall acceptance rate is approximately 99.83%.

### Rejection Reasons

| Rejection Reason | Records |
|---|---:|
| Conflicting farmer type information | 16 |
| Negative storage loss quantities | 108 |
| Total | 124 |

Rejected records are retained for investigation rather than silently discarded.

![Data Quality Analysis](analytics/charts/01_data_quality.png)

## 10. Business Rules

The following business rules are implemented using database constraints, PL/SQL packages and triggers.

| Rule | Description |
|---|---|
| BR01 | Agricultural production quantities must not be negative. |
| BR02 | Harvested and remaining quantities must be consistent with recorded total harvest when both values are available. |
| BR03 | Agricultural records must reference valid relational entities. |
| BR04 | Applicable production usage quantities must not exceed the corresponding crop production quantity. |
| BR05 | Post-harvest loss quantities must not be negative. |
| BR06 | Total post-harvest losses must not exceed the corresponding crop production quantity when available. |
| BR07 | A loss percentage of at least 20% generates a high-loss alert. |
| BR08 | Inactive application users cannot access protected application features. |
| BR09 | Only authorized roles can perform protected operations. |
| BR10 | Only administrators can manage application user statuses and generate predictions. |
| BR11 | Important production, user and alert changes must be audited. |
| BR12 | AI database access must be restricted to approved read-only views. |

Historical records with overlapping usage and loss quantities are identified through an allocation warning view for further investigation.

## 11. User Roles and Security

The application implements three user roles.

### Farmer

A farmer can:

- View the agricultural dashboard.

- View district and crop production reports.

- View post-harvest loss reports.

- View agricultural predictions.

- View prediction model comparisons.

- View data quality reports.

### Agricultural Officer

An agricultural officer can:

- Access agricultural reports.

- Review agricultural loss alerts.

- Update authorized production quantities.

- Perform agricultural monitoring activities.

### Administrator

An administrator can:

- Access agricultural reports.

- Manage application users.

- Activate or deactivate user accounts.

- Generate agricultural predictions.

- Review audit history.

- Perform authorized administrative operations.

### Oracle Database Accounts

| Account | Responsibility |
|---|---|
| AGRIWATCH | Database owner and implementation account |
| AGRIWATCH_APP | Restricted application account |
| AGRIWATCH_AI | Restricted read-only AI account |

The application account has EXECUTE permission on APP_PKG.

The AI account has SELECT permission on ten approved analytical views and does not receive direct access to the owner's underlying tables.

Actual Oracle database passwords are not included in the project source code.

Application password hashing is implemented for educational demonstration purposes and would require stronger password protection in a production deployment.

## 12. PL/SQL Implementation

The project implements six PL/SQL packages.

| Package | Responsibility |
|---|---|
| DATA_CLEANING_PKG | Cleans and validates agricultural values |
| DATA_LOAD_PKG | Loads and transforms agricultural records |
| SECURITY_PKG | Handles authentication and role-based authorization |
| BUSINESS_RULES_PKG | Enforces agricultural business operations |
| PREDICTION_PKG | Evaluates and generates agricultural predictions |
| APP_PKG | Provides the role-based application interface |

The implementation demonstrates:

- Variables and constants.

- Conditional statements.

- Loops.

- Explicit and implicit cursors.

- Procedures and functions.

- Package specifications and bodies.

- Custom exceptions.

- BULK COLLECT and FORALL.

- Database triggers.

- Transaction management.

- Role-based authorization.

- Data validation and reporting.

## 13. Triggers and Audit History

Seven database triggers are implemented and enabled.

| Trigger | Purpose |
|---|---|
| TRG_PRODUCTION_VALIDATE | Validates agricultural production quantities |
| TRG_USAGE_VALIDATE | Validates agricultural production usage |
| TRG_LOSS_VALIDATE | Validates and calculates post-harvest losses |
| TRG_LOSS_ALERT | Automatically manages high-loss alerts |
| TRG_PRODUCTION_AUDIT | Records important production changes |
| TRG_USER_AUDIT | Records application user changes |
| TRG_ALERT_AUDIT | Records agricultural alert changes |

### Audit Information

The audit mechanism records:

- The responsible user or database actor.

- The affected database table.

- The affected record.

- The action performed.

- Previous values.

- Updated values.

- Date and time of the action.

At final verification, the database contained 35,049 audit records, including records generated during historical productivity updates and alert initialization.

## 14. Agricultural Data Analytics

The project includes a Jupyter Notebook named:

`analytics/AgriScope_Analytics.ipynb`

The notebook uses analytical CSV exports obtained from Oracle Database.

Nine charts were generated.

### 14.1 Seasonal Production Comparison

| Survey Year | Accepted Records | Recorded Sample Harvest |
|---|---:|---:|
| 2022 | 35,989 | 98,273,741 kg |
| 2024 | 35,476 | 107,919,677 kg |

The recorded sample harvest increased by approximately 9.82% between the two survey periods.

![Seasonal Production Comparison](analytics/charts/02_seasonal_production.png)

### 14.2 District Production Analysis

Bugesera recorded the highest sample harvest in 2024.

| District | Recorded Sample Harvest |
|---|---:|
| Bugesera | 12,732,186 kg |
| Nyagatare | 11,544,378 kg |
| Gisagara | 11,042,495 kg |
| Kirehe | 9,162,408 kg |
| Rusizi | 8,125,733 kg |

![District Production Analysis](analytics/charts/03_district_production.png)

### 14.3 Crop Production Analysis

Paddy rice recorded the highest sample harvest in 2024, followed by maize and Irish potato.

![Crop Production Analysis](analytics/charts/04_crop_production.png)

The unusually large paddy rice quantities require further data-quality investigation and should not be interpreted as national production estimates.

### 14.4 Crop Productivity Analysis

Cooking banana recorded the highest average productivity among the qualifying crops in 2022, at approximately 17,527.49 kg/ha.

A minimum of 30 available observations per crop was required for the comparison.

![Crop Productivity Analysis](analytics/charts/05_crop_productivity.png)

Verified crop productivity values were not available for the 2024 dataset.

### 14.5 Post-Harvest Loss Analysis

The system identifies agricultural records with high post-harvest loss percentages.

| Survey Year | High-Loss Records |
|---|---:|
| 2022 | 24 |
| 2024 | 67 |
| Total | 91 |

![Post-Harvest Loss Analysis](analytics/charts/06_post_harvest_losses.png)

### 14.6 Agricultural Production Usage

| Survey Year | Average Sold Percentage | Average Consumption Percentage |
|---|---:|---:|
| 2022 | 35.62% | 51.01% |
| 2024 | 39.78% | 46.02% |

![Agricultural Production Usage](analytics/charts/09_production_usage.png)

These values represent average recorded percentages rather than weighted national agricultural production shares.

### Key Agricultural Findings

1. Recorded sample harvest increased by approximately 9.82% between 2022 and 2024.

2. Bugesera recorded the highest district sample harvest in 2024.

3. Cooking banana recorded the highest qualifying average crop productivity in 2022.

4. A total of 91 high post-harvest loss records were identified.

5. The average recorded sold percentage increased between the two survey years.

6. Historical Persistence performed better than the Crop Mean prediction method.

## 15. Agricultural Prediction

The prediction component compares two methods.

### Historical Persistence

This method uses the previous recorded production quantity for the same crop and district as its next-period estimate.

### Crop Mean

This method uses the historical average production quantity for a crop across available districts.

### Model Evaluation

Both models were evaluated using 742 matched agricultural observations.

| Model | MAE | RMSE |
|---|---:|---:|
| Historical Persistence | 34,613.29 | 174,888.62 |
| Crop Mean | 127,349.92 | 582,910.54 |

Historical Persistence was selected because it achieved the lowest RMSE and MAE.

![Prediction Model Comparison](analytics/charts/07_prediction_model_comparison.png)

The system generated 1,812 prediction records, consisting of 906 estimates for each prediction method.

The recommended prediction view exposes the 906 estimates from the better-performing method.

![Agricultural Predictions](analytics/charts/08_agricultural_predictions.png)

The 2026 estimates are illustrative predictions generated from historical survey information, not verified actual production figures.

## 16. AgriScope AI Assistant

AgriScope AI allows users to ask agricultural questions using natural language.

The assistant uses:

- Python.

- Ollama.

- Qwen2.5 1.5B.

- SQL*Plus.

- Oracle read-only analytical views.

### AI Architecture

```text

User Natural-Language Question

              |

              v

     Ollama Question Classification

              |

              v

       Python Input Validation

              |

              v

       Approved SELECT Query

              |

              v

            SQL*Plus

              |

              v

    Oracle AGRIWATCH_AI Account

              |

              v

      Verified Database Results

              |

              v

       AgriScope AI Answer

```

The AI model classifies supported questions. Python selects predefined SQL queries and formats the actual Oracle results.

The model does not receive permission to execute arbitrary SQL statements.

### Supported Question Categories

- Seasonal agricultural production.

- District agricultural production.

- Crop production.

- Crop productivity.

- Post-harvest losses.

- Data quality.

- Prediction model comparison.

- Agricultural predictions.

- Agricultural production usage.

### Supported Question Example

**Question:** Which district had the highest harvest in 2024?

**Database-grounded result:** Bugesera recorded the highest sample harvest of 12,732,186 kg.

### Unsupported Question Example

**Question:** What was the agricultural production in Rwanda in 2023?

**System response:** The requested year is not available.

Unrelated questions are also rejected rather than answered using unsupported information.

### AI Security

- The AI connects using AGRIWATCH_AI.

- Only approved SELECT queries are executed.

- The AI account has no direct access to underlying owner tables.

- Actual database passwords are entered at runtime.

- Unsupported years and question categories are rejected.

- Numerical answers come from Oracle query results.

## 17. PL/SQL Application Interface

The system provides a role-based interface using PL/SQL and DBMS_OUTPUT.

The application allows users to log in, access authorized features, display agricultural reports and log out.

### Farmer Menu

```text

WELCOME TO AGRISCOPE RWANDA

AGRISCOPE RWANDA - MAIN MENU

Role: Farmer

1. Dashboard

2. District production

3. Crop production

4. Post-harvest loss report

5. Agricultural predictions

6. Prediction model comparison

7. Data quality report

0. Logout

```

Agricultural officers and administrators receive additional menu options according to their roles.

## 18. Final Database Verification

### Database Objects

| Object | Total |
|---|---:|
| Tables | 21 |
| Analytical views | 18 |
| Package specifications | 6 |
| Package bodies | 6 |
| Enabled triggers | 7 |
| Foreign key relationships | 19 |
| Invalid database objects | 0 |

### Database Records

| Description | Total |
|---|---:|
| Raw 2022 records | 36,005 |
| Raw 2024 records | 35,584 |
| Production records | 71,465 |
| Rejected records | 124 |
| Farmers | 28,458 |
| Plots | 34,100 |
| Crops | 84 |
| Districts | 30 |
| Production usage records | 71,465 |
| Post-harvest loss records | 71,465 |
| Loss alerts | 91 |
| Audit records | 35,049 |
| Predictions | 1,812 |
| Recommended predictions | 906 |

The existing database was successfully verified with no invalid database objects.

## 19. Project Folder Structure

```text

AgriWatch_Rwanda/

|
|-- README.md

|-- .gitignore

|
|-- sql/

|   |-- 01_database_setup.sql

|   |-- 02_create_tables.sql

|   |-- 03_staging_tables.sql

|   |-- 04_verify_raw_data.sql

|   |-- 05_data_profiling.sql

|   |-- 06_reference_data.sql

|   |-- 07_crop_mapping.sql

|   |-- 08_data_cleaning_pkg.sql

|   |-- 08_data_load_append.sql

|   |-- 09_data_transformation.sql

|   |-- 10_security_pkg.sql

|   |-- 11_business_rules_pkg.sql

|   |-- 12_triggers_and_audit.sql

|   |-- 13_analytics_views.sql

|   |-- 14_prediction_pkg.sql

|   |-- 15_user_interface.sql

|   |-- 16_integration_tests.sql

|   |-- 17_final_refinements.sql

|   |-- 18_database_security.sql

|   |-- 19_final_business_rules.sql

|   |-- 20_ai_production_usage.sql

|
|-- data/

|   |-- raw/

|   |   |-- 2022/

|   |   |-- 2024/

|   |-- processed/

|
|-- analytics/

|   |-- AgriScope_Analytics.ipynb

|   |-- agriscope_ai.py

|   |-- test_oracle_connection.py

|   |-- charts/

|   |-- exports/

|
|-- screenshots/

|
|-- report/

```

The technical folder name and Oracle schema names retain their original AgriWatch identifiers to preserve compatibility with the existing database implementation.

The public-facing project name is AgriScope Rwanda.

## 20. Installation and Execution

### Prerequisites

- Oracle Database 21c XE.

- Oracle SQL Developer.

- SQL*Plus.

- Python.

- Jupyter Notebook.

- Matplotlib.

- Ollama.

- The Qwen2.5 1.5B model.

- Original NISR agricultural survey datasets.

### Database Setup

1. Install and start Oracle Database XE.

2. Connect to the XEPDB1 pluggable database.

3. Create the AGRIWATCH database owner using the required administrative permissions.

4. Create an SQL Developer connection for AGRIWATCH.

5. Create the relational and staging tables.

6. Import the original 2022 and 2024 datasets into their corresponding staging tables.

7. Verify the original data counts.

8. Populate agricultural reference tables and crop mappings.

9. Compile the data cleaning and loading packages.

10. Transform the staging records into normalized tables.

11. Create the security, business rules, triggers and analytical views.

12. Create the prediction package and application interface.

13. Perform the integration tests at the appropriate implementation stage.

14. Apply the final refinements.

15. Configure the restricted application and AI database accounts.

16. Apply the final business rule and AI production usage scripts.

The numbered SQL scripts represent the original implementation sequence.

Administrative scripts require an appropriately authorized Oracle account. Application objects must be created under AGRIWATCH.

The data import step must be completed before executing the raw-data verification and transformation stages.

The integration tests contain stage-specific expected results and should not be rerun indiscriminately against the final populated database.

### Running the Analytics Notebook

From the project directory, create a Python virtual environment:

```powershell

python -m venv .venv

```

Install the required packages:

```powershell

.\.venv\Scripts\python.exe -m pip install notebook matplotlib

```

Start Jupyter Notebook:

```powershell

.\.venv\Scripts\python.exe -m notebook

```

Open:

```text

analytics/AgriScope_Analytics.ipynb

```

Run the notebook cells using the provided analytical CSV exports.

### Running AgriScope AI

Install Ollama and download the selected model:

```powershell

ollama pull qwen2.5:1.5b

```

Ensure Oracle Database and the local Ollama service are running.

Test the restricted Oracle database connection:

```powershell

.\.venv\Scripts\python.exe .\analytics\test_oracle_connection.py

```

Start AgriScope AI:

```powershell

.\.venv\Scripts\python.exe .\analytics\agriscope_ai.py

```

Enter the AGRIWATCH_AI database password when prompted.

Ask an agricultural question or type `exit` to close the assistant.

### Running the PL/SQL Application

Connect using the configured application account and enable DBMS_OUTPUT.

```sql

set serveroutput on size unlimited;

begin

    agriwatch.app_pkg.login('farmer01', 'Farmer123');

end;

/

```

The account above is a demonstration application user.

The database connection requires its separately configured Oracle database password.

## 21. Testing

The following areas were tested during development:

- Database object compilation.

- Primary and foreign key relationships.

- Data cleaning and rejection handling.

- Agricultural record reconciliation.

- Valid and invalid production quantities.

- Production usage validation.

- Post-harvest loss validation.

- Automatic loss alert generation.

- Audit history generation.

- Application authentication.

- Role-based access restrictions.

- Inactive user restrictions.

- Prediction model evaluation.

- Restricted database account access.

- Live AI database connectivity.

- Supported agricultural questions.

- Unsupported agricultural questions.

- Jupyter Notebook execution.

All seven triggers were enabled, and no invalid database objects remained during final verification.

The saved analytics notebook contained ten executed substantive code cells, one empty code cell and zero recorded error outputs.

## 22. System Limitations

The following limitations were identified:

- Only the available 2022 and 2024 Season B datasets are included in the analysis.

- Verified 2024 crop productivity information is unavailable.

- Agricultural quantities are unweighted sample observations, not official national production estimates.

- Some unusually large recorded quantities require additional investigation.

- Six historical allocation warnings require further agricultural data interpretation.

- Prediction methods are limited by the available historical survey periods.

- Agricultural predictions are estimates rather than guaranteed future results.

- The AI assistant supports predefined analytical question categories rather than unrestricted questions.

- Not every supported AI question category was individually tested.

- The system uses a PL/SQL text-based interface rather than a full web application.

- A complete independent installation from an empty database has not yet been verified.

- Raw dataset redistribution is subject to NISR's applicable conditions.

## 23. Future Improvements

Possible future improvements include:

- Adding more agricultural survey years.

- Integrating additional agricultural datasets.

- Improving statistical treatment of survey weights.

- Developing a web-based agricultural dashboard.

- Supporting additional prediction methods.

- Improving agricultural anomaly detection.

- Expanding natural-language question coverage.

- Strengthening password protection for production use.

- Introducing automated deployment and regression testing.

## 24. Conclusion

AgriScope Rwanda demonstrates how Oracle Database and PL/SQL can be used to manage and analyze real agricultural survey information.

The system successfully processed 71,589 original agricultural survey records, accepted 71,465 records and retained 124 rejected records with documented reasons.

Through database constraints, PL/SQL packages, triggers, audit history, analytical views, predictive models and artificial intelligence, the project provides a structured approach to agricultural information management.

The implementation demonstrates the practical application of the concepts studied in INSY 8311 - Database Development with PL/SQL.

---

**Developed by:** Umuhire Sangwa Thania

**Student ID:** 29314

**University:** Adventist University of Central Africa

**Project:** AgriScope Rwanda

**Academic Year:** 2026-2027





## Original Dataset Access

The original agricultural survey datasets are retained locally
and excluded from GitHub because redistribution permission
has not been confirmed.

Official NISR dataset sources:

- 2022 Seasonal Agricultural Survey:
  https://microdatabk.statistics.gov.rw/catalog/103

- 2024 Seasonal Agricultural Survey:
  https://www.microdata.statistics.gov.rw/index.php/catalog/113

Download the Season B Crop Production datasets and place
them in the corresponding folders:

- data/raw/2022/
- data/raw/2024/

The analytical CSV exports required by the Jupyter Notebook
are available in analytics/exports/.


