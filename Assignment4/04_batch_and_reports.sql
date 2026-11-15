-- ============================================================================

-- SCRIPT: 04_batch_and_reports.sql

-- PROJECT: The AUCA Registrar Module

-- AUTHOR: Cynthia Uwase | ID: 29582

-- PHASE: 3 - Batch Operations & Reports

-- ============================================================================



set serveroutput on;

set pagesize 1000;

set linesize 200;



-- ----------------------------------------------------------------------------

-- Task 3.1: pr_batch_gpa_recalculation

-- ----------------------------------------------------------------------------

create or replace procedure pr_batch_gpa_recalculation (

    p_rows_updated out number

) is

/*

===============================================================================

PROCEDURE: pr_batch_gpa_recalculation

Purpose  : Recalculates GPA for all active/graded students in the system

Params   : p_rows_updated OUT NUMBER

Rules    : R7, R8, R9

Author   : Cynthia Uwase | ID: 29582

===============================================================================

*/

    v_old_gpa students.gpa%type;

    v_new_gpa students.gpa%type;

    v_count   number := 0;

begin

    for r_stud in (select student_id from students) loop

        begin

            pr_recalculate_gpa(r_stud.student_id, v_old_gpa, v_new_gpa);

            if nvl(v_old_gpa, -1) != nvl(v_new_gpa, -1) then

                v_count := v_count + 1;

            end if;

        exception

            when others then

                pr_log_action(

                    'BATCH_GPA_ERROR',

                    r_stud.student_id,

                    null,

                    'Error recalculating GPA: ' || sqlerrm

                );

        end;

    end loop;



    p_rows_updated := v_count;

   

    -- >>> REPLACE 'BATCH_GPA_COMPLETE' WITH 'GPA_UPDATE' HERE <<<

    pr_log_action('GPA_UPDATE', null, null, 'Updated GPAs for ' || v_count || ' students in batch.');

   

end pr_batch_gpa_recalculation;

/



-- ----------------------------------------------------------------------------

-- Task 3.2: pr_print_student_transcript

-- ----------------------------------------------------------------------------

create or replace procedure pr_print_student_transcript (

    p_student_id in students.student_id%type

) is

/*

===============================================================================

PROCEDURE: pr_print_student_transcript

Purpose  : Generates and prints a formatted academic transcript for a student

Params   : p_student_id IN STUDENTS.STUDENT_ID%TYPE

Author   : Cynthia Uwase | ID: 29582

===============================================================================

*/

    v_name       varchar2(100);

    v_email      varchar2(100);

    v_gpa        students.gpa%type;

    v_total_cred number := 0;

begin

    -- Retrieve student info using helper function and table lookup

    v_name  := fn_student_name(p_student_id);

   

    select email, gpa

    into v_email, v_gpa

    from students

    where student_id = p_student_id;



    dbms_output.put_line(rpad('=', 70, '='));

    dbms_output.put_line('                   AUCA OFFICIAL ACADEMIC TRANSCRIPT');

    dbms_output.put_line(rpad('=', 70, '='));

    dbms_output.put_line('Student ID   : ' || p_student_id);

    dbms_output.put_line('Student Name : ' || v_name);

    dbms_output.put_line('Email        : ' || v_email);

    dbms_output.put_line('Cumulative GPA: ' || nvl(to_char(v_gpa, '990.00'), '0.00'));

    dbms_output.put_line(rpad('-', 70, '-'));

    dbms_output.put_line(rpad('Course Code', 15) || rpad('Course Title', 30) || rpad('Credits', 10) || rpad('Grade', 8) || rpad('Score', 8));

    dbms_output.put_line(rpad('-', 70, '-'));

for r_enr in (

        select c.course_code, c.course_name as title, c.credits, e.grade, e.score

        from enrollments e

        join courses c on e.course_id = c.course_id

        where e.student_id = p_student_id

        order by c.course_code

    ) loop

        dbms_output.put_line(

            rpad(r_enr.course_code, 15) ||

            rpad(r_enr.title, 30) ||

            rpad(nvl(to_char(r_enr.credits), '0'), 10) ||

            rpad(nvl(r_enr.grade, '-'), 8) ||

            rpad(nvl(to_char(r_enr.score), '-'), 8)

        );

        if r_enr.grade is not null and r_enr.grade != 'F' then

            v_total_cred := v_total_cred + r_enr.credits;

        end if;

    end loop;

    dbms_output.put_line(rpad('-', 70, '-'));

    dbms_output.put_line('Total Earned Credits: ' || v_total_cred);

    dbms_output.put_line(rpad('=', 70, '='));

exception

    when no_data_found then

        dbms_output.put_line('Error: Student ID ' || p_student_id || ' not found.');

end pr_print_student_transcript;

/



-- ----------------------------------------------------------------------------

-- Task 3.3: pr_print_course_roster

-- ----------------------------------------------------------------------------

create or replace procedure pr_print_course_roster (

    p_course_id in courses.course_id%type

) is

/*

===============================================================================

PROCEDURE: pr_print_course_roster

Purpose  : Prints an enrollment roster for a specific course

Params   : p_course_id IN COURSES.COURSE_ID%TYPE

Author   : Cynthia Uwase | ID: 29582

===============================================================================

*/

    v_code  courses.course_code%type;

    v_title courses.course_name%type;

    v_count number := 0;

begin

    select course_code, course_name

    into v_code, v_title

    from courses

    where course_id = p_course_id;



    dbms_output.put_line(rpad('=', 70, '='));

    dbms_output.put_line('                     AUCA COURSE ENROLLMENT ROSTER');

    dbms_output.put_line(rpad('=', 70, '='));

    dbms_output.put_line('Course Code  : ' || v_code);

    dbms_output.put_line('Course Title : ' || v_title);

    dbms_output.put_line(rpad('-', 70, '-'));

    dbms_output.put_line(rpad('Student ID', 15) || rpad('Student Name', 30) || rpad('Status', 15));

    dbms_output.put_line(rpad('-', 70, '-'));



    for r_rost in (

        select s.student_id, (s.first_name || ' ' || s.last_name) as full_name, e.status

        from enrollments e

        join students s on e.student_id = s.student_id

        where e.course_id = p_course_id

        order by s.student_id

    ) loop

        dbms_output.put_line(

            rpad(to_char(r_rost.student_id), 15) ||

            rpad(r_rost.full_name, 30) ||

            rpad(r_rost.status, 15)

        );

        v_count := v_count + 1;

    end loop;



    dbms_output.put_line(rpad('-', 70, '-'));

    dbms_output.put_line('Total Enrolled Students: ' || v_count);

    dbms_output.put_line(rpad('=', 70, '='));



exception

    when no_data_found then

        dbms_output.put_line('Error: Course ID ' || p_course_id || ' not found.');

end pr_print_course_roster;

/
-- ----------------------------------------------------------------------------
-- Task 3.4: pr_course_report
-- ----------------------------------------------------------------------------
create or replace procedure pr_course_report (
    p_department in courses.department%type default null
) is
/*
===============================================================================
PROCEDURE: pr_course_report
Purpose  : Prints a summary report of courses filtered by department (or all if null)
Params   : p_department IN COURSES.DEPARTMENT%TYPE DEFAULT NULL
Author   : Cynthia Uwase | ID: 29582
===============================================================================
*/
    v_count number := 0;
begin
    dbms_output.put_line(rpad('=', 80, '='));
    dbms_output.put_line('                       AUCA COURSE DEPARTMENT REPORT');
    dbms_output.put_line(rpad('=', 80, '='));
    dbms_output.put_line('Department Filter : ' || nvl(p_department, 'ALL DEPARTMENTS'));
    dbms_output.put_line(rpad('-', 80, '-'));
    dbms_output.put_line(
        rpad('Course Code', 15) || 
        rpad('Course Title', 30) || 
        rpad('Department', 15) || 
        rpad('Credits', 10) || 
        rpad('Capacity', 10)
    );
    dbms_output.put_line(rpad('-', 80, '-'));

    for r_crs in (
        select course_code, course_name, department, credits, capacity
        from courses
        where (p_department is null or department = p_department)
        order by department, course_code
    ) loop
        dbms_output.put_line(
            rpad(r_crs.course_code, 15) || 
            rpad(r_crs.course_name, 30) || 
            rpad(nvl(r_crs.department, 'N/A'), 15) || 
            rpad(to_char(r_crs.credits), 10) || 
            rpad(to_char(r_crs.capacity), 10)
        );
        v_count := v_count + 1;
    end loop;

    dbms_output.put_line(rpad('-', 80, '-'));
    dbms_output.put_line('Total Courses Listed: ' || v_count);
    dbms_output.put_line(rpad('=', 80, '='));
end pr_course_report;
/

