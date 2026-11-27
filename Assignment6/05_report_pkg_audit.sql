

create or replace package report_pkg as 

    function tuition_for_credits(p_credits in number) return number;

    function tuition_for_student(p_student_id in number ) return number;

    procedure student_transcript(p_student_id number);

    procedure course_report(p_department in varchar2 default null);

    procedure audit_report(p_since in timestamp default trunc(systimestamp));

end;
/


create or replace package body report_pkg as 
-- ========================================================
    function tuition_for_credits(p_credits in number) return number is 
    begin 
        return nvl(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit; 
    end;
-- ========================================================

    function tuition_for_student(p_student_id in number) return number is 
        v_credits number;
    begin 
        select nvl(sum(c.credits), 0) into v_credits from enrollments e join courses c on c.course_id = e.course_id 
            where e.student_id = p_student_id and e.status = reg_constants_pkg.c_enroll_active;

        return tuition_for_credits(v_credits);
    end;

-- ========================================================

    procedure student_transcript(p_student_id in number) is 
        v_gpa students.gpa%type;
        v_total_credits number := 0;

    begin
        dbms_output.put_line('Transcript for: ' || reg_util_pkg.student_name(p_student_id));

        for r in(

            select c.course_code, c.course_name, c.credits, e.score, e.grade from enrollments e join courses c on c.course_id = e.course_id
                where e.student_id = p_student_id order by c.course_code
            ) loop
            dbms_output.put_line(r.course_code || '   ' || r.course_name || '   ' || r.credits || '   ' || 
                    nvl(to_char(r.score), 'Not graded') || '   ' || nvl(r.grade, '-'));

            v_total_credits := v_total_credits + r.credits;

        end loop;

        select gpa into v_gpa from students where student_id = p_student_id;
        
        dbms_output.put_line('gpa: ' || v_gpa);
        dbms_output.put_line('total credits: ' || v_total_credits);
        dbms_output.put_line('tuition: '|| reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
    end;

    procedure course_report(p_department in varchar2 default null) is 
        cursor c_courses is 
            select course_id, course_code, department, max_students from courses where p_department is null or department = p_department order by course_code;

        cursor c_enr(p_cid in number) is select score from enrollments where course_id = p_cid;
        
        v_course c_courses%rowtype;
        v_score  enrollments.score%type;
        v_grade  varchar2(2);
        v_a number; v_b number; v_c number; v_d number; v_f number; v_u number;

    begin
        open c_courses;
        loop
            fetch c_courses into v_course;
            exit when c_courses%notfound;

            v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_u := 0;
            
            open c_enr(v_course.course_id);
            loop 
                fetch c_enr into v_score;
                exit when c_enr%notfound;

                v_grade := reg_util_pkg.letter_grade(v_score);
                case v_grade
                    when 'A' then v_a := v_a + 1;
                    when 'B' then v_b := v_b + 1;
                    when 'C' then v_c := v_c + 1;
                    when 'D' then v_d := v_d + 1;
                    when 'F' then v_f := v_f + 1;
                    else v_u := v_u + 1;
                end case;
            end loop;
            close c_enr;

            dbms_output.put_line(v_course.course_code|| ' | seats left: ' || reg_util_pkg.seats_left(v_course.course_id)
                || ' | a=' || v_a || ' b=' || v_b || ' c=' || v_c || ' d=' || v_d || ' f=' || v_f || ' ungraded=' || v_u);
        end loop;
        close c_courses;
    end;


    procedure audit_report(p_since in timestamp default trunc(systimestamp)) is 
        cursor c_enr is 
            select distinct a.enrollment_id, a.student_id, a.course_id from enrollment_audit a where a.changed_at >= p_since order by a.enrollment_id;


        cursor c_rows(p_enrollment_id in number) is 
            select action, old_score, new_score, old_grade, new_grade, changed_by, changed_at from enrollment_audit
            where enrollment_id = p_enrollment_id and changed_at >= p_since order by audit_id;
        v_enr  c_enr%rowtype;
        v_name varchar2(120);
        v_code courses.course_code%type;
        v_ins  number := 0;
        v_upd  number := 0;
        v_del  number := 0;

    begin
        open c_enr;
        loop 
            fetch c_enr into v_enr;
            exit when c_enr%notfound;

            v_name := reg_util_pkg.student_name(v_enr.student_id);
            select course_code into v_code from courses where course_id = v_enr.course_id;

            dbms_output.put_line('Enrollment ' || v_enr.enrollment_id || ' | ' || v_name || ' | ' || v_code);

            for r in c_rows(v_enr.enrollment_id) loop
                v_ins := v_ins + case when r.action = 'I' then 1 else 0 end;
                v_upd := v_upd + case when r.action = 'U' then 1 else 0 end;
                v_del := v_del + case when r.action = 'D' then 1 else 0 end;
            
                dbms_output.put_line(r.action|| ' | score '|| nvl(to_char(r.old_score), '-')|| ' -> '|| nvl(to_char(r.new_score), '-')
                    || ' | grade ' || nvl(r.old_grade, '-')|| ' -> '|| nvl(r.new_grade, '-') ||' | by ' || r.changed_by|| ' at '|| to_char(r.changed_at, 'hh24:mi:ss'));
            end loop;
        end loop;
        close c_enr;

        dbms_output.put_line('inserts: ' || v_ins|| ' updates: ' || v_upd || ' deletes: ' || v_del);
    end;
end;
/