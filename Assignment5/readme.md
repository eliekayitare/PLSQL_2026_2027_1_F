Assignment 5 – Registrar Module 2.0: Packages
Course: INSY 8311 – Database Development with PL/SQL
Student: Ingabire Urujeni Rena
Student ID: 20251SEN244
Branch: 20251SEN244_Rena_Ingabire_Urujeni_assignment5

1. Project Overview
   This assignment focuses on developing Registrar Module 2.0 using Oracle PL/SQL packages.

The project organizes registrar-related functionality into reusable, modular packages. It focuses on package design, constants, utility operations, registrar business operations, reporting, integration testing, and package management.

2. Project Objectives
   Implement reusable PL/SQL packages.
   Centralize constants and commonly used utility operations.
   Organize registrar operations into a structured package.
   Develop reporting functionality.
   Test the integration of the packages.
   Demonstrate package compilation and management.
3. Project Structure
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

   └── 20251SEN244_Rena_Ingabire_Urujeni_assignment5.pdf

4. Implementation Phases
   Phase File Description

   01_setup_and_baseline.sql Database setup and baseline preparation

   02_reg_constants_pkg.sql Implementation of registrar constants

   03_reg_util_pkg.sql Reusable utility package

   04_registrar_pkg.sql Main registrar operations package

   05_report_pkg.sql Reporting package

   06_integration_test.sql Integration testing of the packages

   07_package_management.sql Package compilation and management

5. Execution Order
   Execute the SQL scripts in the following order:

   01_setup_and_baseline.sql

   02_reg_constants_pkg.sql

   03_reg_util_pkg.sql

   04_registrar_pkg.sql

   05_report_pkg.sql

   06_integration_test.sql

   07_package_management.sql

This order follows the project's package dependencies and implementation phases.

6. Technologies

   Oracle Database

   PL/SQL

   Oracle SQL Developer

7. Testing and Verification
   The integration testing script is used to verify that the implemented packages work together.

Package management scripts are used to inspect and verify package compilation and database object status.

8. Submission
   The submission includes the SQL implementation scripts, README documentation, and the required PDF report.

All assignment changes are committed incrementally and pushed to the dedicated branch. No assignment work is pushed directly to the repository's default branch.
