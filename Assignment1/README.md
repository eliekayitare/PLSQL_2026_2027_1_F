\# Assignment 1: SQL Mastery — Testing Report

\*\*Name:\*\* Guy Nkubana | \*\*Student ID:\*\* 29056



\## Overview

The file "29056\_guy\_nkubana\_assignment1" includes queries that cover a multitude of different sql operations. I used oracle sql developer for query writing and testing using data from the already inserted values in class. After testing queries in each section, I would then copy them in a blank .sql file in vs code for submission.



\## Section A: Filtering, Sorting and Expressions



Here I have used filtering using WHERE clause (comparison operators, AND, LIKE and date filtering) and sorting using ORDER BY in simple SELECT queries. GPA is grouped into sections in A3 using CASE WHEN. Main topics: retrieving data from a single table, filtering and creation of conditional columns.



I made an error in using > instead of >= when filtering on the dates in A1 and A4. This caused the boundary value to be removed without any error. I realised this after re-reading the question and by running a query to see the number of rows before and after correcting the error. I also altered the LIKE filter in A4 from '%email.com%' to '%@email.com' as this was overly permissive.



Section B: Aggregation and Grouping



Uses GROUP BY and aggregate functions: MAX(), MIN(), AVG(), COUNT(), with rounding via ROUND(). HAVING is introduced which allows filtering on results of aggregate functions (as opposed to filtering on rows using WHERE). LEFT JOIN is used in B2 so that rows with zero values are not filtered out. Main topic: aggregation of data in groups.



Section C: Joins



Uses joins between tables. INNER JOIN in C1, LEFT JOIN in C2, C4 and C5 and self-join in C3. NVL() is also used to deal with nulls. C4 uses the 'left join and IS NULL' method for retrieving rows which do not have a corresponding row in the other table without the use of a subquery. Main topic: joining of data from multiple tables including the use of anti-joins.



Section D: Subqueries



Uses subqueries in place of joins. IN using subqueries in D1 and D4, a correlated subquery in D2 and D3 where the inner query is evaluated for each row in the outer query and NOT IN with null safe in D4. Main topic: subqueries and correlated queries used to perform row by row matching.



Section E: Data Manipulation and Definition



Data manipulation and data definition. ALTER TABLE ... ADD in E1 and ADD CONSTRAINT ... FOREIGN KEY in E1. UPDATE in E2. DELETE with a pre-checking query using SELECT in E3 (safe delete). CREATE VIEW in E4



\## Section F: Bonus



Single query using RANK() OVER (PARTITION BY ... ORDER BY ...) to rank students within cohorts without collapsing rows via GROUP BY. Core skill: analytic/window functions for per-group ranking while keeping row-level detail.



\## Issues Encountered



A main issue I encountered was While creating the honor\_roll view in E4, I hit an ORA-01031 insufficient privileges error. I resolved it by connecting as SYSTEM and running GRANT CREATE VIEW TO lecturer, then reran the CREATE VIEW statement successfully and confirmed it with "SELECT \* FROM honor\_roll;"

