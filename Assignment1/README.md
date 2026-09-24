# Steps to Access and Check My SQL Assignment

## 1. Accessing My Work on GitHub

I uploaded my Assignment 1 work to the class GitHub repository using my assignment branch:

`student_id_firstname_lastname_assignment1`

The work is inside the **Assignment1** folder.

Inside this folder, there are my SQL file, `README.md`, and the PDF report.

## 2. Opening My SQL File

To check my SQL work:

1. Open the class GitHub repository.
2. Go to **Branches** and select my assignment branch.
3. Open the **Assignment1** folder.
4. Open my SQL file.
5. The queries are arranged from **A1 to F1**, following the order of the assignment.

I added comments before the queries to explain what I was doing in each question.

## 3. Running My Queries

I used Oracle with the required **XEPDB1** database to work on the queries.

To test my work, the queries can be copied from my SQL file and run one at a time, starting with **A1** and continuing to **F1**.

The sections can be checked as follows:

* **A1–A4:** Filtering, sorting, `CASE`, and date conditions.
* **B1–B5:** `AVG`, `COUNT`, `MAX`, `MIN`, `GROUP BY`, and `HAVING`.
* **C1–C5:** Inner joins, left joins, and a self-join.
* **D1–D4:** Subqueries and correlated subqueries.
* **E1–E4:** `ALTER TABLE`, `UPDATE`, `DELETE`, and creating a view.
* **F1:** `RANK()` with `PARTITION BY`.

## 4. Checking the Queries That Change Data

For the queries in Section E, I would check them carefully because some of them modify the database.

For **E1**, I added the `advisor_id` column to the `STUDENTS` table and connected it to `EMPLOYEES`.

For **E2**, I updated the salaries of employees in the Engineering department by 5%.

For **E3**, I first used a `SELECT` with the same conditions as the `DELETE`. This allowed me to see the records that would be deleted before actually deleting them.

For **E4**, I created the `honor_roll` view for students with a GPA of 3.7 or higher and then used `SELECT * FROM honor_roll` to check it.

## 5. Checking My Results

After running each query, I would compare the result with what the particular question asked for.

For example, **A1** should display students with a GPA of at least 3.5, with the highest GPA appearing first. **B2** should include courses even when they have zero enrollments because I used a `LEFT JOIN`. **C3** should show the employee together with their manager, or "No Manager" when there is no manager.

For the subquery questions in Section D, I would also check that the results are produced using the required subquery approach.

## 6. Files Included

The **Assignment1** folder contains:

* My SQL file containing the queries from A1 to F1.
* My `README.md` file explaining my work.
* My PDF report explaining my approach, what I learned, challenges, and possible improvements.

These files together show the SQL work I completed and the process I followed while doing the assignment.
