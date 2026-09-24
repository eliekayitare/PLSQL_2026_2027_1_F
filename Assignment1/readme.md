# Assignment 1 report for 29803_ineza_ange_promise_asignment1
## Introduction
This report personally summarizes the journey of Ineza Ange Promise with id 29803 on doing PLSQL_2026_2027_1F work.
I started by creating my own branch on the github which is 29803_ineza_ange_promise_assignment1. Throughout doing the assignment I used oracle developer to run some queries and also visual studio code. I would draft my codes in oracle developer, run them and then write them or paste them in the .sql file in visual studio code. Now I am going to ry and demonstrate each section.
## Explanation
To execute the assignment queries, I wrote and edited my SQL codes inside VS Code and executed it against my local Oracle Database instance (XEPDB1), where my tables and sample dataset were pre-populated. I also did run the code by connecting VS Code directly to Oracle via the Oracle Developer tools extension.
### Section A
This section focuses on retrieving specific subsets of data from individual tables using filtering criteria and sorting parameters. It uses standard WHERE operators (>=, =) to limit output, ORDER BY to sort records sequentially, and conditional CASE logic to derive human-readable attributes like student academic standings on the fly. Additionally, string pattern matching with LIKE and ANSI date literals are applied to filter records by specific domain names and enrollment dates.
## Section B
This section computes aggregate summary metrics across grouped dataset rows using built-in SQL statistical functions. Core tasks apply AVG(), COUNT(), MAX(), and MIN() alongside GROUP BY clauses to summarize data by department, student, or course. It also uses HAVING clauses to filter results post-aggregation (e.g., isolating courses with high enrollment volumes) and incorporates LEFT JOIN handling to accurately count items with zero occurrences.
## Section C
Section C: Joins

This section combines relational data across multiple tables using primary key and foreign key relationships. It leverages INNER JOIN operations to compile comprehensive records (such as linking students, courses, and grades), LEFT JOIN structures to retain un-enrolled students or courses lacking department budgets, and recursive self-joins to map employees to their respective managers. Multi-join aggregations are also used to generate department summaries with manager details and total employee counts.
## Section D
This section uses nested subqueries to solve multi-step data lookup problems without relying solely on traditional joins. It uses uncorrelated subqueries with IN and NOT IN operators to filter set memberships (such as finding un-enrolled courses), as well as correlated subqueries where inner queries run iteratively against outer row attributes. This enables row-by-row comparisons against overall dataset means and intra-departmental salary maximums.
## Section E
This section modifies the structural schema of the database and manages underlying row data safely. It uses ALTER TABLE to append columns with explicit foreign key constraints, UPDATE statements to apply conditional scalar salary adjustments, and pre-audit SELECT queries to verify affected rows before executing destructive DELETE operations. Lastly, it encapsulates complex queries into reusable database views using CREATE OR REPLACE VIEW.
## Section F
This section performs advanced intra-group evaluation using SQL analytic window functions without collapsing individual detail rows into aggregate buckets. By utilizing the RANK() OVER (PARTITION BY ... ORDER BY ...) clause, it segments students into discrete cohorts based on enrollment dates and assigns relative GPA ranks within each cohort while preserving full row-level details.
## Conclusion
Overall this project required some oracle knowledge and oracle developer program with a good working interface of Virtual Studio Code.