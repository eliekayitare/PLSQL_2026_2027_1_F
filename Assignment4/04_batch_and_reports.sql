-- =====================================================================
-- 04_batch_and_reports.sql  --  PHASE 3: Batch processing and reports
-- Run order: after 01, 02 and 03.
-- =====================================================================

set serveroutput on;
rollback;

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of every Active student who has at
--           least p_min_graded graded courses, and counts how many
--           GPAs changed and how many stayed the same
-- Params  : p_min_graded IN  NUMBER  (default 1)
--           p_changed    OUT NUMBER  (GPAs that changed)
--           p_unchanged  OUT NUMBER  (GPAs that stayed the same)
-- Rules   : R7 and R8 (applied by pr_recalculate_gpa), R9 (no COMMIT)
-- Author  : Mpano Benjamin | ID: 20251SEN283
-- ===========================================

create or replace procedure pr_recalculate_all_gpas (
    p_min_graded in number default 1,
    p_changed out number,
    p_unchanged out number
) as 
    v_old_gpa students.gpa%type;
    v_new_gpa students.gpa%type;
begin
    p_changed :=0;
    p_unchanged := 0;

    for r in (
        select s.student_id,
            (select count(*) from enrollments e where e.student_id = s.student_id and e.score is not null ) as graded_count
        from students s
        where s.status = 'Active'
        order by s.student_id
    ) loop
        if r.graded_count >= p_min_graded then  
            pr_recalculate_gpa(r.student_id, v_old_gpa, v_new_gpa);

            if(v_old_gpa is null and v_new_gpa is null)
                or v_old_gpa = v_new_gpa then
                    p_unchanged := p_unchanged +1;
            else 
                p_changed := p_changed + 1;
            end if;
        end if;
    end loop;
end pr_recalculate_all_gpas;
/


-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : prints a report of the courses of one department (or of
--           all departments): instructor, seats left, number graded,
--           average score and grade distribution, then a total line
-- Params  : p_department IN VARCHAR2 (default NULL = all departments)
-- Rules   : R3 (seats, via fn_seats_left), R6 (grades, via
--           fn_letter_grade), R9 (no COMMIT, no DML)
-- Author  : Mpano Benjamin | ID: 20251SEN283
-- ===========================================

create or replace procedure pr_course_report (
    p_department in varchar2 default null
) as 
    cursor c_courses is 
        select course_id, course_code, course_name, instructor
        from COURSES
        where p_department is null
            or department = p_department
        order by course_code;
    cursor c_enrollments (p_course_id in number) is
        select score
        from ENROLLMENTS
        where COURSE_ID = p_course_id;


    v_course c_courses%rowtype;
    v_score enrollments.score%type;
    --  pr course
    v_enrolled   number;
    v_graded     number;
    v_sum        number;
    v_a          number;
    v_b          number;
    v_c          number;
    v_d          number;
    v_f          number;
    v_seats      number;
    v_avg_txt    varchar2(10);

    -- totals
    v_t_courses  number := 0;
    v_t_enrolled number := 0;
    v_t_graded   number := 0;
    v_t_sum      number := 0;

begin
    dbms_output.put_line('=== COURSE REPORT: '
        || nvl(p_department, 'All departments') || ' ===');

    open c_courses;
    loop
        fetch c_courses into v_course;
        exit when c_courses%notfound;
    v_enrolled := 0;
    v_graded := 0;
    v_sum := 0;
    v_a := 0;
    v_b := 0; 
    v_c := 0; 
    v_d := 0; 
    v_f := 0;

    open c_enrollments(v_course.course_id);
    loop
        fetch c_enrollments into v_score;
        exit when c_enrollments%notfound;

        v_enrolled := v_enrolled + 1;

        if v_score is not null then
            v_graded := v_graded + 1;
            v_sum := v_sum + v_score;

            case fn_letter_grade(v_score)
                        when 'A' then v_a := v_a + 1;
                        when 'B' then v_b := v_b + 1;
                        when 'C' then v_c := v_c + 1;
                        when 'D' then v_d := v_d + 1;
                        else          v_f := v_f + 1;
            end case;
        end if;
    end loop;
    close c_enrollments;

    v_seats := FN_SEATS_LEFT(v_course.course_id);

    if v_graded > 0 then 
        v_avg_txt := to_char(round(v_sum / v_graded, 2), 'FM990.00');
    else
        v_avg_txt := 'n/a';
    end if;

    dbms_output.put_line(rpad(v_course.course_code, 8) || v_course.course_name);
        dbms_output.put_line('    Instructor : ' || nvl(v_course.instructor, '(none)'));
        dbms_output.put_line('    Seats left : ' || v_seats);
        dbms_output.put_line('    Graded     : ' || v_graded || ' of ' || v_enrolled);
        dbms_output.put_line('    Average    : ' || v_avg_txt);
        dbms_output.put_line('    Grades     : A=' || v_a || '  B=' || v_b
                             || '  C=' || v_c || '  D=' || v_d || '  F=' || v_f);

        v_t_courses  := v_t_courses + 1;
        v_t_enrolled := v_t_enrolled + v_enrolled;
        v_t_graded   := v_t_graded + v_graded;
        v_t_sum      := v_t_sum + v_sum;
    end loop;

    close c_courses;

    if v_t_courses = 0 then
        dbms_output.put_line('No courses found for department: ' || p_department);
    else
        dbms_output.put_line('TOTAL (' || nvl(p_department, 'All departments') || '): '
            || v_t_courses || ' course(s), '
            || v_t_enrolled || ' enrollment(s), '
            || v_t_graded || ' graded, average '
            || case when v_t_graded > 0
                    then to_char(round(v_t_sum / v_t_graded, 2), 'FM990.00')
                    else 'n/a' end);
    end if;
exception
    when others then
        if c_enrollments%isopen then close c_enrollments; end if;
        if c_courses%isopen     then close c_courses;     end if;
        raise;



end pr_course_report;
/


declare
    v_changed   number;
    v_unchanged number;
    v_logged    number;
begin
    pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
    select count(*) into v_logged from registrar_log where action = 'GPA_UPDATE';
    dbms_output.put_line('Run 1 (default)      changed=' || v_changed
        || ' unchanged=' || v_unchanged || ' GPA_UPDATE log rows=' || v_logged);

    -- same call again, without a rollback: nothing is left to change
    pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
    dbms_output.put_line('Run 2 (again)        changed=' || v_changed
        || ' unchanged=' || v_unchanged);
end;
/
rollback;

-- (b) named notation, at least 3 graded courses
declare
    v_changed   number;
    v_unchanged number;
    v_logged    number;
begin
    pr_recalculate_all_gpas(p_min_graded => 3,
                            p_changed    => v_changed,
                            p_unchanged  => v_unchanged);
    select count(*) into v_logged from registrar_log where action = 'GPA_UPDATE';
    dbms_output.put_line('Run 3 (min_graded=3) changed=' || v_changed
        || ' unchanged=' || v_unchanged || ' GPA_UPDATE log rows=' || v_logged);
end;
/
rollback;

-- ===========================================
-- TEST 3.2: pr_course_report
-- ===========================================
begin pr_course_report('Computer Science'); end;          -- positional
/
begin pr_course_report(p_department => 'English'); end;   -- named
/
begin pr_course_report; end;                              -- all departments
/
begin pr_course_report('Law'); end;                       -- no such department
/

rollback;
select count(*) as enrollments_now from enrollments;
select count(*) as log_rows_now from REGISTRAR_LOG;

