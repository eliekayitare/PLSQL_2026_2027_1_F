University Registrar Module (PL/SQL)

This project is an Oracle PL/SQL system that manages student course enrollments, grading, GPA updates, tuition calculations, and academic reporting. It replaces scattered standalone procedures with four organized packages.

Files & How to Run Them

Run the SQL scripts in your Oracle database in the exact order below:

01_setup_and_baseline_2.sql

Creates the registrar_log table and sequence to track system activity. It also runs initial queries to show baseline tuition and grade numbers before the packages are used.

02_reg_constants_pkg.sql

Stores all fixed rules and numbers in one place (such as grade cutoffs, maximum scores, GPA rules, and the 150,000 RWF per-credit tuition rate).

03_reg_util_pkg.sql

Provides helper functions that can be used directly inside SELECT queries, such as rounding scores to the nearest 0.5, converting numbers to letter grades, checking available seats, and formatting RWF currency.

04_registrar_pkg.sql

Handles core daily operations:

Enrolling students (checking that the student is active, the course isn't full, and graduate-level courses meet the 3.0 GPA requirement).

Recording and validating scores (0–100).

Recalculating student GPAs.

Tracking session activity counters in memory and logging actions to the database.

05_report_pkg.sql

Generates student tuition totals, prints formatted student transcripts, and displays course grade breakdowns by department.

06_integration_test.sql

Runs a full suite of tests (enrollment rules, score validation, GPA math, and session counters) inside a single transaction, then rolls everything back so your database stays clean.

07_package_management.sql

A database administration script that checks package status, maps dependencies, recompiles code, and cleans up old standalone functions/procedures.

Key Design Notes

No Auto-Commits: Procedures in registrar_pkg do not commit changes on their own, allowing multiple actions to be grouped into a single safe transaction.

Session Memory: Activity counters (enrollments, rejections, score updates) live only in memory for your current database session and reset when you disconnect or call reset_session.

Overloading: Functions like student_name and seats_left accept either numeric IDs or text codes/names for convenience.
