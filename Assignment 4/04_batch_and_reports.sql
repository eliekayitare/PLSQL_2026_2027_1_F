set serveroutput on

-- ===========================================
-- procedure: pr_recalculate_all_gpas
-- purpose  : recalculates gpa for every active student with enough graded courses
-- params   : p_min_graded in number  default 1, p_changed    out number, p_unchanged  out number
-- rules    : r7, r8, r9 (through pr_recalculate_gpa)
-- author   : HIRWA KAYIHURA Kevin | id: 29019
-- ===========================================
create or replace procedure pr_recalculate_all_gpas(p_min_graded in number default 1, p_changed out number,
    p_unchanged out number) is
        v_old_gpa students.gpa%type;
        v_new_gpa students.gpa%type;

        begin
            p_changed   := 0;
            p_unchanged := 0;

            for stu in (select  students.student_id, (select count(enrollments.score) from enrollments where
                                enrollments.student_id = students.student_id) as graded_courses from students where students.status = 'Active' 
                                order by students.student_id) loop
                if stu.graded_courses >= p_min_graded then
                    pr_recalculate_gpa(stu.student_id, v_old_gpa, v_new_gpa);

                    if(v_old_gpa is null and v_new_gpa is null) or v_old_gpa = v_new_gpa then
                        p_unchanged:= p_unchanged + 1;
                    else
                        p_changed:= p_changed + 1;
                    end if;
                end if;
            end loop;
        end;
        /


-- ===========================================
-- procedure: pr_course_report
-- purpose  : prints a grade and enrollment report for courses in a department
-- params   : p_department in courses.department%type  default null (null = all departments)
-- rules    : r6 (through fn_letter_grade), r3 (through fn_seats_left)
-- author   : HIRWA KAYIHURA Kevin | id: 29019
-- ===========================================
create or replace procedure pr_course_report (
    p_department in courses.department%type default null) is

    cursor c_courses is
        select   course_id, course_code, course_name, instructor from courses where  department = p_department or p_department is null
        order by course_code;

    cursor c_enrollments (p_course_id courses.course_id%type) is
        select score from enrollments where course_id = p_course_id;

    v_course c_courses%rowtype;
    v_seats  number;

    v_graded number;
    v_sum    number;
    v_a number; v_b number; v_c number; v_d number; v_f number;

    t_courses number := 0;
    t_seats   number := 0;
    t_graded  number := 0;
    t_sum     number := 0;
begin
    dbms_output.put_line('course report - department: ' || nvl(p_department, 'all departments'));

    open c_courses;
    loop
        fetch c_courses into v_course;
        exit when c_courses%notfound;

        v_graded := 0; v_sum := 0;
        v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

        for r_enr in c_enrollments(v_course.course_id) loop
            if r_enr.score is not null then
                v_graded := v_graded + 1;
                v_sum    := v_sum + r_enr.score;

                case fn_letter_grade(r_enr.score)
                    when 'A' then v_a := v_a + 1;
                    when 'B' then v_b := v_b + 1;
                    when 'C' then v_c := v_c + 1;
                    when 'D' then v_d := v_d + 1;
                    else
                        v_f := v_f + 1;
                end case;
            end if;
        end loop;

        v_seats := fn_seats_left(v_course.course_id);

        dbms_output.put_line(v_course.course_code || ' ' || v_course.course_name || ' | instructor: ' || v_course.instructor
            || ' | seats left: ' || v_seats || ' | graded: '     || v_graded || ' | average: '    ||
            nvl(to_char(round(v_sum / nullif(v_graded, 0), 2)), 'none') || ' | a=' || v_a || ' b=' || v_b || ' c=' || v_c
            || ' d=' || v_d || ' f=' || v_f);

        t_courses := t_courses + 1;
        t_seats   := t_seats + v_seats;
        t_graded  := t_graded + v_graded;
        t_sum     := t_sum + v_sum;
    end loop;
    close c_courses;

    dbms_output.put_line('department total: ' || t_courses || ' courses' || ' | seats left: ' || t_seats
        || ' | graded: '     || t_graded|| ' | average: ' || nvl(to_char(round(t_sum / nullif(t_graded, 0), 2)), 'n/a'));
end pr_course_report;
/


-- test 3.1: pr_recalculate_all_gpas
declare
    v_changed   number;
    v_unchanged number;
begin
    pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
    dbms_output.put_line('default (p_min_graded = 1): changed = ' || v_changed || ', unchanged = ' || v_unchanged);
    rollback;

    pr_recalculate_all_gpas(p_min_graded => 3, p_changed    => v_changed, p_unchanged  => v_unchanged);
    dbms_output.put_line('named   (p_min_graded => 3): changed = ' || v_changed || ', unchanged = ' || v_unchanged);
    rollback;
end;
/

-- test 3.2 : pr_course_report
-- positional notation
begin
    pr_course_report('Computer Science');
end;
/

-- named notation
begin
    pr_course_report(p_department => 'English');
end;
/

-- no argument (default null = all departments)
begin
    pr_course_report;
end;
/
