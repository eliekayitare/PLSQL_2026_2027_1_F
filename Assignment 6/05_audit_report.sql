
-- ============================================
-- PHASE 4: Audit Report
-- ============================================

create or replace package report_pkg as

    procedure audit_report(
        p_since in timestamp default trunc(systimestamp)
    );
end report_pkg;
/
 create or replace package body report_pkg as

    procedure audit_report(
        p_since in timestamp default trunc(systimestamp)
    ) is

        cursor c_enrollments is
            select distinct enrollment_id
            from enrollment_audit
            where changed_at >= p_since
            order by enrollment_id;

        cursor c_audit(p_enrollment_id number) is
            select *
            from enrollment_audit
            where enrollment_id = p_enrollment_id
            and changed_at >= p_since
            order by changed_at;

        v_enrollment_id number;
        v_student_name varchar2(100);
        v_course_code varchar2(30);

        v_inserts number := 0;
        v_updates number := 0;
        v_deletes number := 0;

    begin

        open c_enrollments;

        loop
            fetch c_enrollments into v_enrollment_id;
            exit when c_enrollments%notfound;

            begin
                select
                    s.first_name || ' ' || s.last_name,
                    c.course_code
                into
                    v_student_name,
                    v_course_code
                from enrollments e
                join students s
                    on e.student_id = s.student_id
                join courses c
                    on e.course_id = c.course_id
                where e.enrollment_id = v_enrollment_id;

            exception
                when no_data_found then
                    v_student_name := 'Student unavailable';
                    v_course_code := 'Course unavailable';
            end;

            dbms_output.put_line(
                'Enrollment ' || v_enrollment_id ||
                ' | ' || v_student_name ||
                ' | ' || v_course_code
            );

            for a in c_audit(v_enrollment_id)
            loop

                dbms_output.put_line(
                    a.action ||
                    ' | score ' || a.old_score ||
                    ' -> ' || a.new_score ||
                    ' | grade ' || a.old_grade ||
                    ' -> ' || a.new_grade ||
                    ' | by ' || a.changed_by ||
                    ' at ' || to_char(a.changed_at, 'hh24:mi:ss')
                );

                if a.action = 'I' then
                    v_inserts := v_inserts + 1;

                elsif a.action = 'U' then
                    v_updates := v_updates + 1;

                elsif a.action = 'D' then
                    v_deletes := v_deletes + 1;
                end if;

            end loop;

        end loop;

        close c_enrollments;

        dbms_output.put_line('Total inserts: ' || v_inserts);
        dbms_output.put_line('Total updates: ' || v_updates);
        dbms_output.put_line('Total deletes: ' || v_deletes);

    end audit_report;

end report_pkg;
/

----------TESTING------------
set serveroutput on;

begin
    report_pkg.audit_report;
end;
/