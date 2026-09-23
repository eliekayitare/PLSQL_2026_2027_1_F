# INSY 8311 - Assignment 1: SQL Mastery

**Student:** Inema Sentama Laure
**Student ID:** 28954
**Branch:** `28954_inema_sentama_laure_assignment1`

## Prerequisites

Before running the SQL file, make sure you have:

* Oracle Database 21c XE
* `XEPDB1` database
* Oracle SQL Developer or VS Code with Oracle SQL extension
* The starter database tables already created

The tables used are:

* `STUDENTS`
* `COURSES`
* `ENROLLMENTS`
* `EMPLOYEES`
* `DEPARTMENTS`

## Connecting to the Database

I connected to the `XEPDB1` database using Oracle SQL Developer and used the course database schema.

## How to Run

1. Open `28954_inema_sentama_laure_assignment1.sql`.
2. Connect to `XEPDB1`.
3. Run the queries section by section.
4. Check the results after running each query.

## File Structure

| Section | Topic                              |
| ------- | ---------------------------------- |
| A       | Filtering, Sorting and Expressions |
| B       | Aggregation and Grouping           |
| C       | Joins                              |
| D       | Subqueries                         |
| E       | DDL and DML                        |
| F       | Window Functions                   |

The SQL file contains comments before the queries to explain what each query does.

## Important Notes

Section E changes the database, so these queries should be run carefully.

* E1 adds the `advisor_id` column.
* E2 increases Engineering salaries by 5%.
* E3 deletes specific enrollment records.
* E4 creates the `honor_roll` view.

For E3, I used a `SELECT` first to check the records before deleting them.

## Project Files

Assignment1/
├── 28954_inema_sentama_laure_assignment1.sql
├── readme.md
└── 28954_inema_sentama_laure_assignment1.pdf


All the work is on my assignment branch:

`28954_inema_sentama_laure_assignment1`
