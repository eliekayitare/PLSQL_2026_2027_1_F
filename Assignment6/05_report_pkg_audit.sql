-- package: report_pkg
-- purpose: tuition, student transcripts and department course reports
-- public: tuition_for_student, tuition_for_credits, student_transcript, course_report, audit_report
-- author: davy karl karuranga | id: 29197
create or replace package report_pkg is
    function tuition_for_student(p_student_id in number) return number;
    function tuition_for_credits(p_credits in number) return number;
    procedure student_transcript(p_student_id in number);
    procedure course_report(p_department in varchar2 default null);
    procedure audit_report(p_since in timestamp default cast(trunc(systimestamp) as timestamp));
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

    -- procedure: audit_report
    -- purpose: print chronological enrollment changes after the supplied time
    -- params: p_since in timestamp | rules: r7
    procedure audit_report(p_since in timestamp default cast(trunc(systimestamp) as timestamp)) is
        cursor c_enrollments is
            select distinct enrollment_id, student_id, course_id
            from enrollment_audit
            where changed_at >= p_since
            order by enrollment_id;
        cursor c_events(p_id number) is
            select action, old_status, new_status, old_score, new_score,
                   old_grade, new_grade, changed_by, changed_at
            from enrollment_audit
            where enrollment_id = p_id and changed_at >= p_since
            order by changed_at, audit_id;
        v_row c_enrollments%rowtype;
        v_student varchar2(150);
        v_course varchar2(40);
        v_i number := 0;
        v_u number := 0;
        v_d number := 0;
    begin
        dbms_output.put_line('Enrollment audit since ' || to_char(p_since, 'YYYY-MM-DD HH24:MI:SS'));
        open c_enrollments;
        loop
            fetch c_enrollments into v_row;
            exit when c_enrollments%notfound;
            v_student := reg_util_pkg.student_name(v_row.student_id);
            begin
                select course_code into v_course from courses where course_id = v_row.course_id;
            exception when no_data_found then v_course := 'Unknown course'; end;
            dbms_output.put_line('Enrollment ' || v_row.enrollment_id ||
                                 ' | ' || v_student || ' | ' || v_course);
            for r in c_events(v_row.enrollment_id) loop
                case r.action
                    when 'I' then v_i := v_i + 1;
                    when 'U' then v_u := v_u + 1;
                    when 'D' then v_d := v_d + 1;
                end case;
                dbms_output.put_line('  ' || r.action ||
                   ' | status ' || nvl(r.old_status,'NULL') || ' -> ' || nvl(r.new_status,'NULL') ||
                   ' | score ' || nvl(to_char(r.old_score),'NULL') || ' -> ' || nvl(to_char(r.new_score),'NULL') ||
                   ' | grade ' || nvl(r.old_grade,'NULL') || ' -> ' || nvl(r.new_grade,'NULL') ||
                   ' | by ' || r.changed_by || ' at ' || to_char(r.changed_at,'HH24:MI:SS'));
            end loop;
        end loop;
        close c_enrollments;
        dbms_output.put_line('Total: inserts=' || v_i || ', updates=' || v_u || ', deletes=' || v_d);
    end;
end report_pkg;
/
