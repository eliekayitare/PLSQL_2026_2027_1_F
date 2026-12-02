
-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition and student/course reports
-- Public : tuition_for_student, tuition_for_credits,
--          student_transcript, course_report
-- Author : Nurssah Ufitinema | ID: 29584
-- ===========================================

-- Phase 4: report_pkg, Reports and Tuition

-- 4.1. Tuition functions

create or replace package report_pkg as

    function tuition_for_student(p_student_id number) return number;
    function tuition_for_credits(p_credits number) return number;
    procedure student_transcript(p_student_id number);
    procedure course_report(p_department varchar2 default null);

end report_pkg;
/

-- ===========================================
-- PACKAGE BODY : report_pkg
-- Purpose : implement tuition and reports
-- ===========================================

create or replace package body report_pkg as

    -- Calculate tuition from the number of credits
    function tuition_for_credits(p_credits number) return number is
    begin
        return p_credits * reg_constants_pkg.c_tuition_per_credit;
    end tuition_for_credits;

    -- Calculate tuition for one student
    function tuition_for_student(p_student_id number) return number is
        v_credits number;
    begin
        select nvl(sum(c.credits), 0)
        into v_credits
        from students s
        join enrollments e on s.student_id = e.student_id
        join courses c on e.course_id = c.course_id
        where s.student_id = p_student_id
        and s.status = reg_constants_pkg.c_active_status
        and e.status = reg_constants_pkg.c_active_status;

        return tuition_for_credits(v_credits);
    end tuition_for_student;

    -- ===========================================
    -- 4.2. Student transcript
    -- ===========================================

    procedure student_transcript(p_student_id number) is
        v_name varchar2(100);
        v_gpa number;
        v_total_credits number := 0;
    begin
        select first_name || ' ' || last_name, gpa
        into v_name, v_gpa
        from students
        where student_id = p_student_id;

        dbms_output.put_line('================================');
        dbms_output.put_line('STUDENT TRANSCRIPT');
        dbms_output.put_line('Student: ' || v_name);
        dbms_output.put_line('Student ID: ' || p_student_id);
        dbms_output.put_line('================================');

        -- Display one line for each active course
        for r in (
            select c.course_code, c.course_name, c.credits,
                   e.score, e.grade
            from enrollments e
            join courses c on e.course_id = c.course_id
            where e.student_id = p_student_id
            and e.status = reg_constants_pkg.c_active_status
            order by c.course_code
        ) loop
            dbms_output.put_line(
                r.course_code || ' - ' || r.course_name ||
                ' | Credits: ' || r.credits ||
                ' | Score: ' || nvl(to_char(r.score), 'Not graded') ||
                ' | Grade: ' || nvl(r.grade, 'Not graded')
            );

            v_total_credits := v_total_credits + r.credits;
        end loop;

        dbms_output.put_line('--------------------------------');
        dbms_output.put_line('GPA: ' || nvl(to_char(v_gpa), 'Not available'));
        dbms_output.put_line('Total Credits: ' || v_total_credits);
        dbms_output.put_line('Tuition: ' ||
            reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
        dbms_output.put_line('================================');

    exception
        when no_data_found then
            dbms_output.put_line('Student not found: ' || p_student_id);
    end student_transcript;

    -- ===========================================
    -- 4.3. Course report
    -- ===========================================

    procedure course_report(p_department varchar2 default null) is

        -- Get courses for the selected department
        cursor c_courses is
            select course_id, course_code, course_name,
                   credits, department
            from courses
            where p_department is null
               or upper(department) = upper(p_department)
            order by course_code;

        -- Get all enrollments for one course
        cursor c_enrollments(p_course_id number) is
            select score
            from enrollments
            where course_id = p_course_id;

        v_course c_courses%rowtype;
        v_seats_left number;
        v_a number;
        v_b number;
        v_c number;
        v_d number;
        v_f number;
        v_ungraded number;
        v_course_count number := 0;

    begin
        dbms_output.put_line('================================');
        dbms_output.put_line('COURSE REPORT');
        dbms_output.put_line('Department: ' ||
            nvl(p_department, 'All Departments'));
        dbms_output.put_line('================================');

        -- Open the course cursor
        open c_courses;

        loop
            fetch c_courses into v_course;
            exit when c_courses%notfound;

            v_course_count := v_course_count + 1;

            -- Reset grade counters for each course
            v_a := 0;
            v_b := 0;
            v_c := 0;
            v_d := 0;
            v_f := 0;
            v_ungraded := 0;

            v_seats_left := reg_util_pkg.seats_left(v_course.course_id);

            dbms_output.put_line('Course: ' ||
                v_course.course_code || ' - ' || v_course.course_name);
            dbms_output.put_line('Credits: ' || v_course.credits);
            dbms_output.put_line('Seats Left: ' || v_seats_left);

            -- Count grades for this course
            for r in c_enrollments(v_course.course_id) loop

                if r.score is null then
                    v_ungraded := v_ungraded + 1;
                else
                    case reg_util_pkg.letter_grade(r.score)
                        when 'A' then v_a := v_a + 1;
                        when 'B' then v_b := v_b + 1;
                        when 'C' then v_c := v_c + 1;
                        when 'D' then v_d := v_d + 1;
                        when 'F' then v_f := v_f + 1;
                    end case;
                end if;

            end loop;

            dbms_output.put_line('Grade Distribution:');
            dbms_output.put_line('A: ' || v_a);
            dbms_output.put_line('B: ' || v_b);
            dbms_output.put_line('C: ' || v_c);
            dbms_output.put_line('D: ' || v_d);
            dbms_output.put_line('F: ' || v_f);
            dbms_output.put_line('Ungraded: ' || v_ungraded);
            dbms_output.put_line('-------------------------------');

        end loop;

        -- Close the course cursor
        close c_courses;

        if v_course_count = 0 then
            dbms_output.put_line('No courses found.');
        end if;

        dbms_output.put_line('Total Courses: ' || v_course_count);
        dbms_output.put_line('================================');

    end course_report;

end report_pkg;
/

-- ===========================================
-- TEST 4.1: Tuition functions
-- ===========================================

select s.student_id,
       s.first_name || ' ' || s.last_name as student_name,
       report_pkg.tuition_for_student(s.student_id) as tuition
from students s
where s.student_id between 1001 and 1010
order by s.student_id;

-- ===========================================
-- TEST 4.2: Student transcript
-- ===========================================

set serveroutput on;

begin
    report_pkg.student_transcript(1001);
end;
/

-- ===========================================
-- TEST 4.3: Course report
-- ===========================================

begin
    report_pkg.course_report;
end;
/

-- Computer Science report
begin
    report_pkg.course_report('Computer Science');
end;
/


-- ===========================================
-- TEST 4.1: Tuition functions
-- ===========================================

SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       report_pkg.tuition_for_student(s.student_id) AS tuition
FROM students s
WHERE s.student_id BETWEEN 1001 AND 1010
ORDER BY s.student_id;

-- ===========================================
-- TEST 4.2: Student Transcript
-- Purpose: Display a student's transcript.
-- ===========================================

set serveroutput on;

begin
    report_pkg.student_transcript(1001);
end;
/

-- ===========================================
-- TEST 4.3: Course Report
-- Purpose: Display reports for all courses.
-- ===========================================

set serveroutput on;

begin
    report_pkg.course_report;
end;
/


-- ===========================================
-- TEST 4.3: Computer Science Course Report
-- Purpose: Display courses in Computer Science.
-- ===========================================

begin
    report_pkg.course_report('Computer Science');
end;
/


-- ===========================================
-- TEST 4.3: Verify Computer Science Grades
-- Purpose: Compare grades using the package function.
-- ===========================================

SELECT c.course_code,
       COUNT(CASE WHEN reg_util_pkg.letter_grade(e.score) = 'A' THEN 1 END) AS grade_a,
       COUNT(CASE WHEN reg_util_pkg.letter_grade(e.score) = 'B' THEN 1 END) AS grade_b,
       COUNT(CASE WHEN reg_util_pkg.letter_grade(e.score) = 'C' THEN 1 END) AS grade_c,
       COUNT(CASE WHEN reg_util_pkg.letter_grade(e.score) = 'D' THEN 1 END) AS grade_d,
       COUNT(CASE WHEN reg_util_pkg.letter_grade(e.score) = 'F' THEN 1 END) AS grade_f,
       COUNT(CASE WHEN e.score IS NULL THEN 1 END) AS ungraded
FROM courses c
JOIN enrollments e ON c.course_id = e.course_id
WHERE c.department = 'Computer Science'
  AND e.status = 'Active'
GROUP BY c.course_code
ORDER BY c.course_code;