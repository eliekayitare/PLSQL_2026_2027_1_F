A1(a). I used a LEFT JOIN from departments to employees so a department with no staff still shows up. I counted employee_id instead of using COUNT(*), because with a LEFT JOIN an empty department would otherwise be counted as having one employee. NVL turns the empty sums and averages into 0, and a correlated subquery gives the course count. I sorted by salary bill, highest first.

A1(b). I grouped by department name and budget, then used HAVING to compare the salary total with the budget. WHERE doesn't work here because it runs before the totals exist.

B1. I set up the four variables and worked out the BOOLEAN from the credits. Since PUT_LINE can't print a BOOLEAN, I turned it into the text TRUE or FALSE first.

B2. I used SELECT INTO with %TYPE variables for course 110. The "25 or fewer" rule needed less than or equal to, not less than, which is an easy mistake to make.

B3. I loaded Amy's whole row into an employees%ROWTYPE variable and used EXTRACT for the hire year. For complete years of service I used TRUNC on MONTHS_BETWEEN divided by 12, because ROUND would count a year she hasn't finished yet.

C1. I fetched John's row and wrote an IF/ELSIF/ELSE chain so only one message prints. NULL has to be tested with IS NULL, so I used that for commission_pct, and NVL for the total potential earnings.

C2. I fetched course 103, counted its enrollments with a separate COUNT query, then used IF/ELSIF. I ordered the checks so each branch only has to test its upper limit.

C3. I worked out Tom's age the same way as the years of service in B3. The age categories are one IF chain and the enrollment year note is a separate IF, as the question asked.

D1. I used a searched CASE for the grade and put the NULL check first. Otherwise a missing score would fall through to 'F', which would be wrong. Then I compared the computed grade with the stored one.

D2. A simple CASE on department_name gives the building code, and a CASE expression inside PUT_LINE gives the budget status.

D3. The rank needed a searched CASE because some titles are matched with LIKE (Developer, Engineer, Admin, Coordinator). The promotion check is an IF that needs rank 2 or better and a salary under 100,000.

E1. I used a basic LOOP starting at course 101, added up the credits and tuition each time, and stopped with EXIT WHEN the credits reached 15. I made sure the course ID goes up by one each pass, or the loop never ends.

E2. I used an explicit cursor and a WHILE loop. One fetch happens before the loop and another at the end of each pass, and that second fetch is what moves the loop forward. Inside I kept the totals, counted the high and low earners and tracked the highest paid person.

E3. I used a FOR loop from 1001 to 1010. Each student gets one query for the name and GPA and one COUNT for enrollments, then two CASE expressions for the performance label and course load. I kept counters for the summary at the end.

F1. This one pulled everything together: %ROWTYPE and IF/ELSIF for Tom's profile, a CASE for the pay grade, a FOR loop over his department for the colleague figures, and TO_CHAR to format the salaries in the report.

G1. One plain SQL query using COUNT with CASE for the high and low earners, and KEEP DENSE_RANK to get the name of the top earner. Its results match my E2 report and the Computer Science row from A1(a).
Challenges
. I kept wanting to write ELSE IF, but PL/SQL uses ELSIF, and the two-word version needs an extra END IF. The WHILE loop in E2 took me a while to understand, because without the second fetch it runs forever. And in D1 I had to think about NULL scores carefully.
What I learned

The main lesson is to check the data before blaming the code. An error can look like a programming mistake when the real cause is what's in the table. I also learned that SELECT INTO needs exactly one row, that NULL is never compared with an equals sign, that the order of the branches in a CASE or IF chain decides which one runs, and that TRUNC and ROUND give different answers for complete years.

Comparing E2 with G1 was interesting. Both give identical results, but the SQL version is about eight lines against roughly fifty for the loop. In practice I would use plain SQL for a summary like this, because it's shorter, easier to read and quicker on large tables. PL/SQL makes more sense when each row needs its own step-by-step logic.
