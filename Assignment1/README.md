Assignment 1 - so this file will tell anyone who has access to my branch how to use whatever which is in it

Names: Ishimwe Ghislain
ID: 20251SEN170
INSY 8311 - Database Development with PL/SQL

This folder has 3 things in it, the .sql file with all my queries, this README, and a pdf report. If you are looking at this and want to run the queries yourself or just see what i did, here is how.

What you need before running anything

You need Oracle Database XE installed and running, and SQL Developer to connect to it. You also need the same 5 tables this assignment is built on: students, courses, enrollments, employees, departments, all created inside a lecturer user in the XEPDB1 pluggable database. If you dont have that schema already, the queries in the sql file will just error out because the tables wont exist, so make sure that part is done first.

How to open and run the sql file

Open SQL Developer and connect to your own lecturer account, same way, hostname localhost, port 1521, service name XEPDB1, not SID. Once connected, open a new SQL Worksheet on that connection.

Then open the .sql file, you can just open it with a text editor to read it, or in SQL Developer itself go to File then Open and pick the file, it will load straight into a worksheet.

The file is split into sections, A B C D E and F, matching the assignment sections. Each query has a comment above it saying what its doing and why, so just read the comment first before running the query under it so you know what to expect.

To run one single query, click anywhere inside that query and press F9, or click the green run button. To run the whole file at once top to bottom, press F5 instead, that runs everything as a script.

A few queries are meant to come back empty on purpose, like C4 and D4, those check for students or courses with zero enrollments, and in this dataset every student and course already has at least one enrollment, so getting no rows back there is correct, not a bug.

Section E has some ALTER, UPDATE and DELETE statements in it, so if you run those on your own schema it will actually change your data, adding a column, raising salaries in Engineering by 5%, and deleting a few enrollment rows. Keep that in mind before running that part if you dont want your own data changed.

How to read the report

The pdf report has the same queries as the sql file but each one also shows a sample of what the output looked like when i ran it, so if you just want to see results without running anything yourself, that pdf is the easier way to check.

Any questions on why i wrote a query a certain way, its probably explained either in the comment above it in the sql file or in the testing notes part of the pdf, i tried to explain the tricky parts there, especially the self join one in section C which had a bug i had to fix.