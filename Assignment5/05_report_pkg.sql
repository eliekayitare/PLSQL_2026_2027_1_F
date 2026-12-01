-- package: report_pkg
-- purpose: tuition, student transcripts and department course reports
-- public: tuition_for_student, tuition_for_credits, student_transcript, course_report
-- author: davy karl karuranga | id: 29197
create or replace package report_pkg is
    function tuition_for_student(p_student_id in number) return number;
    function tuition_for_credits(p_credits in number) return number;
    procedure student_transcript(p_student_id in number);
    procedure course_report(p_department in varchar2 default null);
end report_pkg;
/

create or replace package body report_pkg is
    -- function: tuition_for_credits
    -- purpose: multiply credits by the shared tuition rate
    -- params: p_credits in number; rules: r10
    function tuition_for_credits(p_credits in number) return number is
    begin
        return nvl(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    end;

    -- function: tuition_for_student
    -- purpose: total active course credits and call tuition_for_credits
    -- params: p_student_id in number; rules: r10
    function tuition_for_student(p_student_id in number) return number is
        v_credits number;
    begin
        select nvl(sum(c.credits), 0) into v_credits
        from enrollments e join courses c on c.course_id = e.course_id
        where e.student_id = p_student_id
          and e.status = reg_constants_pkg.c_enrollment_active;
        return tuition_for_credits(v_credits);
    end;

    -- procedure: student_transcript
    -- purpose: print course results, gpa, credits and tuition
    -- params: p_student_id in number; rules: r6, r7, r10
    procedure student_transcript(p_student_id in number) is
        v_gpa students.gpa%type;
        v_credits number := 0;
    begin
        select gpa into v_gpa from students where student_id = p_student_id;
        dbms_output.put_line('Transcript: ' || reg_util_pkg.student_name(p_student_id));
        for r in (
            select c.course_code, c.course_name, c.credits, e.score
            from enrollments e join courses c on c.course_id = e.course_id
            where e.student_id = p_student_id
            order by c.course_code
        ) loop
            dbms_output.put_line(r.course_code || ' - ' || r.course_name ||
                ' | Credits: ' || r.credits ||
                ' | Score: ' || nvl(to_char(r.score), 'Not graded') ||
                ' | Grade: ' || nvl(reg_util_pkg.letter_grade(r.score), 'Not graded'));
        end loop;
        select nvl(sum(c.credits), 0) into v_credits
        from enrollments e join courses c on c.course_id = e.course_id
        where e.student_id = p_student_id
          and e.status = reg_constants_pkg.c_enrollment_active;
        dbms_output.put_line('GPA: ' || nvl(to_char(v_gpa), 'N/A'));
        dbms_output.put_line('Active credits: ' || v_credits);
        dbms_output.put_line('Tuition: ' || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
    exception
        when no_data_found then dbms_output.put_line('Unknown student');
    end;

    -- procedure: course_report
    -- purpose: print seat availability and grade distribution for courses
    -- params: p_department in varchar2 default null; rules: r3, r6
    procedure course_report(p_department in varchar2 default null) is
        cursor c_courses is
            select course_id, course_code, course_name, instructor, department
            from courses
            where p_department is null or department = p_department
            order by department, course_code;
        cursor c_enrollments(p_course_id number) is
            select score from enrollments where course_id = p_course_id;
        v_course c_courses%rowtype;
        v_a number;
        v_b number;
        v_c number;
        v_d number;
        v_f number;
        v_ungraded number;
        v_grade varchar2(1);
        v_total_courses number := 0;
    begin
        dbms_output.put_line('Department: ' || nvl(p_department, 'ALL'));
        open c_courses;
        loop
            fetch c_courses into v_course;
            exit when c_courses%notfound;
            v_total_courses := v_total_courses + 1;
            v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ungraded := 0;
            for r in c_enrollments(v_course.course_id) loop
                if r.score is null then
                    v_ungraded := v_ungraded + 1;
                else
                    v_grade := reg_util_pkg.letter_grade(r.score);
                    case v_grade
                        when reg_constants_pkg.c_letter_a then v_a := v_a + 1;
                        when reg_constants_pkg.c_letter_b then v_b := v_b + 1;
                        when reg_constants_pkg.c_letter_c then v_c := v_c + 1;
                        when reg_constants_pkg.c_letter_d then v_d := v_d + 1;
                        when reg_constants_pkg.c_letter_f then v_f := v_f + 1;
                    end case;
                end if;
            end loop;
            dbms_output.put_line(v_course.course_code || ' - ' || v_course.course_name);
            dbms_output.put_line('Instructor: ' || nvl(v_course.instructor, 'Not assigned'));
            dbms_output.put_line('Seats left: ' || reg_util_pkg.seats_left(v_course.course_id));
            dbms_output.put_line('A=' || v_a || ' B=' || v_b || ' C=' || v_c ||
                                 ' D=' || v_d || ' F=' || v_f || ' Ungraded=' || v_ungraded);
        end loop;
        close c_courses;
        dbms_output.put_line('Department total: ' || v_total_courses || ' courses');
    end;
end report_pkg;
/

set serveroutput on;
select student_id, report_pkg.tuition_for_student(student_id) as tuition_rwf
from students where student_id between 1001 and 1010 order by student_id;
select report_pkg.tuition_for_credits(10) as tuition_for_10_credits from dual;
begin
    report_pkg.student_transcript(1001);
    report_pkg.course_report('Computer Science');
end;
/
