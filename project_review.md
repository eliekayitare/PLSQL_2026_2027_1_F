# RWANDA LIBRARY LINK
## Project Review and Development Plan

### 1. Project Summary

Rwanda Library Link is a centralized inter-library resource-sharing system designed to connect participating libraries across Rwanda.

The project uses Oracle Database 21c and PL/SQL to demonstrate database design, data management, automation, security, and analytics.

### 2. Final Database Structure

The database consists of exactly 12 main tables:

1. LIBRARIES
2. BRANCHES
3. USERS
4. BOOKS
5. BOOK_COPIES
6. LOAN_REQUESTS
7. BORROWING_POLICIES
8. LOANS
9. TRANSFERS
10. ACTIVITY_LOGS
11. DATA_IMPORT_LOGS
12. RAW_BOOKS_STAGING

### 3. Dataset Requirements

The project will use the Goodreads Books dataset containing approximately 11,127 records.

Actual Goodreads records will be imported and processed separately from simulated operational records.

### 4. Planned Development Phases

**Phase 1 – Documentation and Database Design**
- Project documentation.
- Business rules.
- Data-source documentation.
- Database table descriptions.
- Entity Relationship Diagram.

**Phase 2 – Database Verification and Data Population**
- Verify all 12 tables and constraints.
- Import Goodreads data.
- Populate operational tables with simulated records.
- Verify relationships and record counts.

**Phase 3 – PL/SQL Development**
- Stored procedures.
- Functions.
- Triggers.
- Cursors.
- Packages.
- Exception handling.
- Business-rule enforcement.

**Phase 4 – Security and Auditing**
- User roles and permissions.
- Account-status restrictions.
- Activity logs.
- Transaction history.

**Phase 5 – Analytics and Reporting**
- Analytical SQL queries.
- Dashboard charts.
- Library performance reports.
- Borrowing and transfer analysis.
- Demand prediction.

**Phase 6 – Application Development**
- Web-based interface.
- Reader functionality.
- Librarian functionality.
- Administrator functionality.
- Natural-language questions to the system.

**Phase 7 – Testing and Demonstration**
- Test database operations and business rules.
- Demonstrate triggers and PL/SQL components.
- Verify data quality and record counts.
- Prepare a 3–5 minute demonstration video.

### 5. Lecturer's Expected Requirements

The project aims to demonstrate:

- At least 10 PL/SQL implementations or features.
- At least three user roles.
- Six business rules.
- Automatic triggers.
- More than 10,000 real dataset records.
- Raw data staging and cleaning.
- Accepted and rejected records.
- Import and activity logs.
- User permissions and security.
- Analytical queries and dashboard charts.
- Prediction or forecasting.
- Natural-language interaction.
- A web application interface.

### 6. Proposed Demonstration Data Targets

| Table | Target Records |
|---|---:|
| LIBRARIES | 20 |
| BRANCHES | 50 |
| USERS | 500 |
| BOOKS | 11,127 |
| BOOK_COPIES | 15,000 |
| LOAN_REQUESTS | 5,000 |
| BORROWING_POLICIES | 50 |
| LOANS | 3,500 |
| TRANSFERS | 1,500 |
| ACTIVITY_LOGS | 10,000 |
| DATA_IMPORT_LOGS | 3 |
| RAW_BOOKS_STAGING | 11,127 |

These are proposed targets, not verified existing records. Actual accepted BOOKS records may be fewer than the raw Goodreads records if validation rejects some entries.

### 7. Current Project Status

The project has undergone database installation and recovery following computer crashes.

The current development environment includes:

- Windows 10 Pro, 64-bit.
- Oracle Database 21c Express Edition.
- Oracle SQL Developer 26.2.
- Visual Studio Code.

The Oracle schema is `RLL_USER`, using the `XEPDB1` service.

The database must be verified before further development. Previous records were cleared, so table structures and constraints should be checked before fresh data population.

### 8. Conclusion

The project will be developed in phases, with emphasis on data integrity, realistic testing, correct PL/SQL implementation, and understanding each development stage.

The final objective is a functional prototype demonstrating centralized library resource sharing through Oracle Database and a web-based interface.