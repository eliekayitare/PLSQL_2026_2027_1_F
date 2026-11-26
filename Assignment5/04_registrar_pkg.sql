-- INSY 8311 Database Development with PL/SQL
-- Assignment 5 (Project): Registrar Module 2.0 - Packages
-- Phase 3: registrar_pkg - private routines, session state, initialization
-- Lorie Altessa UGANJE - 28820

set serveroutput on

-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Private : can_enroll, log_action, session counters,
--           session start time, current semester
-- Uses    : reg_constants_pkg, reg_util_pkg
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
create or replace package registrar_pkg is

    procedure enroll_student(p_student_id in  number,
                             p_course_id  in  number,
                             p_message    out varchar2);

    procedure enroll_student(p_student_id  in  number,
                             p_course_code in  varchar2,
                             p_message     out varchar2);

    procedure record_score(p_enrollment_id in  number,
                           p_score         in  number,
                           p_message       out varchar2);

    procedure recalculate_gpa(p_student_id in  number,
                              p_old_gpa    out number,
                              p_new_gpa    out number);

    procedure print_session_summary;

    procedure reset_session;

end registrar_pkg;
/

create or replace package body registrar_pkg is

    -------------------------------------------------------------------
    -- private session state: lives in the session's memory (uga), not in
    -- a table, so the summary writes nothing to the database. it is not
    -- part of the transaction: commit / rollback do not change it.
    -------------------------------------------------------------------
    g_enrolled        pls_integer := 0;
    g_rejected        pls_integer := 0;
    g_scores_saved    pls_integer := 0;
    g_scores_rejected pls_integer := 0;
    g_gpa_updates     pls_integer := 0;

    g_session_start   timestamp with time zone;   -- set by the initialization section
    g_semester        courses.semester%type;      -- set by the initialization section

    -- ===========================================
    -- procedure: log_action (private)
    -- purpose  : writes one row to registrar_log
    -- params   : p_action     in registrar_log.action%type (a c_act_ constant)
    --            p_student_id in registrar_log.student_id%type
    --            p_course_id  in registrar_log.course_id%type  default null
    --            p_details    in registrar_log.details%type    default null
    -- rules    : r8, r9 (no commit)
    -- ===========================================
    procedure log_action(p_action     in registrar_log.action%type,
                         p_student_id in registrar_log.student_id%type,
                         p_course_id  in registrar_log.course_id%type default null,
                         p_details    in registrar_log.details%type  default null) is
    begin
        insert into registrar_log (log_id, action, student_id, course_id, details, logged_by, logged_at)
        values (registrar_log_seq.nextval, p_action, p_student_id, p_course_id,
                substr(p_details, 1, 400), user, sysdate);
    end log_action;

    -- ===========================================
    -- function: can_enroll (private)
    -- purpose  : checks whether a student may enroll in a course
    -- params   : p_student_id in number, p_course_id in number
    -- returns  : 'OK', or the first failing rule in this order:
    --            'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE', 'COURSE NOT FOUND',
    --            'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'
    -- rules    : r1, r2, r3 (reg_util_pkg.seats_left), r4
    -- ===========================================
    function can_enroll(p_student_id in number,
                        p_course_id  in number) return varchar2 is
        v_status      students.status%type;
        v_gpa         students.gpa%type;
        v_course_code courses.course_code%type;
        v_count       number;
    begin
        begin
            select status, gpa into v_status, v_gpa
            from   students
            where  student_id = p_student_id;
        exception
            when no_data_found then
                return 'STUDENT NOT FOUND';
        end;

        -- r1
        if v_status is null or v_status <> reg_constants_pkg.c_status_active then
            return 'STUDENT NOT ACTIVE';
        end if;

        begin
            select course_code into v_course_code
            from   courses
            where  course_id = p_course_id;
        exception
            when no_data_found then
                return 'COURSE NOT FOUND';
        end;

        -- r2
        select count(*) into v_count
        from   enrollments
        where  student_id = p_student_id
        and    course_id  = p_course_id;

        if v_count > 0 then
            return 'ALREADY ENROLLED';
        end if;

        -- r3
        if reg_util_pkg.seats_left(p_course_id) <= 0 then
            return 'COURSE FULL';
        end if;

        -- r4: the hundreds digit of the code gives the level (cs501 -> '5')
        if substr(v_course_code, -3, 1) = reg_constants_pkg.c_restricted_level
           and nvl(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500_level then
            return 'GPA TOO LOW';
        end if;

        return 'OK';
    end can_enroll;

    -- ===========================================
    -- procedure: enroll_student (version 1 - by course id)
    -- purpose  : enrolls a student when every rule passes, otherwise rejects;
    --            both outcomes are logged and counted
    -- params   : p_student_id in  number
    --            p_course_id  in  number
    --            p_message    out varchar2 ('Enrolled: ...' or 'Rejected: ...')
    -- rules    : r1-r4 (can_enroll), r8, r9
    -- ===========================================
    procedure enroll_student(p_student_id in  number,
                             p_course_id  in  number,
                             p_message    out varchar2) is
        v_answer      varchar2(30);
        v_course_code courses.course_code%type;
    begin
        v_answer := can_enroll(p_student_id, p_course_id);

        if v_answer = 'OK' then
            select course_code into v_course_code from courses where course_id = p_course_id;

            insert into enrollments (enrollment_id, student_id, course_id,
                                     enrollment_date, grade, score, status)
            values (enrollment_seq.nextval, p_student_id, p_course_id,
                    sysdate, null, null, reg_constants_pkg.c_status_active);

            p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                      || ' in ' || v_course_code || ' (' || g_semester || ')';
            log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id, p_message);
            g_enrolled := g_enrolled + 1;
        else
            p_message := 'Rejected: ' || v_answer;
            log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, p_course_id, v_answer);
            g_rejected := g_rejected + 1;
        end if;
    exception
        -- safety net: a unique key on enrollments caught a duplicate
        when dup_val_on_index then
            p_message := 'Rejected: ALREADY ENROLLED';
            log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, p_course_id, 'ALREADY ENROLLED');
            g_rejected := g_rejected + 1;
    end enroll_student;

    -- ===========================================
    -- procedure: enroll_student (version 2 - by course code)
    -- purpose  : finds the course_id for a code (e.g. 'CS202') and calls version 1,
    --            so the enrollment logic exists only once
    -- params   : p_student_id  in  number
    --            p_course_code in  varchar2 (case and surrounding spaces ignored)
    --            p_message     out varchar2
    -- rules    : r1-r4, r8, r9 (through version 1); 'COURSE NOT FOUND' for an unknown code
    -- ===========================================
    procedure enroll_student(p_student_id  in  number,
                             p_course_code in  varchar2,
                             p_message     out varchar2) is
        v_course_id courses.course_id%type;
    begin
        select course_id into v_course_id
        from   courses
        where  upper(course_code) = upper(trim(p_course_code));

        enroll_student(p_student_id, v_course_id, p_message);
    exception
        when no_data_found then
            p_message := 'Rejected: COURSE NOT FOUND';
            log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, null,
                       'COURSE NOT FOUND (code ' || nvl(p_course_code, 'NULL') || ')');
            g_rejected := g_rejected + 1;
    end enroll_student;

    -- ===========================================
    -- procedure: record_score
    -- purpose  : validates, rounds and saves a score with its letter grade
    -- params   : p_enrollment_id in  number
    --            p_score         in  number
    --            p_message       out varchar2 ('Score saved: 87.5 (B)' or 'Rejected: ...')
    -- rules    : r5 (range + reg_util_pkg.round_score), r6 (reg_util_pkg.letter_grade), r8, r9
    -- ===========================================
    procedure record_score(p_enrollment_id in  number,
                           p_score         in  number,
                           p_message       out varchar2) is
        v_score      enrollments.score%type;
        v_grade      enrollments.grade%type;
        v_old_score  enrollments.score%type;
        v_student_id enrollments.student_id%type;
        v_course_id  enrollments.course_id%type;
    begin
        -- the enrollment must exist
        begin
            select score, student_id, course_id
            into   v_old_score, v_student_id, v_course_id
            from   enrollments
            where  enrollment_id = p_enrollment_id;
        exception
            when no_data_found then
                p_message := 'Rejected: enrollment ' || nvl(to_char(p_enrollment_id), 'NULL') || ' not found';
                log_action(reg_constants_pkg.c_act_score_rejected, null, null,
                           'enrollment ' || nvl(to_char(p_enrollment_id), 'NULL') || ' not found');
                g_scores_rejected := g_scores_rejected + 1;
                return;
        end;

        -- r5: range check
        if p_score is null
           or p_score < reg_constants_pkg.c_score_min
           or p_score > reg_constants_pkg.c_score_max then
            p_message := 'Rejected: score ' || nvl(to_char(p_score), 'NULL') || ' out of range ('
                      || reg_constants_pkg.c_score_min || '-' || reg_constants_pkg.c_score_max
                      || '), score unchanged';
            log_action(reg_constants_pkg.c_act_score_rejected, v_student_id, v_course_id,
                       'enrollment ' || p_enrollment_id || ': score '
                       || nvl(to_char(p_score), 'NULL') || ' out of range');
            g_scores_rejected := g_scores_rejected + 1;
            return;
        end if;

        -- r5 rounding, r6 letter grade
        v_score := reg_util_pkg.round_score(p_score);
        v_grade := reg_util_pkg.letter_grade(v_score);

        update enrollments
        set    score = v_score,
               grade = v_grade
        where  enrollment_id = p_enrollment_id;

        p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
        log_action(reg_constants_pkg.c_act_score, v_student_id, v_course_id,
                   'enrollment ' || p_enrollment_id || ': old score '
                   || nvl(to_char(v_old_score), 'none') || ', new score '
                   || v_score || ' (' || v_grade || ')');
        g_scores_saved := g_scores_saved + 1;
    end record_score;

    -- ===========================================
    -- procedure: recalculate_gpa
    -- purpose  : recalculates one student's gpa from the graded scores
    -- params   : p_student_id in  number
    --            p_old_gpa    out number (gpa before; null if the student does not exist)
    --            p_new_gpa    out number (gpa after; equals the old one if nothing is graded)
    -- rules    : r7 (only when at least one course is graded), r8, r9
    -- ===========================================
    procedure recalculate_gpa(p_student_id in  number,
                              p_old_gpa    out number,
                              p_new_gpa    out number) is
        v_old_gpa students.gpa%type;
        v_new_gpa students.gpa%type;
        v_avg     number;
    begin
        select gpa into v_old_gpa from students where student_id = p_student_id;

        -- avg ignores null scores and is null when nothing is graded
        select avg(score) into v_avg
        from   enrollments
        where  student_id = p_student_id
        and    score is not null;

        p_old_gpa := v_old_gpa;

        if v_avg is null then
            -- r7: no graded course -> the gpa is not recalculated
            p_new_gpa := v_old_gpa;
            return;
        end if;

        v_new_gpa := least(round(v_avg / reg_constants_pkg.c_gpa_divisor,
                                 reg_constants_pkg.c_gpa_decimals),
                           reg_constants_pkg.c_gpa_max);

        if v_old_gpa is null or v_new_gpa <> v_old_gpa then
            update students set gpa = v_new_gpa where student_id = p_student_id;

            log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, null,
                       'gpa ' || nvl(to_char(v_old_gpa, 'fm0.00'), 'none')
                       || ' -> ' || to_char(v_new_gpa, 'fm0.00'));
            g_gpa_updates := g_gpa_updates + 1;
        end if;

        p_new_gpa := v_new_gpa;
    exception
        when no_data_found then
            p_old_gpa := null;
            p_new_gpa := null;
    end recalculate_gpa;

    -- ===========================================
    -- procedure: print_session_summary
    -- purpose  : prints the session counters and when the session started
    -- params   : none
    -- rules    : none (reads package state only, writes nothing)
    -- ===========================================
    procedure print_session_summary is
    begin
        dbms_output.put_line('--- registrar session summary ---');
        dbms_output.put_line('session started : ' || to_char(g_session_start, 'dd-mon-yyyy hh24:mi:ss'));
        dbms_output.put_line('semester        : ' || g_semester);
        dbms_output.put_line('enrolled        : ' || g_enrolled);
        dbms_output.put_line('rejected        : ' || g_rejected);
        dbms_output.put_line('scores saved    : ' || g_scores_saved);
        dbms_output.put_line('scores rejected : ' || g_scores_rejected);
        dbms_output.put_line('gpa updates     : ' || g_gpa_updates);
    end print_session_summary;

    -- ===========================================
    -- procedure: reset_session
    -- purpose  : sets every session counter back to zero
    -- params   : none
    -- rules    : none
    -- ===========================================
    procedure reset_session is
    begin
        g_enrolled        := 0;
        g_rejected        := 0;
        g_scores_saved    := 0;
        g_scores_rejected := 0;
        g_gpa_updates     := 0;
    end reset_session;

-- ===========================================
-- initialization section: runs once per session, the first time
-- anything in registrar_pkg is referenced
-- ===========================================
begin
    g_session_start := systimestamp;

    -- the current semester = the latest semester found in courses
    select max(semester) into g_semester from courses;
    g_semester := nvl(g_semester, 'unknown semester');

    dbms_output.put_line('registrar_pkg loaded for ' || g_semester);
end registrar_pkg;
/

-- check: specification and body both valid
select object_name, object_type, status
from   user_objects
where  object_name = 'REGISTRAR_PKG'
order by object_type;

-- initialization demo (readme question 2):
-- first call in this session -> 'registrar_pkg loaded for ...' is printed, then the summary.
begin
    registrar_pkg.print_session_summary;
end;
/

-- second call in the same session -> no 'loaded' line, same start time.
begin
    registrar_pkg.print_session_summary;
end;
/
