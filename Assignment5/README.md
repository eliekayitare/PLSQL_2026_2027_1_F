# Assignment 5 – Registrar Module 2.0: Packages

**Course:** INSY 8311 – Database Development with PL/SQL  
**Student:** Dushimimana Rukundo Bless  
**Student ID:** 20251SEN476  
**Branch:** `20251SEN476_dushimimana_rukundo_bless_assignment5`  
**Deadline:** December 3, 2026

## 1. Project Overview

This assignment focuses on developing **Registrar Module 2.0** using Oracle PL/SQL packages.

The project organizes registrar-related functionality into reusable, modular packages. It focuses on package design, constants, utility operations, registrar business operations, reporting, integration testing, and package management.

## 2. Project Objectives

- Implement reusable PL/SQL packages.
- Centralize constants and commonly used utility operations.
- Organize registrar operations into a structured package.
- Develop reporting functionality.
- Test the integration of the packages.
- Demonstrate package compilation and management.

## 3. Project Structure

```text
Assignment5/
│
├── 01_setup_and_baseline.sql
├── 02_reg_constants_pkg.sql
├── 03_reg_util_pkg.sql
├── 04_registrar_pkg.sql
├── 05_report_pkg.sql
├── 06_integration_test.sql
├── 07_package_management.sql
├── README.md
└── 20251SEN476_dushimimana_rukundo_bless_assignment5.pdf
```

## 4. Implementation Phases

| Phase | File | Description |
|---|---|---|
| 0 | `01_setup_and_baseline.sql` | Database setup and baseline preparation |
| 1 | `02_reg_constants_pkg.sql` | Implementation of registrar constants |
| 2 | `03_reg_util_pkg.sql` | Reusable utility package |
| 3 | `04_registrar_pkg.sql` | Main registrar operations package |
| 4 | `05_report_pkg.sql` | Reporting package |
| 5 | `06_integration_test.sql` | Integration testing of the packages |
| 6 | `07_package_management.sql` | Package compilation and management |

## 5. Execution Order

Execute the SQL scripts in the following order:

1. `01_setup_and_baseline.sql`
2. `02_reg_constants_pkg.sql`
3. `03_reg_util_pkg.sql`
4. `04_registrar_pkg.sql`
5. `05_report_pkg.sql`
6. `06_integration_test.sql`
7. `07_package_management.sql`

This order follows the project's package dependencies and implementation phases.

## 6. Technologies

- Oracle Database
- PL/SQL
- Oracle SQL Developer / SQL*Plus

## 7. Testing and Verification

The integration testing script is used to verify that the implemented packages work together.

Package management scripts are used to inspect and verify package compilation and database object status.

## 8. Submission

The assignment is maintained in a dedicated Git branch:

`20251SEN476_dushimimana_rukundo_bless_assignment5`

The submission includes the SQL implementation scripts, README documentation, and the required PDF report.

All assignment changes are committed incrementally and pushed to the dedicated branch. No assignment work is pushed directly to the repository's default branch.