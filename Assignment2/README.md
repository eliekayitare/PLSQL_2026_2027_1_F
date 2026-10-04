# Assignment 2 Readme.Md

**Student:** Mpano Benjamin
**Student ID:** 20251SEN283
**Course:** INSY 8311 Database Development with PL/SQL

---
### Apprach used in Summary 

The assignment was done using SQL developer application and VS Code (to see line numbers in case of errors) and run using the LECTURE database connection we already have set up. 

---

## Reason for not using join courses on Task A1(a)

Joining EMPLOYEES and COURSES to DEPARTMENTS in the same query pairs every employee in a department with every course in that department, so the result has far more rows than either table actually has on its own (for example, 2 employees and 3 courses in a department become 6 combined rows). Because of this, COUNT and SUM end up counting each employee and each course multiple times instead of once, so the employee count, total salary, and course count would all come out wrong.

---

## Lessons Learned

- Learned to debug more by reading the error messages myself and figuring out the issue, instead of relying on AI too much.
- Improved my experience with loops and CASE statements, which helped me become more practical.

## Challenges Faced

- Several typos and bugs in the code that were hard to find which were frustrating at times.
