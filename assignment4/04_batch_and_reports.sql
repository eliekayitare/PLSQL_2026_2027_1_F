-- procedure: pr_recalculate_all_gpas
-- purpose: recalculate active students' gpas when they meet a graded-course minimum.
-- params: p_min_graded in number default 1; p_changed out number; p_unchanged out number
-- returns: changed and unchanged counts through out parameters
-- rules: r7, r8, r9
-- author: davy karl karuranga | id: 29197
create or replace procedure pr_recalculate_all_gpas(
    p_min_graded in number default 1,
    p_changed out number,
    p_unchanged out number
) is
    v_old number;
    v_new number;
    v_count number;
begin
    p_changed := 0;
    p_unchanged := 0;
    for r in (select student_id from students where status = 'Active') loop
        select count(*) into v_count from enrollments
        where student_id = r.student_id and score is not null;
        if v_count >= p_min_graded then
            pr_recalculate_gpa(r.student_id, v_old, v_new);
            if v_old = v_new then
                p_unchanged := p_unchanged + 1;
            elsif v_old is null and v_new is null then
                p_unchanged := p_unchanged + 1;
            else
                p_changed := p_changed + 1;
            end if;
        end if;
    end loop;
end;
/

-- procedure: pr_course_report
-- purpose: print departmental course capacity, grades and grade distribution.
-- params: p_department in varchar2 default null
-- returns: dbms_output report
-- rules: r3, r6, r9
-- author: davy karl karuranga | id: 29197
create or replace procedure pr_course_report(
    p_department in varchar2 default null
) is
    cursor c_courses is
        select course_id, course_code, course_name, instructor, department
        from courses
        where p_department is null or department = p_department
        order by department, course_code;
    cursor c_enrollments(p_course_id enrollments.course_id%type) is
        select score, grade from enrollments where course_id = p_course_id;
    v_course c_courses%rowtype;
    v_graded number;
    v_total_score number;
    v_a number;
    v_b number;
    v_c number;
    v_d number;
    v_f number;
    v_total_courses number := 0;
    v_total_graded number := 0;
    v_grade varchar2(1);
begin
    dbms_output.put_line('Department: ' || nvl(p_department, 'ALL'));
    open c_courses;
    loop
        fetch c_courses into v_course;
        exit when c_courses%notfound;
        v_total_courses := v_total_courses + 1;
        v_graded := 0;
        v_total_score := 0;
        v_a := 0;
        v_b := 0;
        v_c := 0;
        v_d := 0;
        v_f := 0;
        for r in c_enrollments(v_course.course_id) loop
            if r.score is not null then
                v_graded := v_graded + 1;
                v_total_graded := v_total_graded + 1;
                v_total_score := v_total_score + r.score;
                v_grade := fn_letter_grade(r.score);
                case v_grade
                    when 'A' then v_a := v_a + 1;
                    when 'B' then v_b := v_b + 1;
                    when 'C' then v_c := v_c + 1;
                    when 'D' then v_d := v_d + 1;
                    when 'F' then v_f := v_f + 1;
                end case;
            end if;
        end loop;
        dbms_output.put_line(v_course.course_code || ' - ' || v_course.course_name);
        dbms_output.put_line('Instructor: ' || nvl(v_course.instructor, 'Not assigned'));
        dbms_output.put_line('Seats left: ' || fn_seats_left(v_course.course_id));
        dbms_output.put_line('Graded: ' || v_graded);
        if v_graded > 0 then
            dbms_output.put_line('Average score: ' || round(v_total_score / v_graded, 2));
        else
            dbms_output.put_line('Average score: N/A');
        end if;
        dbms_output.put_line('A=' || v_a || ' B=' || v_b || ' C=' || v_c ||
                             ' D=' || v_d || ' F=' || v_f);
    end loop;
    close c_courses;
    dbms_output.put_line('Department total: ' || v_total_courses ||
                         ' courses, ' || v_total_graded || ' graded enrollments');
end;
/

set serveroutput on;

declare
    v_changed number;
    v_unchanged number;
begin
    savepoint batch_test;
    pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
    dbms_output.put_line('Default: changed=' || v_changed || ', unchanged=' || v_unchanged);
    rollback to batch_test;
    pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_changed, p_unchanged => v_unchanged);
    dbms_output.put_line('Minimum 3: changed=' || v_changed || ', unchanged=' || v_unchanged);
    rollback to batch_test;
end;
/

begin
    pr_course_report('Computer Science');
    pr_course_report(p_department => 'English');
    pr_course_report;
end;
/
