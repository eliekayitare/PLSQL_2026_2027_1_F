-- ============================================================
-- SCRIPT: 04_batch_and_reports.sql
-- PROJECT: The AUCA Registrar Module
-- AUTHOR: Mark Rwabuneza | ID: 28750
-- PHASE: 3 - Batch Processing and Reports with Cursors
-- ============================================================

set serveroutput on;

-- ============================================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose  : Iterates through active students and updates GPAs
--            for those meeting minimum graded course requirements
-- Params   : p_min_graded IN NUMBER DEFAULT 1
--            p_changed    OUT NUMBER
--            p_unchanged  OUT NUMBER
-- Rules    : R7, R8, R9
-- Author   : Mark Rwabuneza | ID: 28750
-- ============================================================
create or replace procedure pr_recalculate_all_gpas(
    p_min_graded in  number default 1,
    p_changed    out number,
    p_unchanged  out number
) is
    -- Cursor FOR loop over active students with their graded course count
    cursor c_active_students is
        select
            s.student_id,
            count(e.score) as graded_count
        from 
            students s
        left join
            enrollments e on s.student_id = e.student_id and e.score is not null
        where
            s.status = 'Active'
        group by
            s.student_id;

    v_old_gpa students.gpa%type;
    v_new_gpa students.gpa%type;
begin
    p_changed   := 0;
    p_unchanged := 0;

    for r_stud in c_active_students loop
        -- Only process students who meet the threshold
        if r_stud.graded_count >= p_min_graded then
            pr_recalculate_gpa(
                p_student_id => r_stud.student_id,
                p_old_gpa    => v_old_gpa,
                p_new_gpa    => v_new_gpa
            );

            if v_old_gpa is null or v_new_gpa != v_old_gpa then
                p_changed := p_changed + 1;
            else
                p_unchanged := p_unchanged + 1;
            end if;
        end if;
    end loop;
end pr_recalculate_all_gpas;
/

-- ============================================================
-- PROCEDURE: pr_course_report
-- Purpose  : Generates department course rosters with capacity,
--            averages, and grade distributions
-- Params   : p_department IN VARCHAR2 DEFAULT NULL
-- Rules    : R3, R6
-- Author   : Mark Rwabuneza | ID: 28750
-- ============================================================
create or replace procedure pr_course_report(
    p_department IN VARCHAR2 DEFAULT NULL
) is
    -- Outer explicit cursor over courses
    cursor c_courses is
        select 
            course_id,
            course_code,
            course_name,
            instructor,
            department
        from
            courses
        where 
            p_department is null or department = p_department
        order by
            department, course_code;

    -- Inner parameterized cursor over course enrollments
    cursor c_enrollments (p_course_id courses.course_id%type) is
        select 
            score,
            grade
        from 
            enrollments
        where
            course_id = p_course_id;

    v_course c_courses%rowtype;

    -- Per-course metric variables
    v_seats_remaining number;
    v_graded_count    number;
    v_sum_score       number(10, 2);
    v_avg_score       number(5, 2);
    v_cnt_a           number;
    v_cnt_b           number;
    v_cnt_c           number;
    v_cnt_d           number;
    v_cnt_f           number;

    -- Department total counters
    v_dept_courses number := 0;
    v_dept_graded  number := 0;
    v_dept_sum     number(10, 2) := 0;
    v_dept_a       number := 0;
    v_dept_b       number := 0;
    v_dept_c       number := 0;
    v_dept_d       number := 0;
    v_dept_f       number := 0;
begin
    dbms_output.put_line('================================================================================');
    dbms_output.put_line('COURSE REPORT: ' || nvl(p_department, 'ALL DEPARTMENTS'));
    dbms_output.put_line('================================================================================');

    open c_courses;
    loop
        fetch c_courses into v_course;
        exit when c_courses%notfound;

        v_dept_courses := v_dept_courses + 1;

        -- Reset per-course metrics
        v_graded_count := 0;
        v_sum_score    := 0;
        v_cnt_a        := 0;
        v_cnt_b        := 0;
        v_cnt_c        := 0;
        v_cnt_d        := 0;
        v_cnt_f        := 0;

        -- Reuse fn_seats_left helper function
        v_seats_remaining := fn_seats_left(v_course.course_id);

        -- Inner loop through enrollments
        for r_enr in c_enrollments(v_course.course_id) loop
            if r_enr.score is not null then
                v_graded_count := v_graded_count + 1;
                v_sum_score    := v_sum_score + r_enr.score;

                case nvl(r_enr.grade, fn_letter_grade(r_enr.score))
                    when 'A' then v_cnt_a := v_cnt_a + 1;
                    when 'B' then v_cnt_b := v_cnt_b + 1;
                    when 'C' then v_cnt_c := v_cnt_c + 1;
                    when 'D' then v_cnt_d := v_cnt_d + 1;
                    when 'F' then v_cnt_f := v_cnt_f + 1;
                    else null;
                end case;
            end if;
        end loop;

        if v_graded_count > 0 then
            v_avg_score := round(v_sum_score / v_graded_count, 2);
        else
            v_avg_score := null;
        end if;

        -- Accumulate department totals
        v_dept_graded := v_dept_graded + v_graded_count;
        v_dept_sum    := v_dept_sum + v_sum_score;
        v_dept_a      := v_dept_a + v_cnt_a;
        v_dept_b      := v_dept_b + v_cnt_b;
        v_dept_c      := v_dept_c + v_cnt_c;
        v_dept_d      := v_dept_d + v_cnt_d;
        v_dept_f      := v_dept_f + v_cnt_f;

        -- Print course row
        dbms_output.put_line(
            rpad(v_course.course_code, 9) || ' | ' ||
            rpad(substr(v_course.course_name, 1, 24), 24) || ' | ' ||
            rpad(substr(v_course.instructor, 1, 14), 14) || ' | ' ||
            'Seats Left: ' || lpad(to_char(v_seats_remaining), 2) || ' | ' ||
            'Graded: ' || lpad(to_char(v_graded_count), 2) || ' | ' ||
            'Avg: ' || lpad(nvl(to_char(v_avg_score, 'FM990.00'), 'N/A'), 6) || ' | ' ||
            'Grades: ' || v_cnt_a || 'A ' || v_cnt_b || 'B ' || v_cnt_c || 'C ' || v_cnt_d || 'D ' || v_cnt_f || 'F'
        );
    end loop;
    close c_courses;

    -- Print department totals
    dbms_output.put_line('--------------------------------------------------------------------------------');
    if v_dept_courses > 0 then
        dbms_output.put_line(
            'TOTAL: ' || v_dept_courses || ' Courses | Graded Enrollments: ' || v_dept_graded || 
            ' | Overall Avg: ' || 
            case
                when v_dept_graded > 0 then to_char(round(v_dept_sum / v_dept_graded, 2), 'FM990.00')
                else 'N/A'
            end ||
            ' | Distribution: ' || v_dept_a || 'A ' || v_dept_b || 'B ' || v_dept_c || 'C ' || v_dept_d || 'D ' || v_dept_f || 'F'
        );
    else
        dbms_output.put_line('No courses found.');
    end if;
    dbms_output.put_line('================================================================================' || chr(10));
exception
    when others then
        if c_courses%isopen then
            close c_courses;
        end if;
        raise;
end pr_course_report;
/

-- ------------------------------------------------------------
-- Test Invocations for Phase 3
-- ------------------------------------------------------------

-- Test 3.1: pr_recalculate_all_gpas calls
declare
    v_chg number;
    v_unchg number;
begin
    dbms_output.put_line('--- Testing pr_recalculate_all_gpas (Named: p_min_graded => 1) ---');
    pr_recalculate_all_gpas(p_changed => v_chg, p_unchanged => v_unchg);
    dbms_output.put_line('Changed: ' || v_chg || ' | Unchanged: ' || v_unchg);

    dbms_output.put_line(chr(10) || '--- Testing pr_recalculate_all_gpas (Named: p_min_graded => 3) ---');
    pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_chg, p_unchanged => v_unchg);
    dbms_output.put_line('Changed: ' || v_chg || ' | Unchanged: ' || v_unchg);

    -- Roll back so test baseline remains clean for Phase 4
    rollback;
end;
/

-- Test 3.2: pr_course_report calls
begin
    -- 1. Positional notation for 'Computer Science'
    pr_course_report('Computer Science');

    -- 2. Named notation for 'English'
    pr_course_report(p_department => 'English');

    -- 3. Default (no argument) for all departments
    pr_course_report;
end;
/