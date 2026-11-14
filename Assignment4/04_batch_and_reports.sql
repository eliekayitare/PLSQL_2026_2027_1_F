
set serveroutput on;
-- ===========================================
-- procedure: pr_recalculate_all_gpas
-- purpose  : recalculates the gpa of every active student who has at
--            least p_min_graded graded courses, and counts the results
-- params   : p_min_graded in  number default 1
--            p_changed    out number
--            p_unchanged  out number
-- rules    : r1 (active students only), r7 (through pr_recalculate_gpa),
--            r8, r9
-- author   : Umulisa Rugira Cynthia | id: 29581
-- ===========================================
create or replace procedure pr_recalculate_all_gpas (
    p_min_graded in  number default 1,
    p_changed    out number,
    p_unchanged  out number
)
is
    c_active_status constant students.status%type := 'Active';

    v_old_gpa students.gpa%type;
    v_new_gpa students.gpa%type;
begin
    p_changed   := 0;
    p_unchanged := 0;

    for r_student in (select s.student_id,
                             (select count(e.score)
                              from   enrollments e
                              where  e.student_id = s.student_id) as graded_courses
                      from   students s
                      where  s.status = c_active_status
                      order by s.student_id)
    loop
        if r_student.graded_courses >= p_min_graded then
            pr_recalculate_gpa(r_student.student_id, v_old_gpa, v_new_gpa);

            if (v_old_gpa is null and v_new_gpa is null)
               or v_old_gpa = v_new_gpa then
                p_unchanged := p_unchanged + 1;
            else
                p_changed := p_changed + 1;
            end if;
        end if;
    end loop;
end pr_recalculate_all_gpas;
/

-- ============================================================================
-- PROCEDURE: pr_course_report
-- Purpose  : Prints course enrollment details using explicit outer cursor
--            and parameterized inner cursor
-- Params   : p_department IN courses.department%TYPE DEFAULT NULL
-- Rules    : R3, R9
-- Author   : Umulisa Rugira Cynthia | id: 29581
-- ============================================================================

create or replace procedure pr_course_report (
    p_department in courses.department%type default null
) is
    -- explicit outer cursor over courses
    cursor cur_courses is
        select course_id, course_code, course_name, instructor
          from courses
         where p_department is null or department = p_department;

    -- explicit inner cursor with parameter over enrollments
    cursor cur_enrollments (cp_course_id courses.course_id%type) is
        select grade, score 
          from enrollments
         where course_id = cp_course_id;
    
    r_course       cur_courses%rowtype;
    v_seats        number;
    v_graded       number;
    v_total_score  number;
    v_a            number;
    v_b            number;
    v_c            number;
    v_d            number;
    v_f            number;

    -- department total accumulating variables
    v_dept_courses number := 0;
    v_dept_graded  number := 0;
    v_dept_score   number := 0;
begin
    dbms_output.put_line('course report: ' || nvl(p_department, 'all departments'));
    dbms_output.put_line('------------------------------------------------------------');

    open cur_courses;
    loop 
        fetch cur_courses into r_course;
        exit when cur_courses%notfound;

        v_dept_courses := v_dept_courses + 1;
        v_seats        := fn_seats_left(r_course.course_id);
        v_graded       := 0;
        v_total_score  := 0;
        v_a            := 0;
        v_b            := 0;
        v_c            := 0;
        v_d            := 0;
        v_f            := 0;

        for r_enr in cur_enrollments(r_course.course_id) loop
            if r_enr.score is not null then 
                v_graded      := v_graded + 1;
                v_total_score := v_total_score + r_enr.score;

                case r_enr.grade
                    when 'a' then v_a := v_a + 1;
                    when 'b' then v_b := v_b + 1;
                    when 'c' then v_c := v_c + 1;
                    when 'd' then v_d := v_d + 1;
                    when 'f' then v_f := v_f + 1;
                    else null;

                end case;
            end if;
        end loop;
        -- Accumulate into department report totals
        v_dept_graded := v_dept_graded + v_graded;
        v_dept_score  := v_dept_score + v_total_score;

                dbms_output.put_line('course: ' || r_course.course_code || ' - ' || r_course.course_name);
        dbms_output.put_line('instructor: ' || r_course.instructor || ' | seats left: ' || v_seats);

        if v_graded > 0 then
            dbms_output.put_line('graded: ' || v_graded || 
                                 ' | average: ' || round(v_total_score / v_graded, 1) ||
                                 ' | [a:' || v_a || ' b:' || v_b || ' c:' || v_c || ' d:' || v_d || ' f:' || v_f || ']');
        else
            dbms_output.put_line('graded: 0 | average: n/a | [a:0 b:0 c:0 d:0 f:0]');
        end if;
        dbms_output.put_line('------------------------------------------------------------');
    end loop;
    close cur_courses;

    -- department total line
    dbms_output.put_line('department total:');
    dbms_output.put_line('  total courses processed: ' || v_dept_courses);
    dbms_output.put_line('  total graded enrollments: ' || v_dept_graded);
    if v_dept_graded > 0 then
        dbms_output.put_line('  department average score: ' || round(v_dept_score / v_dept_graded, 1));
    else
        dbms_output.put_line('  department average score: n/a');
    end if;
    dbms_output.put_line('------------------------------------------------------------');
end pr_course_report;
/

-- ---------------------------------------------------------------------
-- phase 3 tests
-- ---------------------------------------------------------------------

-- test 3.1: pr_recalculate_all_gpas is called twice default and named notation.
-- both calls start from the same data and nothing is saved 
-- because of the rollbackafter each call

declare
    v_changed   number;
    v_unchanged number;
begin
    -- call 1: default p_min_graded 
    pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
    dbms_output.put_line('default (min 1 graded): changed = ' || v_changed
                         || ', unchanged = ' || v_unchanged);
    rollback;

    -- call 2: named notation,
    pr_recalculate_all_gpas(p_min_graded => 3,
                            p_changed    => v_changed,
                            p_unchanged  => v_unchanged);
    dbms_output.put_line('min 3 graded          : changed = ' || v_changed 
                         || ', unchanged = ' || v_unchanged);
    rollback;
end;
/

-- test 3.2

declare
    v_c number;
    v_u number;
begin
    -- call with default parameter
    pr_recalculate_all_gpas(p_changed => v_c, p_unchanged => v_u);
    dbms_output.put_line('default (min 1): changed=' || v_c || ', unchanged=' || v_u);
    rollback;

    -- call with named notation
    pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_c, p_unchanged => v_u);
    dbms_output.put_line('named (min 3): changed=' || v_c || ', unchanged=' || v_u);
    rollback;

    -- reports
    pr_course_report('computer science');
    pr_course_report(p_department => 'english');
    pr_course_report();
end;
/
