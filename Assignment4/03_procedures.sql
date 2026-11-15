/* NAME: SEZERANO PACIFIC
   ID: 29732
   PL/SQL ASSIGNMENT 4
   */
   
   --phase2: PROCEDURES
   set serveroutput on;
   set verify off;
   --procedure will insert the value to the REGISTRAR_LOG 
   -- pr_log_action
   
   create or replace procedure pr_log_action (p_action in varchar2, p_student_id in number, p_course_id in number default null,
   p_detail in varchar2 default null) is
   
   begin
   insert into registrar_log (log_id, action, student_id, course_id, details, logged_by, logged_at)
   values (regustrar_log_seq.nextval, p_action, p_student_id, p_course_id, p_detail,
   user, sysdate);
   end;
   /
   
   show errors procedure pr_log_action;
   -- test
begin 
    pr_log_action ( 'enroll', 1010, 103, 'testing registrar log');
    end;
    /
   -- the procedure to round the students score to the nearest 0.5 before it stored
   -- pr_round_score
   
   create or replace procedure pr_round_score (p_score in out number) is
   begin 
   p_score := round (p_score *2)/2;
   end;
   /
   show errors procedure pr_round_score;
   -- test
   declare
   v_score number := 85.3;
   begin
   pr_round_score (v_score);
   dbms_output.put_line ('the rounded score is: '|| v_score);
   end;
   /
   
   -- the procedure which enroll student in course only when the rules in fn_can_enroll function are satisfied
   -- pr_enroll_student
   
   create or replace procedure pr_enroll_student(p_student_id in number, p_course_id in number, p_message out varchar2) is
   
   v_result varchar (100);
   v_student_name varchar (100);
   v_course_code courses.course_code%type;
   
   begin 
-- check the student can enroll

v_result := fn_can_enroll (p_student_id, p_course_id);
if v_result = 'OK' then 
--get the student
v_student_name := fn_student_name (p_student_id);

-- get course code
select course_code into v_course_code from courses where course_id = p_course_id;

-- insert enrollment
insert into enrollments (enrollment_id, student_id, course_id, enrollment_date, status)
values (enrollment_seq.nextval, p_student_id, p_course_id, sysdate, 'Active');

-- log successful enrollment
pr_log_action ( 'enroll', p_student_id, p_course_id, 'student successfully enrolled');

p_message := 'enrolled: '|| v_student_name || 'in  '||v_course_code;

else 
pr_log_action ( 'enroll_rejected', p_student_id, p_course_id, v_result);

p_message := 'rejected: '|| v_result;
end if;
end;
/

show errors procedure pr_enroll_student;

declare
v_message varchar2 (200);
begin 
pr_enroll_student (11, 103, v_message);
dbms_output.put_line (v_message);
end;
/

-- procedure to record a student score and check whether it is valid and also round it to the nearest 0.5 and then assign the correct latter grade
-- pr_record_score

create or replace procedure pr_record_score (p_enrollment_id in number, p_score in number, p_message out varchar2) is
v_score number;
v_grade varchar2 (2);
v_student_id enrollments.student_id%type;
v_course_id enrollments.course_id%type;

begin
-- check the score

if p_score < 0 or p_score > 100 then 
-- get student
begin

select student_id, course_id  into v_student_id, v_course_id from enrollments
where enrollment_id = p_enrollment_id;

pr_log_action ('score_rejected', v_student_id, v_course_id, 'invalid score: '||p_score);

exception 
when no_data_found then 
null;
end;

p_message := 'Rejected: Score must be between 0 and 100';
return;
end if;

-- get enrollment ifo

begin 
select student_id, course_id into v_student_id, v_course_id from enrollments where enrollment_id = p_enrollment_id;
exception
when no_data_found then 
p_message := 'rejected: enrollment not found';
return;
end;

-- round the score
v_score := p_score;
pr_round_score (v_score);
-- calculation
v_grade := fn_letter_grade (v_score);

-- update
update enrollments set score = v_score, grade = v_grade where enrollment_id = p_enrollment_id;
-- lod score
pr_log_action ('score', v_student_id, v_course_id, 'new score:' ||v_score|| ', grade: '|| v_grade);
p_message := 'score record: '|| v_score|| '  grade: '||v_grade;
end;
/
show errors procedure pr_record_score;
-- test

declare
    v_message varchar2 (200);
begin
    pr_record_score(3, 87.3, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);
end;
/


-- procedure to calculate the student gpa using their graded courses
-- pr_recalculate_gpa

create or replace procedure pr_recalculate_gpa ( p_student_id in number, p_old_gpa out number, p_new_gpa out number) is
v_average number;

begin 
-- get student's current gpa

select gpa into p_old_gpa from students where student_id = p_student_id;
--average calculation
v_average := fn_student_average (p_student_id);

if v_average is null then 
p_new_gpa := p_old_gpa;
return;
end if;

-- updating the gpa changed

if nvl(p_old_gpa, 0) <> p_new_gpa then 
update students set gpa = p_new_gpa where student_id = p_student_id;

-- record the gpa change

pr_log_action ('gpa_update', p_student_id, null, 'old gpa: '|| p_old_gpa|| 'new gps: '||p_new_gpa);
end if;
end;
/

-- test

 declare
 v_new number;
 v_old number;
begin
pr_recalculate_gpa (1001, v_old, v_new);
dbms_output.put_line ('the new '||v_new);
 dbms_output.put_line ('the old '||v_old);
 end;
 /
 
 

 
 