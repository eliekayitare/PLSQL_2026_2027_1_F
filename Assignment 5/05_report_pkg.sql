-- ===================================================
-- package : report_pkg
-- purpose : tuition and printed reports (r10, cursors)
-- public  : tuition_for_credits, tuition_for_student, student_transcript, course_report
-- author  : Umulisa Rugira Cynthia | id: 29581
-- ===================================================

create or replace package report_pkg as

    function tuition_for_student(
        p_student_id in number
    ) return number;

    function tuition_for_credits(
        p_credits in number
    ) return number;

    procedure student_transcript(
        p_student_id in number
    );

    procedure course_report(
        p_department in varchar2 default null
    );

end report_pkg;
/

--==============================
-- package body
--==============================
create or replace package body report_pkg as

    -- 4.1 calculates tuition based on the number of credits
    function tuition_for_credits(
        p_credits number
    ) return number
    is
    begin
        return nvl(p_credits, 0) *
               reg_constants_pkg.c_tuition_per_credit;
    end tuition_for_credits;
    -- calculates tuition using only active enrollments
    function tuition_for_student(
        p_student_id number
    ) return number
    is
        v_credits number;
    begin
        select nvl(sum(c.credits), 0)
        into v_credits
        from enrollments e
        join courses c on e.course_id = c.course_id
        where e.student_id = p_student_id
        and e.status = reg_constants_pkg.c_active_status;
        return tuition_for_credits(v_credits);
    end tuition_for_student;
    -- 4.2 displays a student's transcript
    procedure student_transcript(
        p_student_id in number
    )
    is
        v_gpa number;
        v_total_credits number := 0;
    begin
        dbms_output.put_line('student transcript');
        dbms_output.put_line('------------------------------');
        for r in (
            select c.course_code,
                   c.course_name,
                   c.credits,
                   e.score
            from enrollments e
            join courses c on e.course_id = c.course_id
            where e.student_id = p_student_id
            order by c.course_code
        )
        loop
            v_total_credits := v_total_credits + r.credits;

            dbms_output.put_line(
                r.course_code || ' - ' ||
                r.course_name || ' - ' ||
                r.credits || ' credits - ' ||
                case
                    when r.score is null then 'Not graded'
                    else to_char(r.score)
                end || ' - ' ||
                nvl(reg_util_pkg.letter_grade(r.score), 'N/A')
            );
        end loop;

        select gpa
        into v_gpa
        from students
        where student_id = p_student_id;
        dbms_output.put_line('------------------------------');
        dbms_output.put_line('total credits: ' || v_total_credits);
        dbms_output.put_line('gpa: ' || v_gpa);
        dbms_output.put_line('tuition: ' ||
            reg_util_pkg.format_rwf(tuition_for_student(p_student_id))
        );
    exception
        when no_data_found then
            dbms_output.put_line('student not found');
    end student_transcript;
    -- 4.3 displays courses and their grade distributions
    procedure course_report(
        p_department in varchar2 default null
    )
    is
        cursor course_cursor is
            select course_id, course_code, course_name
            from courses
            where p_department is null
               or department = p_department
            order by course_code;

        -- parameterized cursor for each course's enrollments
        cursor enrollment_cursor(p_course_id number) is
            select score
            from enrollments
            where course_id = p_course_id
            and status = reg_constants_pkg.c_active_status;
        v_course course_cursor%rowtype;
        v_a number;
        v_b number;
        v_c number;
        v_d number;
        v_f number;
        v_ungraded number;
    begin
        open course_cursor;
        loop
            fetch course_cursor into v_course;
            exit when course_cursor%notfound;
            v_a := 0;
            v_b := 0;
            v_c := 0;
            v_d := 0;
            v_f := 0;
            v_ungraded := 0;
            dbms_output.put_line('------------------------------');
            dbms_output.put_line(
                v_course.course_code || ' - ' ||
                v_course.course_name
            );
            -- use the parameterized cursor for this course
            for e in enrollment_cursor(v_course.course_id)
            loop
                if e.score is null then
                    v_ungraded := v_ungraded + 1;
                else
                    case reg_util_pkg.letter_grade(e.score)
                        when 'A' then v_a := v_a + 1;
                        when 'B' then v_b := v_b + 1;
                        when 'C' then v_c := v_c + 1;
                        when 'D' then v_d := v_d + 1;
                        when 'F' then v_f := v_f + 1;
                    end case;
                end if;
            end loop;
            dbms_output.put_line(
                'seats left: ' ||
                reg_util_pkg.seats_left(v_course.course_id)
            );
            dbms_output.put_line('A: ' || v_a);
            dbms_output.put_line('B: ' || v_b);
            dbms_output.put_line('C: ' || v_c);
            dbms_output.put_line('D: ' || v_d);
            dbms_output.put_line('F: ' || v_f);
            dbms_output.put_line('ungraded: ' || v_ungraded);

        end loop;
        close course_cursor;
    exception
        when others then
            if course_cursor%isopen then
                close course_cursor;
            end if;
            raise;
    end course_report;
end report_pkg;
/