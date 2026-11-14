-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : Saves an action in the registrar log.
-- Params  : p_action IN registrar_log.action%TYPE,
--           p_student_id IN registrar_log.student_id%TYPE,
--           p_course_id IN registrar_log.course_id%TYPE DEFAULT NULL,
--           p_details IN registrar_log.details%TYPE DEFAULT NULL
-- Returns : N/A
-- Rules   : R8
-- Author  : Nurssah Ufitinema | ID: 29584
-- ===========================================

---Phase 2: Core Procedures
--2.1
create or replace Procedure pr_log_action(
p_action IN registrar_log.action%type,p_student_id IN registrar_log.student_id%type,
p_course_id IN registrar_log.course_id%type DEFAULT NULL,
p_details IN registrar_log.details%type DEFAULT NULL 
)is
begin
insert into REGISTRAR_LOG (log_id,action,student_id,course_id,details)values
(REGISTRAR_LOG_SEQ.nextval,p_action,p_student_id,p_course_id,p_details);
end;
/
----testing for pr_log_action
SELECT log_id, action, student_id, course_id, details
FROM registrar_log
WHERE details = 'Testing pr_log_action';

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : Rounds a score to the nearest 0.5.
-- Params  : p_score IN OUT NUMBER
-- Returns : N/A (updates p_score)
-- Rules   : R5
-- Author  : Nurssah Ufitinema | ID: 29584
-- ===========================================
--2.2
create or replace procedure pr_round_score(p_score IN OUT NUMBER) is 
begin
p_score:=round(p_score*2)/2;
end;
/

set serveroutput on;
declare
    v_score number := 87.3;                         
begin
    dbms_output.put_line('Before: ' || v_score);   
    pr_round_score(v_score);                        
    dbms_output.put_line('After : ' || v_score);    
end;
/
-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : Enrolls a student in a course if the rules allow it.
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_course_id IN courses.course_id%TYPE,
--           p_message OUT VARCHAR2
-- Returns : N/A (gives the result through p_message)
-- Rules   : R1, R2, R3, R4, R8
-- Author  : Nurssah Ufitinema | ID: 29584
-- ===========================================
--2.3
create or replace procedure pr_enroll_student(p_student_id IN students.student_id%type,p_course_id IN courses.course_id%type,p_message OUT
VARCHAR2)is
v_store_check varchar2(40);
v_course_code courses.course_code%type;
begin
v_store_check:=fn_can_enroll(p_student_id,p_course_id);
if v_store_check='OK'then
insert into enrollments(enrollment_id,student_id,course_id,enrollment_date,status)
VALUES(enrollment_seq.nextval,p_student_id,p_course_id,sysdate,'Active');

select course_code into v_course_code from courses where course_id= p_course_id;

pr_log_action('ENROLL',p_student_id ,p_course_id,'Enrolled in '||v_course_code);

p_message:='Enrolled: '||fn_student_name(p_student_id)||' in ' ||v_course_code;

else
pr_log_action('ENROLL_REJECTED',p_student_id,p_course_id,v_store_check);

p_message:='Rejected: '||v_store_check;
end if;
end;
/
-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : Checks, rounds and saves a student's score and grade.
-- Params  : p_enrollment_id IN enrollments.enrollment_id%TYPE,
--           p_score IN enrollments.score%TYPE,
--           p_message OUT VARCHAR2
-- Returns : N/A (gives the result through p_message)
-- Rules   : R5, R6, R8
-- Author  : Nurssah Ufitinema | ID: 29584
-- ===========================================

--2.4
create or replace procedure pr_record_score(p_enrollment_id IN enrollments.enrollment_id%type,
p_score IN enrollments.score%type,p_message OUT
VARCHAR2) is
v_student_id students.student_id%type;
v_course_id courses.course_id%type;
v_score enrollments.score%type;
v_new_score  enrollments.score%type;
v_grade enrollments.grade%type;

begin
BEGIN
SELECT student_id, course_id, score INTO v_student_id, v_course_id, v_score FROM enrollments WHERE enrollment_id = p_enrollment_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
pr_log_action('SCORE_REJECTED', NULL, NULL,'Enrollment ' || p_enrollment_id || ' not found');
p_message := 'Rejected: enrollment not found';
RETURN;
END;
if p_score is null or p_score<0 or p_score>100 then
pr_log_action('SCORE_REJECTED',v_student_id,v_course_id,'Score '||nvl(to_char(p_score),'null')||' is not between 0 and 100');
p_message:='Rejected: score must be between 0 and 100';
else
v_new_score :=p_score;
pr_round_score(v_new_score);
v_grade:=fn_letter_grade(v_new_score);
update enrollments set score=v_new_score,grade=v_grade where enrollments.enrollment_id=p_enrollment_id ;
pr_log_action('SCORE',v_student_id,v_course_id,'Old score: '||nvl(to_char(v_score),'none')||', new score: '||v_new_score);
p_message:='Score saved: '||v_new_score||' ('||v_grade||')';
end if;
end;
/

---===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : Calculates and updates a student's GPA.
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_old_gpa OUT students.gpa%TYPE,
--           p_new_gpa OUT students.gpa%TYPE
-- Returns : N/A (gives the old and new GPA through OUT parameters)
--Rules   : R7, R8
---Author  : Nurssah Ufitinema | ID: 29584
---===========================================
--2.5
create or replace procedure pr_recalculate_gpa( p_student_id IN students.student_id%type,
p_old_gpa OUT students.gpa%type, p_new_gpa OUT students.gpa%type) is
v_average number;
begin
select gpa into p_old_gpa from students where student_id=p_student_id;
v_average := fn_student_average(p_student_id); 
if v_average  is null then 
p_new_gpa:=p_old_gpa;
else
p_new_gpa:=round(least(4.00,v_average/25),2);
 if p_old_gpa is null or p_new_gpa <> p_old_gpa then 
update students set gpa =p_new_gpa where student_id=p_student_id;
pr_log_action('GPA_UPDATE',p_student_id,null,'Old gpa: '||p_old_gpa||', new gpa: '||p_new_gpa);
end if;
end if;
EXCEPTION WHEN NO_DATA_FOUND THEN
p_old_gpa:=null;
p_new_gpa:=null;
end;
/

