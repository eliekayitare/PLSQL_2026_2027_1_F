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


/* B1) Showing
*/
select department,round(avg(salary),2)as average_salary from employees 
group by department
order by average_salary desc;

/*B2) 
*/

select c.course_name,COUNT(e.course_id) as enrollment_count from enrollments e
left join courses c on c.course_id=e.course_id
group by c.course_name
order by enrollment_count desc;

/* B3)
*/

select c.course_name,COUNT(e.course_id) as enrollment_count from enrollments e
left join courses c on c.course_id=e.course_id
group by c.course_name
having count(e.course_id)>5
order by enrollment_count desc;

/*B4) 
*/
select s.first_name||' '||s.last_name as Full_name, round(avg(e.score),1) as average_score 
from enrollments e
inner join students s on s.student_id=e.student_id
group by s.first_name,s.last_name
having count(e.student_id)>=1 and round(avg(e.score),1)is not null
order by average_score desc;

/*B5
*/
select MAX(gpa) as higest_gpa,MIN(gpa) as lowest_gpa,avg(gpa) as average_gpa from students;

COMMIT


/* Section C: Joins */

/*C1)
*/
select s.first_name||' '||s.last_name,c.course_name,e.grade from enrollments e
inner join students s on s.student_id=e.student_id
inner join courses c on c.course_id=e.course_id;

/*C2)
*/
select c.course_name,d.budget from courses c
inner join departments d on d.department_name=c.department;

/*C3) 
*/
select e.first_name||' '||e.last_name as employee_name, 
NVL(m.first_name||' '||m.last_name,'No manager') as manager_name 
from employees e
left join employees m on e.manager_id=m.employee_id;

/*C4)
*/
select s.first_name from students s
left join enrollments e on s.student_id=e.student_id
where e.enrollment_id is null;

/*C5) 
*/
select d.department_name,m.first_name||' '||m.last_name as manager_name,count(e.employee_id) as employee_count
from employees m
inner join departments d on d.manager_id= m.employee_id
inner join employees e on e.department=d.department_name
group by d.department_name,m.first_name,m.last_name;

    















