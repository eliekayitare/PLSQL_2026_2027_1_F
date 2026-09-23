NAMES: KAMIKAZI ANNE Dorcas
ID:29568
COURSE: DATABASE DEVELOPMENT WITH PL/SQL
GROUP: F


          Steps to run an SQL file
1.Open Oracle SQL Developer.
2.Connect to your database.
3.Open your connection, for example XEPDB1 / lecturer.
4.Enter your password if required.
5.Open your SQL file
6.Click File → Open.
7.Select your .sql file.
8.Click Open.
9.Your SQL code will appear in the SQL Worksheet.
10.Check that you are connected to the correct database.
11.Look at the connection name at the top of the worksheet.
12.Run the file
13.To run the whole SQL file, press F5 or click the Run Script button.
         14. Don't use Ctrl+Enter if you want to execute the entire file; F5 is better for a script containing many statements.
15.Check the Script Output
16.At the bottom, open Script Output.

17.Look for messages such as:

18.PL/SQL procedure successfully completed.

or

19.Table created.
20.If there is an error, SQL Developer will show the error and usually the line where it occurred.

21.Check your tables/results
For example:

SELECT * FROM students;

22.Then press Ctrl + Enter to run just that query.
