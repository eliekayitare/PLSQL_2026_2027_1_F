-- =====================================================================
-- 05_report_pkg_audit.sql  --  PHASE 4: audit report in report_pkg
-- Run order: after 04. Re-creates report_pkg from Assignment 5 with the
--            new public procedure audit_report added (spec and body).
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- =====================================================================

set serveroutput on size unlimited;

-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition (R10), student transcript and course report
--           (R3, R6), and the audit report of ENROLLMENT_AUDIT (R7);
--           read-only, writes nothing to the database
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report, audit_report (new)
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
create or replace package report_pkg is

    function tuition_for_student(p_student_id in number) return number;

    function tuition_for_credits(p_credits in number) return number;

    procedure student_transcript(p_student_id in number);

    procedure course_report(p_department in varchar2 default null);

    -- NEW in Assignment 6: changes recorded in ENROLLMENT_AUDIT since p_since
    procedure audit_report(p_since in timestamp default trunc(systimestamp));

end report_pkg;
/

create or replace package body report_pkg is

    -- ===========================================
    -- FUNCTION: tuition_for_credits
    -- Purpose : tuition for a number of credits
    -- Params  : p_credits IN NUMBER
    -- Returns : credits * tuition rate (0 for NULL credits)
    -- Rules   : R10 (rate from reg_constants_pkg)
    -- ===========================================
    function tuition_for_credits(p_credits in number) return number is
    begin
        return nvl(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    end tuition_for_credits;

    -- ===========================================
    -- FUNCTION: tuition_for_student
    -- Purpose : tuition of one student over his Active enrollments
    -- Params  : p_student_id IN NUMBER
    -- Returns : tuition in RWF (0 when no Active enrollment)
    -- Rules   : R10 (calls tuition_for_credits, so the rate is
    --           applied in one place only)
    -- ===========================================
    function tuition_for_student(p_student_id in number) return number is
        v_credits number;
    begin
        select nvl(sum(c.credits), 0)
        into   v_credits
        from   enrollments e
        join   courses c on c.course_id = e.course_id
        where  e.student_id = p_student_id
        and    e.status     = reg_constants_pkg.c_enrollment_active;

        return tuition_for_credits(v_credits);
    end tuition_for_student;

    -- ===========================================
    -- PROCEDURE: student_transcript
    -- Purpose : prints one line per course of the student (code, name,
    --           credits, score or 'Not graded', grade), then GPA,
    --           total Active credits and tuition
    -- Params  : p_student_id IN NUMBER
    -- Rules   : R6 (grade via reg_util_pkg.letter_grade),
    --           R10 (tuition), cursor FOR loop
    -- ===========================================
    procedure student_transcript(p_student_id in number) is
        v_gpa      students.gpa%type;
        v_courses  pls_integer := 0;
        v_credits  number      := 0;   -- Active credits (the ones billed)
    begin
        -- the student must exist
        begin
            select gpa into v_gpa
            from students
            where student_id = p_student_id;
        exception
            when no_data_found then
                dbms_output.put_line('Transcript: student ' || p_student_id
                                     || ' not found');
                return;
        end;

        dbms_output.put_line('=== TRANSCRIPT: '
            || reg_util_pkg.student_name(p_student_id)
            || ' (' || p_student_id || ') ===');

        -- cursor FOR loop: opens, fetches and closes automatically
        for r in (select c.course_code, c.course_name, c.credits,
                         e.score, e.status
                  from   enrollments e
                  join   courses c on c.course_id = e.course_id
                  where  e.student_id = p_student_id
                  order  by c.course_code)
        loop
            v_courses := v_courses + 1;

            if r.status = reg_constants_pkg.c_enrollment_active then
                v_credits := v_credits + r.credits;
            end if;

            dbms_output.put_line(
                rpad(r.course_code, 8)
                || rpad(r.course_name, 32)
                || rpad(r.credits || ' cr', 7)
                || rpad(nvl(to_char(r.score, 'FM990.0'), 'Not graded'), 12)
                || nvl(reg_util_pkg.letter_grade(r.score), '-'));
        end loop;

        if v_courses = 0 then
            dbms_output.put_line('No enrollments');
        end if;

        dbms_output.put_line('GPA           : '
                             || nvl(to_char(v_gpa, 'FM0.00'), 'none'));
        dbms_output.put_line('Total credits : ' || v_credits || ' (Active)');
        dbms_output.put_line('Tuition       : '
            || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
    end student_transcript;

    -- ===========================================
    -- PROCEDURE: course_report
    -- Purpose : for each course of a department (all when NULL): seats
    --           left and grade distribution A-F plus ungraded
    -- Params  : p_department IN VARCHAR2 DEFAULT NULL
    -- Rules   : R3 (reg_util_pkg.seats_left), R6
    --           (reg_util_pkg.letter_grade); explicit outer cursor
    --           (OPEN/FETCH/CLOSE) + inner cursor with a parameter
    -- ===========================================
    procedure course_report(p_department in varchar2 default null) is

        -- outer cursor: the courses
        cursor c_courses is
            select course_id, course_code, course_name
            from   courses
            where  p_department is null
               or  department = p_department
            order  by course_code;

        -- inner cursor with a parameter: the scores of one course
        cursor c_scores(cp_course_id in number) is
            select score
            from   enrollments
            where  course_id = cp_course_id;

        v_course   c_courses%rowtype;
        v_grade    varchar2(1);
        v_found    pls_integer := 0;
        v_a        pls_integer;
        v_b        pls_integer;
        v_c        pls_integer;
        v_d        pls_integer;
        v_f        pls_integer;
        v_ungraded pls_integer;
    begin
        dbms_output.put_line('=== COURSE REPORT: '
                             || nvl(p_department, 'All departments') || ' ===');

        open c_courses;
        loop
            fetch c_courses into v_course;
            exit when c_courses%notfound;
            v_found := v_found + 1;

            -- reset the counters for this course
            v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ungraded := 0;

            -- inner loop over this course's enrollments
            for s in c_scores(v_course.course_id) loop
                v_grade := reg_util_pkg.letter_grade(s.score);

                case v_grade
                    when reg_constants_pkg.c_letter_a then v_a := v_a + 1;
                    when reg_constants_pkg.c_letter_b then v_b := v_b + 1;
                    when reg_constants_pkg.c_letter_c then v_c := v_c + 1;
                    when reg_constants_pkg.c_letter_d then v_d := v_d + 1;
                    when reg_constants_pkg.c_letter_f then v_f := v_f + 1;
                    else v_ungraded := v_ungraded + 1;   -- NULL score
                end case;
            end loop;

            dbms_output.put_line(
                rpad(v_course.course_code, 8)
                || rpad(v_course.course_name, 32)
                || 'Seats left ' || lpad(reg_util_pkg.seats_left(v_course.course_id), 3)
                || ' | A=' || v_a || ' B=' || v_b || ' C=' || v_c
                || ' D=' || v_d || ' F=' || v_f
                || ' | Ungraded ' || v_ungraded);
        end loop;
        close c_courses;

        if v_found = 0 then
            dbms_output.put_line('No courses found for department: ' || p_department);
        end if;
    end course_report;

    -- ===========================================
    -- PROCEDURE: audit_report (new in Assignment 6)
    -- Purpose : prints, per enrollment, every change recorded in
    --           ENROLLMENT_AUDIT since p_since, in the order they
    --           happened, then the number of inserts, updates and deletes
    -- Params  : p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP) (today)
    -- Rules   : R7; explicit outer cursor (OPEN/FETCH/CLOSE) + inner
    --           cursor with a parameter in a cursor FOR loop
    -- ===========================================
    procedure audit_report(p_since in timestamp default trunc(systimestamp)) is

        -- outer cursor: the distinct enrollments with audit rows since p_since
        cursor c_enrollments is
            select distinct enrollment_id, student_id, course_id
            from   enrollment_audit
            where  changed_at >= p_since
            order  by enrollment_id;

        -- inner cursor with a parameter: the changes of one enrollment
        cursor c_changes(p_enrollment_id in number) is
            select action, old_status, new_status, old_score, new_score,
                   old_grade, new_grade, changed_by, changed_at
            from   enrollment_audit
            where  enrollment_id = p_enrollment_id
            and    changed_at   >= p_since
            order  by changed_at, audit_id;

        v_enr     c_enrollments%rowtype;
        v_code    courses.course_code%type;
        v_found   pls_integer := 0;
        v_inserts pls_integer := 0;
        v_updates pls_integer := 0;
        v_deletes pls_integer := 0;

        -- shows NULL as '-' and a score with one decimal
        function txt(p_value in varchar2) return varchar2 is
        begin
            return nvl(p_value, '-');
        end txt;
        function num(p_value in number) return varchar2 is
        begin
            return nvl(to_char(p_value, 'FM990.0'), '-');
        end num;
    begin
        dbms_output.put_line('=== AUDIT REPORT since '
            || to_char(p_since, 'YYYY-MM-DD HH24:MI:SS') || ' ===');

        open c_enrollments;
        loop
            fetch c_enrollments into v_enr;
            exit when c_enrollments%notfound;
            v_found := v_found + 1;

            begin
                select course_code into v_code
                from courses
                where course_id = v_enr.course_id;
            exception
                when no_data_found then
                    v_code := 'course ' || v_enr.course_id;
            end;

            dbms_output.put_line('Enrollment ' || v_enr.enrollment_id
                || ' | ' || reg_util_pkg.student_name(v_enr.student_id)
                || ' | ' || v_code);

            for r in c_changes(v_enr.enrollment_id) loop
                case r.action
                    when 'I' then v_inserts := v_inserts + 1;
                    when 'U' then v_updates := v_updates + 1;
                    when 'D' then v_deletes := v_deletes + 1;
                end case;

                dbms_output.put_line('  ' || r.action
                    || ' | status ' || txt(r.old_status) || ' -> ' || txt(r.new_status)
                    || ' | score '  || num(r.old_score)  || ' -> ' || num(r.new_score)
                    || ' | grade '  || txt(r.old_grade)  || ' -> ' || txt(r.new_grade)
                    || ' | by ' || r.changed_by
                    || ' at ' || to_char(r.changed_at, 'HH24:MI:SS'));
            end loop;
        end loop;
        close c_enrollments;

        if v_found = 0 then
            dbms_output.put_line('No enrollment changes recorded since then.');
        end if;

        dbms_output.put_line('Reported: ' || v_found || ' enrollment(s), '
            || v_inserts || ' insert(s), ' || v_updates || ' update(s), '
            || v_deletes || ' delete(s)');
    end audit_report;

end report_pkg;
/

-- ===========================================
-- TEST 1: spec and body compiled
-- ===========================================
column object_name format a20
column object_type format a14
select object_name, object_type, status
from user_objects
where object_name = 'REPORT_PKG'
order by object_type;
clear columns

-- ===========================================
-- TEST 2: one INSERT, one UPDATE and one DELETE on a new enrollment,
-- then the audit report (default p_since = today); undone by ROLLBACK
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
rollback;

declare
    v_id enrollments.enrollment_id%type;
begin
    insert into enrollments (enrollment_id, student_id, course_id)
    values (enrollment_seq.nextval, 1010, 103)
    returning enrollment_id into v_id;

    update enrollments set score = 78.3 where enrollment_id = v_id;
    update enrollments set score = 91   where enrollment_id = v_id;
    delete from enrollments where enrollment_id = v_id;

    report_pkg.audit_report;                                  -- default: today
    dbms_output.put_line('');
    report_pkg.audit_report(p_since => systimestamp + interval '1' hour);  -- nothing yet
end;
/

rollback;

select count(*) as audit_rows_after_rollback from enrollment_audit;

-- ===========================================
-- TEST 3: the Assignment 5 routines still work
-- ===========================================
begin
    report_pkg.student_transcript(1001);
    dbms_output.put_line('Tuition 1001: '
        || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)));
end;
/
