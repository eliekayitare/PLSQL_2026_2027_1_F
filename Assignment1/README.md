Assignment 1

Names: Ishimwe Ghislain
ID: 20251SEN170
INSY 8311 - Database Development with PL/SQL

Testing process

I ran every query in SQL Developer on my own lecturer schema before putting it in the .sql file. Some things came up while i was testing that changed how i did certain tasks, writing them here.

C3 (self join on employees) had a bug that was not easy to see at first. My first version was using NVL() on the concatenated manager name to show 'No Manager' for employees that dont have one:

NVL(m.first_name || ' ' || m.last_name, 'No Manager')

This one runs with no error, but every employee with no manager was just showing blank instead of writing 'No Manager'. I checked the data and manager_id was really NULL for those rows so i was confused why NVL is not catching it. After testing small pieces i found out the problem, Oracle's || operator is treating a NULL as empty string when you concatenate, not as NULL. So NULL || ' ' || NULL becomes just a space ' ', not NULL, and NVL(' ', 'No Manager') just gives back the space because a space is not a NULL. I fixed by checking m.employee_id IS NULL (that is the real join column, which is actually NULL when no match) inside a CASE, before doing the concatenation part. after that it correctly showed 'No Manager' for the 8 employees with no manager.

C4 and D4 both gave "no rows selected". C4 wants students with zero enrollments and D4 wants courses with zero enrollments. both queries run fine but come back empty which at first got me thinking maybe my join or subquery is wrong somewhere. I checked again with B2 (enrollment count per course) and also saw that all 50 student id show up somewhere in the 75 enrollment rows, so this confirmed it is correct, every student and every course in this data already has at least one enrollment so there is nothing to return for these two.

Some notes on tasks that i did are:

For D4 i added WHERE course_id IS NOT NULL inside the NOT IN subquery just to be safe, even if course_id is never null in this data anyway. if a NOT IN subquery ever return even one NULL, oracle will silently make the whole NOT IN return zero rows no matter what, so better to guard for it than get caught later by it.

For C5 i used a scalar subquery for the employee count per department instead of joining directly, because joining departments to employees on department name would multiply the manager row for every matching employee instead of one row per department like the task wanted.

For E3 i ran the SELECT first to see which rows the DELETE would affect before deleting anything, got 5 rows, then ran DELETE and it said 5 rows deleted, so the numbers matched and i was sure it removed the correct ones only.

For B2 and B3 i used LEFT JOIN from courses to enrollments not inner join, since the task wanted courses with zero enrollment to still show up in B2, inner join would of dropped them.

Bonus points F1

SO i used RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) to rank the students by gpa inside their own enrollment_date group. checked that when there is a tie both students get the same rank number and the next one after them skips a number (like two people rank 1 then next is rank 3 not 2), and that ranking start back at 1 again every time enrollment_date changes to a new group.
