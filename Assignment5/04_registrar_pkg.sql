/*
  NAMES: SEZERANO Pacific 
  ID: 29732
  PL/SQL ASSIGNMENT5*/
  
  -- PHASE 3:registrar_pkg, Private Routines, State and Initialization
  

SET SERVEROUTPUT ON;

-- PACKAGE SPECIFICATION


create or replace package registrar_pkg is
procedure enroll_student( p_student_id in number, p_course_id in number, p_message out varchar2 );

procedure enroll_student( p_student_id in number,p_course_code in varchar2,p_message out varchar2);
        
procedure record_score( p_enrollment_id in number, p_score in number, p_message out varchar2 );
procedure recalculate_gpa( p_student_id in number, p_old_gpa out number, p_new_gpa out number  );
    
procedure print_session_summary;
procedure reset_session;
end registrar_pkg;
/


-- PACKAGE BODY

create or replace package body registrar_pkg is

-- Session variables
v_students_enrolled number := 0;
v_enrollments_rejected number := 0;
v_scores_saved number := 0;
v_scores_rejected number := 0;
v_gpas_updated number := 0;
v_session_start timestamp with time zone;
v_current_semester courses.semester%type;

-- Private procedure: write registrar log

 procedure log_action( p_action in varchar2, p_student_id in number default null,  p_course_id in number default null, p_details in varchar2 default null ) is
        
begin
insert into registrar_log( log_id, action, student_id, course_id, details )
values(
registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details );
end log_action;

    -- Private function: check enrollment rules


function can_enroll(  p_student_id in number,  p_course_id in number ) return varchar2 is
v_status students.status%type;
v_gpa students.gpa%type;
v_course_code courses.course_code%type;
v_count number;
begin

-- Rule 1: Student must exist
begin
select status, gpa into v_status, v_gpa from students where student_id = p_student_id;
exception
when NO_DATA_FOUND THEN
return 'STUDENT NOT FOUND';
end;

-- Rule 2: Student must be active
if nvl(v_status, 'UNKNOWN') <>
reg_constants_pkg.c_student_active THEN
return 'STUDENT NOT ACTIVE';
end if;

-- Rule 3: Course must exist
begin
select course_code into v_course_code from courses where course_id = p_course_id;
exception
when NO_DATA_FOUND then
return 'COURSE NOT FOUND';
end;

-- Rule 4: Student cannot enroll twice
select count(*) into v_count from enrollments
where student_id = p_student_id
and course_id = p_course_id and status = reg_constants_pkg.c_enrollment_active;

if v_count > 0 then
return'ALREADY ENROLLED';
end if;
  -- Rule 5: Course must have available seats
if reg_util_pkg.seats_left(p_course_id) <= 0 then
return 'COURSE FULL';
end if;

-- Rule 6: 500-level courses require GPA >= 3.0
if substr(v_course_code, -3, 1) = '5'
and nvl(v_gpa, 0) < reg_constants_pkg.c_500_level_min_gpa then
return 'GPA TOO LOW';
end if;

return 'OK';
end can_enroll;

-- Public procedure: enroll by course ID

procedure enroll_student( p_student_id in number, p_course_id in number, p_message out varchar2 ) is
v_result varchar2(100);
v_student_name varchar2(101);
v_course_code courses.course_code%type;
begin
v_result := can_enroll(p_student_id, p_course_id);

if v_result <> 'OK' then
p_message := 'Rejected: ' || v_result;

v_enrollments_rejected := v_enrollments_rejected + 1;

log_action( reg_constants_pkg.c_log_enroll_rejected, p_student_id, p_course_id, v_result);

return;
end if;

select course_code into v_course_code from courses
where course_id = p_course_id;

insert into enrollments(
enrollment_id, student_id, course_id, enrollment_date, grade, score, status)
values(
enrollment_seq.NEXTVAL,p_student_id, p_course_id,
SYSDATE, null, null,
reg_constants_pkg.c_enrollment_active);

v_student_name := reg_util_pkg.student_name(p_student_id);

v_students_enrolled := v_students_enrolled + 1;

log_action( reg_constants_pkg.c_log_enroll, p_student_id, p_course_id,
'Student enrolled successfully'
);

p_message := 'Enrolled: ' || v_student_name ||' in ' || v_course_code ||' (' || v_current_semester || ')';
end enroll_student;

    -- Public procedure: enroll by course code

procedure enroll_student( p_student_id in number, p_course_code in varchar2, p_message out varchar2) is
v_course_id courses.course_id%type;
begin
begin
select course_id into v_course_id from courses
where upper(course_code) = UPPER(p_course_code);

exception
when NO_DATA_FOUND then
p_message := 'Rejected: COURSE NOT FOUND';

v_enrollments_rejected := v_enrollments_rejected + 1;

log_action( reg_constants_pkg.c_log_enroll_rejected, p_student_id, null, 'COURSE NOT FOUND: ' || p_course_code );

return;
end;

        -- Call the course ID version
enroll_student( p_student_id, v_course_id, p_message );

end enroll_student;

    -- Public procedure: record student score

procedure record_score(p_enrollment_id in number, p_score in number, p_message out varchar2) is
    
v_student_id enrollments.student_id%type;
v_course_id enrollments.course_id%type;
v_rounded_score number;
v_grade varchar(2);
v_old_gpa number;
 v_new_gpa number;
begin

begin
select student_id, course_id into v_student_id, v_course_id from enrollments where enrollment_id = p_enrollment_id;
            
exception
when NO_DATA_FOUND then
p_message := 'Rejected: ENROLLMENT NOT FOUND';
v_scores_rejected := v_scores_rejected + 1;

log_action( reg_constants_pkg.c_log_score_rejected,null, null,
'ENROLLMENT NOT FOUND: ' || p_enrollment_id);
                
return;
end;
        
-- Validate score
if p_score is null
or p_score < reg_constants_pkg.c_min_score or p_score > reg_constants_pkg.c_max_score then
p_message := 'Rejected: INVALID SCORE';
v_scores_rejected := v_scores_rejected + 1;
log_action(reg_constants_pkg.c_log_score_rejected,v_student_id,v_course_id,'Invalid score');

return;
end if;

-- Round score and calculate grade
v_rounded_score := reg_util_pkg.round_score(p_score);
v_grade := reg_util_pkg.letter_grade(v_rounded_score);
        
update enrollments set score = v_rounded_score,grade = v_grade
where enrollment_id = p_enrollment_id;
        
 v_scores_saved := v_scores_saved + 1;
        
 log_action( reg_constants_pkg.c_log_score, v_student_id, v_course_id, 'Score saved: ' || v_rounded_score ||' (' || v_grade || ')' );
            
 p_message := 'Score saved: ' || v_rounded_score || ' (' || v_grade || ')';
                     
-- Recalculate GPA after saving a score
 recalculate_gpa( v_student_id, v_old_gpa, v_new_gpa );
end record_score;

-- Public procedure: recalculate student GPA

procedure recalculate_gpa(
p_student_id in number, p_old_gpa out number, p_new_gpa out number) is
 v_average number;
v_count number;
begin

select gpa into p_old_gpa
from students
where student_id = p_student_id;

select count(score), avg(score)
into v_count, v_average
from enrollments
where student_id = p_student_id
and score is not null;

 p_new_gpa := p_old_gpa;
if v_count > 0 then
p_new_gpa := least(
round(v_average /reg_constants_pkg.c_gpa_divisor, 2), reg_constants_pkg.c_gpa_max );
if NVL(p_old_gpa, -1) <> p_new_gpa then
update students
set gpa = p_new_gpa
where student_id = p_student_id;

 v_gpas_updated := v_gpas_updated + 1;
log_action(reg_constants_pkg.c_log_gpa_update, p_student_id,null,'Old GPA: ' || p_old_gpa || ', New GPA: ' || p_new_gpa );
end if;
end if;
exception
when NO_DATA_FOUND then
 p_old_gpa := null;
 p_new_gpa := null;

end recalculate_gpa;

    -- Public procedure: print session summary
procedure print_session_summary is
begin
dbms_output.put_line('REGISTRAR SESSION SUMMARY');
dbms_output.put_line('Session started: ' || v_session_start);
dbms_output.put_line('Students enrolled: ' || v_students_enrolled);
dbms_output.put_line( 'Enrollments rejected: ' || v_enrollments_rejected);
dbms_output.put_line( 'Scores saved: ' || v_scores_saved );
dbms_output.put_line( 'Scores rejected: ' || v_scores_rejected );
dbms_output.put_line( 'GPAs updated: ' || v_gpas_updated
        );
end print_session_summary;
    
    -- Public procedure: reset session counters
procedure reset_session is
begin
 v_students_enrolled := 0;
v_enrollments_rejected := 0;
v_scores_saved := 0;
v_scores_rejected := 0;
v_gpas_updated := 0;

 dbms_output.put_line('Session counters reset.');
end reset_session;

    -- Package initialization section
begin
    v_session_start := SYSTIMESTAMP;

select max (semester)
    into v_current_semester
    from courses;

    dbms_output.put_line(
        'registrar_pkg loaded for ' || v_current_semester
    );

end registrar_pkg;
/
