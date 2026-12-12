 Rwanda Commercial Establishment Fire Safety Inspection and Corrective Action Monitoring System

Course: INSY 8311 – Database Development with PL/SQL  
Student: Sheja Sandra  
Student ID:29549

 1. Project Overview

The Rwanda Commercial Establishment Fire Safety Inspection and Corrective Action Monitoring System is a database-driven application developed to support the management of fire-safety inspections at commercial establishments.

The project focuses on a practical problem: recording an inspection is not enough. When a safety issue is identified, it should be documented, assigned for corrective action and monitored through follow-up activities.

To address this, I developed an Oracle database with SQL and PL/SQL functionality, together with a Flask web application. The system brings establishment information, inspections, findings, corrective actions, risk assessments and audit records into one application.

 2. Problem Being Addressed

Managing inspection information using separate files or manual records can make it difficult to track inspection history, identify unresolved findings, monitor overdue corrective actions and determine who made changes to important records.

The system provides a centralised approach to managing these activities. It supports authorised users in recording inspections, managing findings, following up on corrective actions and reviewing audit history.

## 3. Data Source

The project uses the Rwanda Establishment Census 2017 from the National Institute of Statistics of Rwanda (NISR).

- Dataset: Rwanda Establishment Census 2017
- Total establishment records: 190,288
- Original variables: 71
- Staging columns: 72, including an additional source-record identifier.

The census contains establishment information such as location, economic activity, size and manager characteristics.

Important:The census is an establishment reference dataset, not a fire-incident or fire-inspection dataset. Inspection, finding, corrective-action and risk-assessment records used to demonstrate the application workflow are demonstration records.

4. Structured and Unstructured Data

The source dataset contains structured establishment attributes as well as unstructured text responses.

Structured data includes fields such as province, district, establishment size and manager characteristics. These fields have defined formats and can be profiled, standardised and validated using SQL.

The `Q22_OTHER` field provides an example of unstructured text data. It contains descriptions entered by respondents when they selected an "other" registration response.

The Oracle profiling query returned:

| Profiling measure | Result |
|---|---:|
| Total records examined | 190,288 |
| Populated unstructured text responses | 788 |
| Blank or NULL responses | 189,500 |
| Distinct text responses | 357 |

The free-text responses were examined separately from structured attributes. Original respondent-entered information was retained for traceability. Other text-stored fields, such as `Q15_2`, `Q22` and `Q24`, contain coded or categorical responses and are distinguished from free-text data.

5. Technologies Used

- Oracle Database 21c XE
- Oracle SQL Developer
- SQL and PL/SQL
- Python and Flask
- HTML, CSS and JavaScript
- Jupyter Notebook

 6. Database Design

The database contains 17 tables organised around establishment data, application security, inspection workflows, risk assessment and audit history.

| Database area | Tables |
|---|---|
| Establishment data | `CENSUS_STAGING`, `ESTABLISHMENTS`, `ESTABLISHMENTS_CLEAN` |
| Application security | `APP_ROLES`, `APP_USERS`, `APP_USER_CREDENTIALS` |
| Inspection workflow | `INSPECTORS`, `INSPECTIONS`, `INSPECTION_FINDINGS`, `CORRECTIVE_ACTIONS`, `INSPECTION_CHECKLIST_ITEMS`, `INSPECTION_EVIDENCE`, `FOLLOW_UP_INSPECTIONS`, `INSPECTION_SCHEDULES` |
| Monitoring and control | `RISK_ASSESSMENTS`, `INSPECTION_NOTIFICATIONS`, `AUDIT_HISTORY` |

The database uses constraints and PL/SQL procedures to support data integrity, user authorisation, audit access and risk calculation.

Three audit triggers monitor changes to inspections, findings and corrective actions.

7. Data Cleaning and Validation

The source records were loaded into Oracle staging tables before the establishment data was standardised and validated.

The SQL scripts cover data profiling, cleaning, validation, constraints, business rules, application security, inspection workflows, audit functionality, risk assessment and final verification.

The main validation results were:

| Validation measure | Result |
|---|---:|
| Records loaded | 190,288 |
| Records standardised | 190,288 |
| Records removed | 0 |
| Duplicate source-record identifier groups | 0 |
| Establishment records validated | 190,288 |

Special census codes, including values such as `9` and `9999`, were reviewed as coded values rather than automatically deleted.

The cleaning process preserved the establishment records and their source identifiers.

 8. User Roles

The application has four user roles:

- **Administrator:** Manages application users and access.
- **Fire Safety Inspector:** Records inspections, checklist results and findings.
- **Inspection Supervisor:** Oversees inspection activities and corrective-action progress.
- **Data Analyst:** Reviews analytical results and performs authorised risk assessments.

9. Business Rules

The project is based on the following business rules:

1. Every establishment must have a unique establishment identifier.
2. Every inspection must be assigned to a registered inspector.
3. Every finding requiring corrective action must have a corresponding corrective-action record.
4. Findings must use approved severity levels: `LOW`, `MEDIUM`, `HIGH` or `CRITICAL`.
5. Corrective-action due dates cannot be earlier than their assignment dates.
6. Only active, authorised users with appropriate roles can perform restricted operations.
7. Changes to inspections, findings and corrective actions must be recorded in audit history, including who made the change and when.

10. Web Application

The Flask application provides a user interface connected to the Oracle database.

Its main modules include:

- Dashboard
- Establishments
- Inspections
- Inspection Findings
- Corrective Actions
- Follow-up Inspections
- Risk Management
- Analytics
- Prediction Centre
- Ask System
- Notifications
- User Management
- Audit History

The establishment module provides access to the census records, while the inspection modules demonstrate how inspection activities and corrective actions can be managed.

The Ask System supports natural-language-style questions about information available in the application.

 11. Risk Assessment and Analytics

The project includes a rule-based risk assessment procedure implemented in PL/SQL. It evaluates inspection-related information and calculates a risk score and risk classification.

The application also provides analytical charts for reviewing establishment information and inspection-related records.

The risk assessment is a project decision-support approach. It is not a trained machine-learning model or an official Government of Rwanda fire-risk formula.

 12. Repository Contents

.
├── README.md
├── 29549_sheja_sandra_proposal.pdf
├── reports/
│   └── 29549_Sheja_Sandra_Report.pdf
├── scripts/
│   ├── 01_complete_data_profiling.sql
│   ├── 02_data_cleaning.sql
│   ├── 03_data_cleaning_validation.sql
│   ├── 04_database_constraints_and_business_rules.sql
│   ├── 05_users_roles_and_security.sql
│   ├── 06_inspection_workflow_and_audit.sql
│   ├── 07_risk_assessment_and_analytics.sql
│   ├── 08_final_system_verification.sql
│   └── 09_authentication_setup.sql
├── web/
├── notebooks/
│   └── notebook.ipynb
└── └── screenshot/
13. Running the Web Application

The application requires a working Oracle Database 21c XE environment and valid database connection settings.

From the repository directory, open Command Prompt and run:

```bat
cd web
python -m venv venv
venv\Scripts\activate
pip install -r requirements.txt
```

Create a local `.env` file using `.env.example` as a template. Enter the connection details for your Oracle environment. Do not upload the `.env` file or passwords to GitHub.

Run the application checks:

```bat
python selftest.py
```

Start the application:

```bat
python app.py
```

Open:

```text
http://127.0.0.1:5000
```

The application runs locally and requires Oracle to be running.

14. Notebook

The supplementary notebook is stored in `notebooks/notebook.ipynb`. It supports final-stage descriptive analysis and visualisation of the establishment dataset.

15. Project Limitations

- The establishment census dates from 2017 and should not be treated as a current register of all commercial establishments.
- The census does not contain fire-inspection outcomes. Workflow records are demonstration records.
- The risk assessment uses project-defined rules and is not an officially approved fire-safety risk formula.
- The web application is configured for local demonstration rather than public production deployment.

16. Conclusion

This project brings together database design, data cleaning, SQL and PL/SQL programming, business rules, access control, audit tracking and a web application.

It demonstrates how establishment information can be organised and how inspection findings and corrective actions can be managed through a centralised workflow.

