-- =====================================================================
-- 04_registrar_pkg.sql  --  PHASE 3: private routines, state, init
-- Run order: after 03 (uses reg_constants_pkg and reg_util_pkg).
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- =====================================================================

set serveroutput on;

-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
create or replace package registrar_pkg is

    procedure enroll_student(p_student_id  in  number,
                             p_course_id   in  number,
                             p_message     out varchar2);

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

    -- =================================================================
    -- PRIVATE STATE (session counters). Declared only in the body, so no
    -- other program can read or change them; they live for the whole
    -- database session and start again at 0 in a new session.
    -- =================================================================
    g_enrolled         pls_integer := 0;   -- students enrolled
    g_enroll_rejected  pls_integer := 0;   -- enrollments rejected
    g_scores_saved     pls_integer := 0;   -- scores saved
    g_scores_rejected  pls_integer := 0;   -- scores rejected
    g_gpa_updates      pls_integer := 0;   -- GPAs updated
    g_session_start    timestamp with time zone;  -- set by the initialization section
    g_semester         courses.semester%type;     -- set by the initialization section

    -- ===========================================
    -- PRIVATE PROCEDURE: log_action
    -- Purpose : writes one row to REGISTRAR_LOG
    -- Params  : p_action IN VARCHAR2 (one of the c_act_* constants),
    --           p_student_id IN NUMBER, p_course_id IN NUMBER,
    --           p_details IN VARCHAR2
    -- Rules   : R8 (log every action), R9 (no COMMIT: the row is undone
    --           together with the caller's work if the caller rolls back)
    -- ===========================================
    procedure log_action(p_action     in varchar2,
                         p_student_id in number,
                         p_course_id  in number,
                         p_details    in varchar2) is
    begin
        insert into registrar_log (log_id, action, student_id, course_id, details)
        values (registrar_log_seq.nextval, p_action, p_student_id, p_course_id,
                substr(p_details, 1, 400));   -- never longer than the column
    end log_action;

    -- ===========================================
    -- PRIVATE FUNCTION: can_enroll
    -- Purpose : checks every enrollment rule in a fixed order
    -- Params  : p_student_id IN NUMBER, p_course_id IN NUMBER
    -- Returns : 'OK' or the first failing rule: 'STUDENT NOT FOUND',
    --           'STUDENT NOT ACTIVE', 'COURSE NOT FOUND',
    --           'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'
    -- Rules   : R1, R2, R3 (via reg_util_pkg.seats_left), R4
    -- ===========================================
    function can_enroll(p_student_id in number,
                        p_course_id  in number) return varchar2 is
        v_status students.status%type;
        v_gpa    students.gpa%type;
        v_code   courses.course_code%type;
        v_count  number;
        v_level  number;
    begin
        -- 1. the student must exist
        begin
            select status, gpa into v_status, v_gpa
            from students
            where student_id = p_student_id;
        exception
            when no_data_found then
                return 'STUDENT NOT FOUND';
        end;

        -- 2. R1: only Active students
        if nvl(v_status, '-') <> reg_constants_pkg.c_student_active then
            return 'STUDENT NOT ACTIVE';
        end if;

        -- 3. the course must exist
        begin
            select course_code into v_code
            from courses
            where course_id = p_course_id;
        exception
            when no_data_found then
                return 'COURSE NOT FOUND';
        end;

        -- 4. R2: not twice in the same course
        select count(*) into v_count
        from enrollments
        where student_id = p_student_id
          and course_id  = p_course_id;

        if v_count > 0 then
            return 'ALREADY ENROLLED';
        end if;

        -- 5. R3: a seat must be left
        if reg_util_pkg.seats_left(p_course_id) <= 0 then
            return 'COURSE FULL';
        end if;

        -- 6. R4: course level = the number in the code cut to hundreds
        --    (TRUNC with -2), e.g. CS501 -> 501 -> 500
        v_level := trunc(to_number(regexp_substr(v_code, '[0-9]+')), -2);

        if v_level = reg_constants_pkg.c_advanced_level
           and nvl(v_gpa, 0) < reg_constants_pkg.c_min_gpa_advanced then
            return 'GPA TOO LOW';
        end if;

        return 'OK';
    end can_enroll;

    -- ===========================================
    -- PUBLIC PROCEDURE: enroll_student (version 1: by course ID)
    -- Purpose : enrolls a student after all checks, or rejects
    -- Params  : p_student_id IN NUMBER, p_course_id IN NUMBER,
    --           p_message OUT VARCHAR2
    --           ('Enrolled: [name] in [code] ([semester])' or
    --            'Rejected: [reason]')
    -- Rules   : R1-R4 (can_enroll), R8 (log), R9 (no COMMIT)
    -- ===========================================
    procedure enroll_student(p_student_id in  number,
                             p_course_id  in  number,
                             p_message    out varchar2) is
        v_result varchar2(30);
        v_code   courses.course_code%type;
    begin
        v_result := can_enroll(p_student_id, p_course_id);

        if v_result = 'OK' then
            insert into enrollments
                (enrollment_id, student_id, course_id, enrollment_date, status)
            values
                (enrollment_seq.nextval, p_student_id, p_course_id, sysdate,
                 reg_constants_pkg.c_enrollment_active);

            select course_code into v_code
            from courses
            where course_id = p_course_id;

            log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id,
                       'Enrolled in ' || v_code);
            g_enrolled := g_enrolled + 1;

            p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                         || ' in ' || v_code || ' (' || g_semester || ')';
        else
            log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id,
                       p_course_id, v_result);
            g_enroll_rejected := g_enroll_rejected + 1;

            p_message := 'Rejected: ' || v_result;
        end if;
    end enroll_student;

    -- ===========================================
    -- PUBLIC PROCEDURE: enroll_student (version 2: by course code)
    -- Purpose : finds the course ID from the code (e.g. 'CS202') and
    --           calls version 1, so the enrollment logic exists once
    -- Params  : p_student_id IN NUMBER, p_course_code IN VARCHAR2,
    --           p_message OUT VARCHAR2
    -- Rules   : R1-R4, R8, R9 (through version 1)
    -- ===========================================
    procedure enroll_student(p_student_id  in  number,
                             p_course_code in  varchar2,
                             p_message     out varchar2) is
        v_course_id courses.course_id%type;
    begin
        -- inner block: only the lookup is protected by this handler
        begin
            select course_id into v_course_id
            from courses
            where upper(course_code) = upper(trim(p_course_code));
        exception
            when no_data_found then
                log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id,
                           null, 'COURSE NOT FOUND: ' || p_course_code);
                g_enroll_rejected := g_enroll_rejected + 1;
                p_message := 'Rejected: COURSE NOT FOUND';
                return;
        end;

        -- NUMBER argument -> Oracle runs version 1 (named notation for clarity)
        enroll_student(p_student_id => p_student_id,
                       p_course_id  => v_course_id,
                       p_message    => p_message);
    end enroll_student;

    -- ===========================================
    -- PUBLIC PROCEDURE: record_score
    -- Purpose : validates, rounds and stores a score with its grade
    -- Params  : p_enrollment_id IN NUMBER, p_score IN NUMBER,
    --           p_message OUT VARCHAR2 ('Score saved: 87.5 (B)' or
    --           'Rejected: [reason]'); a rejected score is not changed
    -- Rules   : R5, R6 (via reg_util_pkg), R8, R9
    -- ===========================================
    procedure record_score(p_enrollment_id in  number,
                           p_score         in  number,
                           p_message       out varchar2) is
        v_student_id enrollments.student_id%type;
        v_course_id  enrollments.course_id%type;
        v_old_score  enrollments.score%type;
        v_new_score  number;
        v_grade      varchar2(1);
    begin
        -- 1. the enrollment must exist
        begin
            select student_id, course_id, score
            into   v_student_id, v_course_id, v_old_score
            from   enrollments
            where  enrollment_id = p_enrollment_id;
        exception
            when no_data_found then
                log_action(reg_constants_pkg.c_act_score_rejected, null, null,
                           'Enrollment ' || p_enrollment_id || ' not found');
                g_scores_rejected := g_scores_rejected + 1;
                p_message := 'Rejected: ENROLLMENT NOT FOUND';
                return;
        end;

        -- 2. R5: the score must be inside the range
        if p_score is null
           or p_score < reg_constants_pkg.c_score_min
           or p_score > reg_constants_pkg.c_score_max then
            log_action(reg_constants_pkg.c_act_score_rejected, v_student_id, v_course_id,
                       'Score ' || nvl(to_char(p_score), 'NULL')
                       || ' outside range for enrollment ' || p_enrollment_id);
            g_scores_rejected := g_scores_rejected + 1;
            p_message := 'Rejected: SCORE OUT OF RANGE ('
                         || reg_constants_pkg.c_score_min || '-'
                         || reg_constants_pkg.c_score_max || ')';
            return;
        end if;

        -- 3. R5 rounding and R6 grade, then store both
        v_new_score := reg_util_pkg.round_score(p_score);
        v_grade     := reg_util_pkg.letter_grade(v_new_score);

        update enrollments
        set    score = v_new_score,
               grade = v_grade
        where  enrollment_id = p_enrollment_id;

        log_action(reg_constants_pkg.c_act_score, v_student_id, v_course_id,
                   'Enrollment ' || p_enrollment_id || ': '
                   || nvl(to_char(v_old_score), 'none') || ' -> '
                   || v_new_score || ' (' || v_grade || ')');
        g_scores_saved := g_scores_saved + 1;

        p_message := 'Score saved: ' || to_char(v_new_score, 'FM990.0')
                     || ' (' || v_grade || ')';
    end record_score;

    -- ===========================================
    -- PUBLIC PROCEDURE: recalculate_gpa
    -- Purpose : recalculates and stores a student's GPA
    -- Params  : p_student_id IN NUMBER,
    --           p_old_gpa OUT NUMBER (GPA before), p_new_gpa OUT NUMBER
    --           (GPA after; both NULL if the student does not exist)
    -- Rules   : R7 (avg / 25, 2 decimals, max 4.00, only when at least
    --           one course is graded), R8 (log only a real change), R9
    -- ===========================================
    procedure recalculate_gpa(p_student_id in  number,
                              p_old_gpa    out number,
                              p_new_gpa    out number) is
        v_avg    number;
        v_graded number;
    begin
        -- 1. current GPA (student must exist)
        begin
            select gpa into p_old_gpa
            from students
            where student_id = p_student_id;
        exception
            when no_data_found then
                p_old_gpa := null;
                p_new_gpa := null;
                return;
        end;

        -- 2. average of the graded scores; COUNT(score) skips NULL scores
        select avg(score), count(score)
        into   v_avg, v_graded
        from   enrollments
        where  student_id = p_student_id;

        -- R7: nothing graded -> GPA stays as it is
        if v_graded = 0 then
            p_new_gpa := p_old_gpa;
            return;
        end if;

        -- 3. R7 formula, capped at the maximum
        p_new_gpa := least(round(v_avg / reg_constants_pkg.c_gpa_divisor,
                                 reg_constants_pkg.c_gpa_decimals),
                           reg_constants_pkg.c_gpa_max);

        -- 4. store and log only when it really changed
        if p_old_gpa is null or p_new_gpa <> p_old_gpa then
            update students
            set    gpa = p_new_gpa
            where  student_id = p_student_id;

            log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, null,
                       'GPA ' || nvl(to_char(p_old_gpa, 'FM0.00'), 'none')
                       || ' -> ' || to_char(p_new_gpa, 'FM0.00'));
            g_gpa_updates := g_gpa_updates + 1;
        end if;
    end recalculate_gpa;

    -- ===========================================
    -- PUBLIC PROCEDURE: print_session_summary
    -- Purpose : prints the session counters and the session start time
    -- Params  : none
    -- Rules   : none (reads package state only, writes nothing)
    -- ===========================================
    procedure print_session_summary is
    begin
        dbms_output.put_line('=== Registrar session summary ===');
        dbms_output.put_line('Session started : '
                             || to_char(g_session_start, 'YYYY-MM-DD HH24:MI:SS'));
        dbms_output.put_line('Semester        : ' || g_semester);
        dbms_output.put_line('Enrolled '          || g_enrolled
                             || ', Rejected '        || g_enroll_rejected
                             || ', Scores saved '    || g_scores_saved
                             || ', Scores rejected ' || g_scores_rejected
                             || ', GPA updates '     || g_gpa_updates);
    end print_session_summary;

    -- ===========================================
    -- PUBLIC PROCEDURE: reset_session
    -- Purpose : sets all session counters back to zero
    -- Params  : none
    -- Rules   : none (package state only, no table changes)
    -- ===========================================
    procedure reset_session is
    begin
        g_enrolled        := 0;
        g_enroll_rejected := 0;
        g_scores_saved    := 0;
        g_scores_rejected := 0;
        g_gpa_updates     := 0;
        dbms_output.put_line('Session counters reset to 0');
    end reset_session;

-- =====================================================================
-- INITIALIZATION SECTION: runs once per session, the first time any
-- element of the package is used in that session
-- =====================================================================
begin
    g_session_start := systimestamp;

    -- current semester = the semester most courses are offered in
    begin
        select semester into g_semester
        from (select semester
              from courses
              group by semester
              order by count(*) desc, semester desc)
        where rownum = 1;
    exception
        when no_data_found then
            g_semester := 'unknown semester';
    end;

    dbms_output.put_line('registrar_pkg loaded for ' || g_semester);
end registrar_pkg;
/

-- ===========================================
-- TEST 1: spec and body compiled
-- ===========================================
select object_name, object_type, status
from user_objects
where object_name = 'REGISTRAR_PKG'
order by object_type;

-- ===========================================
-- TEST 2: smoke test of every public routine (undone by ROLLBACK)
-- The first call in the session also fires the initialization section.
-- ===========================================
declare
    v_msg    varchar2(400);
    v_enr_id number;
    v_old    number;
    v_new    number;
begin
    registrar_pkg.reset_session;

    registrar_pkg.enroll_student(1010, 103, v_msg);         -- by ID
    dbms_output.put_line('1010 -> 103     : ' || v_msg);

    registrar_pkg.enroll_student(1001, 'cs101', v_msg);     -- by code
    dbms_output.put_line('1001 -> cs101   : ' || v_msg);

    registrar_pkg.enroll_student(1030, 'XX999', v_msg);     -- unknown code
    dbms_output.put_line('1030 -> XX999   : ' || v_msg);

    registrar_pkg.enroll_student(9999, 101, v_msg);         -- unknown student
    dbms_output.put_line('9999 -> 101     : ' || v_msg);

    -- the new enrollment's ID is looked up, never typed
    select enrollment_id into v_enr_id
    from enrollments
    where student_id = 1010 and course_id = 103;

    registrar_pkg.record_score(v_enr_id, 87.3, v_msg);
    dbms_output.put_line('score 87.3      : ' || v_msg);

    registrar_pkg.record_score(5, 105, v_msg);
    dbms_output.put_line('score 105       : ' || v_msg);

    registrar_pkg.recalculate_gpa(1010, v_old, v_new);
    dbms_output.put_line('GPA 1010        : ' || to_char(v_old, 'FM0.00')
                         || ' -> ' || to_char(v_new, 'FM0.00'));

    registrar_pkg.print_session_summary;
end;
/

rollback;

-- ===========================================
-- TEST 3 (for README question 2): call the package again in the SAME
-- session. Compare with the output above: is "registrar_pkg loaded"
-- printed again? Then disconnect, reconnect and run this block again.
-- ===========================================
begin
    registrar_pkg.print_session_summary;
end;
/