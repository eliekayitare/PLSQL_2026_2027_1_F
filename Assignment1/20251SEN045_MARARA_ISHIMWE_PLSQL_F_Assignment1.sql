/* SECTION A : Filtering,Sorting and Expressions */

/* A1) Showing columns (firstname,lastname and email) of students with a GPA >=3.5 and 
ordering in descending order from higher to lower */

SELECT first_name,last_name,email FROM students
where gpa>=3.5
order by gpa desc;

/* A2) Showing course_name, course_code,instructor for all courses in department of computer science that carry 4 credits*/

select course_code,course_name,instructor from courses
where department IN ('Computer Science') and credits=4;

/* A3) Making a reporting using CASE showing students'name, column showing their academic classificaiton 
based on their gpas i.e student with gpa>=3.7 is in "Honors",3.0=<gpa>=3.69 is in "good",gpa<3.0 is in "probation"*/

select first_name||' '||last_name as Student_name,
case
when gpa>=3.7 then 'Honors'
when gpa>=3.0 and gpa<=3.69 then 'Good'
when gpa<3.0 then 'Probation'
end as classification
from students;

/*A4) showing name,enrollment_date for students whose email domain is 'email.com' 
and enrolled on or after 2024-01-01 and sorting from early to later dates #USE Enrollment_date from students table# */

select first_name,enrollment_date from students
where email Like '%email.com' and enrollment_date>= DATE' 2024-01-01';\

COMMIT

/* Section B: Aggregation and Grouping */


/* B1) Showing department_name and the average_salary rounded to 2 decimal places of all employees in each department 
and sorting them in descending order from department with high average salary to a daepartment with a low average salary
*/

select department,round(avg(salary),2)as average_salary from employees 
group by department
order by average_salary desc;

/*B2) Showing course_name and number of student enrolled(enrollment_count) in that course including courses with zero enrollments 
ordering enrollment_count in descending
*/

select c.course_name,COUNT(e.course_id) as enrollment_count from enrollments e
left join courses c on c.course_id=e.course_id
group by c.course_name
order by enrollment_count desc;

/* B3) Showing courses with enrollments > 5
*/

select c.course_name,COUNT(e.course_id) as enrollment_count from enrollments e
left join courses c on c.course_id=e.course_id
group by c.course_name
having count(e.course_id)>5
order by enrollment_count desc;

/*B4) Showing full_name and average scores rounded to 1 decimal place of students across all enrollments 
including students with atlest 1 enrollment and with a non-null score 
*/

select s.first_name||' '||s.last_name as Full_name, round(avg(e.score),1) as average_score 
from enrollments e
inner join students s on s.student_id=e.student_id
group by s.first_name,s.last_name
having count(e.student_id)>=1 and round(avg(e.score),1)is not null
order by average_score desc;

/*B5 Showing the highest, lowest and average gpa of all students    
*/

select MAX(gpa) as higest_gpa,
MIN(gpa) as lowest_gpa,
avg(gpa) as average_gpa from students;

/* Section C: Joins */

/*C1) Using inner join to join tables in order to show student full name,course_name 
and grades across all tables (students,courses,enrollments)
*/

select s.first_name||' '||s.last_name,c.course_name,e.grade from enrollments e
inner join students s on s.student_id=e.student_id
inner join courses c on c.course_id=e.course_id;

/*C2) Using left-join to show all courses and their department budget that offers it and including courses with no matching department budget 
*/

select c.course_name,d.budget from courses c
left join departments d on d.department_name=c.department;

/*C3) Self-joining employees table to show employees and their respective managers 
and for employees with no manager displaying "No manager" 
*/

select e.first_name||' '||e.last_name as employee_name, 
NVL(m.first_name||' '||m.last_name,'No manager') as manager_name 
from employees e
left join employees m on e.manager_id=m.employee_id;

/*C4) Using left-join for showing students with no enrollments 
*/

select s.first_name from students s
left join enrollments e on s.student_id=e.student_id
where e.enrollment_id is null;

/*C5) Using inner join to show each department with its manager and the number of employees in that department
*/

select d.department_name,m.first_name||' '||m.last_name as manager_name,count(e.employee_id) as employee_count
from employees m
inner join departments d on d.manager_id= m.employee_id
inner join employees e on e.department=d.department_name
group by d.department_name,m.first_name,m.last_name;


/* Section D: Subqueries */


/* D1) Showing students enrolled in PLSQL with a course_code=CS202*/


select first_name || ' ' || last_name as full_name
from students
where student_id in (select student_id
from enrollments
where course_id = (select course_id
from courses
where course_code = 'CS202'));

/* D2) Showing every course whose average enrollment score is above the overall average score across all enrollments.*/

select c.course_name
FROM courses c
where(select avg(e.score)
    from enrollments e
    where e.course_id = c.course_id
)> (select avg(score)
    from enrollments
);

/* D3) Using a correlated subquery, showing the employees with the highest salary in their own departments 
i.e(the employee's salary equals the max salary among employees in the same department)*/

select e.first_name||' '||e.last_name as employee_name, e.salary, e.department 
from employees e
where e.salary=
(select MAX(e2.salary) 
from employees e2
where e2.department=e.department);

/* D4) Using a subquery and IN we are showing courses that have never had a single enrollment. */

select course_name from courses
where course_id NOT IN(select course_id from enrollments
);


/* Section E: Data Definition & Manipulation */

/* E1) Altering the students table by adding a column of advisor_id that references the employee_id in employees table */

alter table students add advisor_id number references employees(employee_id);

/* E2) Updating salaries of employees in the engineering department by increasing salaries by 5% */

update employees set salary=1.05*salary where department='Engineering'; 

/* E3) Deleting all enrollments with status='Active' and grade 'C' and score>73 */

/* Confirmation of record going to be affected */
select status,grade,score from enrollments
where status='Active' and grade='C' and score>73;

/* Deletion query */
delete from enrollments
where status='Active' and grade='C' and score>73;

            /* Proof that the records were deleted we re-write the confirmation query */
            select status,grade,score from enrollments
where status='Active' and grade='C' and score>73;



/*E4) Creating a view(report) that shows the full name, GPA, 
and enrollment date of every student with a GPA of 3.7 or above, ordered by GPA descending */

create view Honor_roll as 
select first_name||' '||last_name as Student_full_name,gpa,enrollment_date
from students
where gpa>=3.7
order by gpa desc;

      /* Checking if the view displays the required report */
      select * from honor_roll;
      

/* Section F: Bonus */

/* F1) Ranking students by GPA within their own enrollment cohort 
we have to show student_name(first_name+last_name),enrollment_date,gpa and rank*/

select first_name||' '||last_name as student_name,enrollment_date,gpa,
rank()over(partition by enrollment_date order by gpa desc)as rank 
from students;


    















