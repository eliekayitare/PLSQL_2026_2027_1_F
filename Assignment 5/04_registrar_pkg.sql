
-- ====================================================================
-- package : registrar_pkg
-- purpose : enrollment, scores and gpa (r1-r9)
-- private : can_enroll, log_action, session counters, start time, current semester foundin the package body only
-- public  : enroll_student (2 versions), record_score, recalculate_gpa, print_session_summary, reset_session
-- author  : Umulisa Rugira Cynthia | id: 29581
-- ====================================================================
----------3.1-------
create or replace package registrar_pkg as

    procedure enroll_student(
        p_student_id in number,
        p_course_id in number,
        p_message out varchar2
    );

    procedure enroll_student(
        p_student_id in number,
        p_course_code in varchar2,
        p_message out varchar2
    );

    procedure record_score(
        p_enrollment_id in number,
        p_score in number,
        p_message out varchar2
    );

    procedure recalculate_gpa(
        p_student_id in number,
        p_old_gpa out number,
        p_new_gpa out number
    );
    procedure print_session_summary;
    procedure reset_session;
end registrar_pkg;
/
-------3.2----------
create or replace package body registrar_pkg as
  -- private session variables
    v_enrolled number := 0;
    v_rejected number := 0;
    v_scores_saved number := 0;
    v_scores_rejected number := 0;
    v_gpas_updated number := 0;
    v_start_time timestamp;
    v_current_semester courses.semester%type;

    -- private procedure: writes an action to the log table
    procedure log_action(
        p_action in varchar2,
        p_student_id in number,
        p_course_id in number,
        p_details in varchar2
    )
    is
    begin
        insert into registrar_log(
            log_id,
            action,
            student_id,
            course_id,
            details
        )
        values(
            registrar_log_seq.nextval,
            p_action,
            p_student_id,
            p_course_id,
            p_details
        );
    end log_action;

    -- private function: checks whether a student can enroll
    function can_enroll(
        p_student_id in number,
        p_course_id in number
    ) return varchar2
    is
        v_status students.status%type;
        v_gpa students.gpa%type;
        v_course_code courses.course_code%type;
        v_count number;
        v_seats number;
    begin
        -- check whether student exists
        begin
            select status, gpa
            into v_status, v_gpa
            from students
            where student_id = p_student_id;
        exception
            when no_data_found then
                return 'STUDENT NOT FOUND';
        end;

        -- check student status
        if v_status <> reg_constants_pkg.c_active_status then
            return 'STUDENT NOT ACTIVE';
        end if;

        -- check whether course exists
        begin
            select course_code
            into v_course_code
            from courses
            where course_id = p_course_id;
        exception
            when no_data_found then
                return 'COURSE NOT FOUND';
        end;

        -- check duplicate enrollment
        select count(*)
        into v_count
        from enrollments
        where student_id = p_student_id
        and course_id = p_course_id
        and status = reg_constants_pkg.c_active_status;

        if v_count > 0 then
            return 'ALREADY ENROLLED';
        end if;

        -- check available seats
        v_seats := reg_util_pkg.seats_left(p_course_id);

        if v_seats <= 0 then
            return 'COURSE FULL';
        end if;

        -- 500-level courses require gpa of at least 3.0
        if substr(v_course_code, 3, 1) = '5'
           and nvl(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 then
            return 'GPA TOO LOW';
        end if;

        return 'OK';
    end can_enroll;

----------3.3------------
    -- public procedure: enroll using course id
    procedure enroll_student(
        p_student_id in number,
        p_course_id in number,
        p_message out varchar2
    )
    is
        v_reason varchar2(100);
        v_course_code courses.course_code%type;
        v_name varchar2(200);
    begin
        v_reason := can_enroll(p_student_id, p_course_id);
        if v_reason = 'OK' then
            select course_code
            into v_course_code
            from courses
            where course_id = p_course_id;

            v_name := reg_util_pkg.student_name(p_student_id);

            insert into enrollments(
                enrollment_id,
                student_id,
                course_id,
                status
            )
            values(
                enrollment_seq.nextval,
                p_student_id,
                p_course_id,
                reg_constants_pkg.c_active_status
            );

            log_action(
                reg_constants_pkg.c_log_enroll,
                p_student_id,
                p_course_id,
                'student enrolled'
            );

            v_enrolled := v_enrolled + 1;

            p_message := 'Enrolled: ' || v_name ||
                         ' in ' || v_course_code ||
                         ' (' || v_current_semester || ')';

        else
            log_action(
                reg_constants_pkg.c_log_enroll_rejected,
                p_student_id,
                p_course_id,
                v_reason
            );

            v_rejected := v_rejected + 1;

            p_message := 'Rejected: ' || v_reason;
        end if;
    end enroll_student;

    -- public procedure: enroll using course code
    procedure enroll_student(
        p_student_id in number,
        p_course_code in varchar2,
        p_message out varchar2
    )
    is
        v_course_id number;
    begin
        begin
            select course_id
            into v_course_id
            from courses
            where course_code = p_course_code;
        exception
            when no_data_found then
                log_action(
                    reg_constants_pkg.c_log_enroll_rejected,
                    p_student_id,
                    null,
                    'COURSE NOT FOUND'
                );
                v_rejected := v_rejected + 1;
                p_message := 'Rejected: COURSE NOT FOUND';
                return;
        end;
        -- use the id version to avoid repeating enrollment logic
        enroll_student(
            p_student_id,
            v_course_id,
            p_message
        );
    end enroll_student;
    -- public procedure: record a student's score
    procedure record_score(
        p_enrollment_id in number,
        p_score in number,
        p_message out varchar2
    )
    is
        v_student_id number;
        v_course_id number;
        v_score number;
        v_grade varchar2(2);
    begin
        select student_id, course_id
        into v_student_id, v_course_id
        from enrollments
        where enrollment_id = p_enrollment_id;

        if p_score < reg_constants_pkg.c_min_score
           or p_score > reg_constants_pkg.c_max_score
           or p_score is null then

            log_action(
                reg_constants_pkg.c_log_score_rejected,
                v_student_id,
                v_course_id,
                'invalid score'
            );
            v_scores_rejected := v_scores_rejected + 1;
            p_message := 'Rejected: invalid score';
        else
            v_score := reg_util_pkg.round_score(p_score);
            v_grade := reg_util_pkg.letter_grade(v_score);

            update enrollments
            set score = v_score,
                grade = v_grade
            where enrollment_id = p_enrollment_id;

            log_action(
                reg_constants_pkg.c_log_score,
                v_student_id,
                v_course_id,
                'score saved: ' || v_score || ' (' || v_grade || ')'
            );

            v_scores_saved := v_scores_saved + 1;
            p_message := 'Score saved: ' || v_score ||
                         ' (' || v_grade || ')';
        end if;

    exception
        when no_data_found then
            v_scores_rejected := v_scores_rejected + 1;
            p_message := 'Rejected: enrollment not found';
    end record_score;

    -- public procedure: recalculate a student's gpa
    procedure recalculate_gpa(
        p_student_id in number,
        p_old_gpa out number,
        p_new_gpa out number
    )
    is
        v_average number;
        v_count number;
    begin
        select gpa
        into p_old_gpa
        from students
        where student_id = p_student_id;

        select count(*), avg(score)
        into v_count, v_average
        from enrollments
        where student_id = p_student_id
        and score is not null;

        if v_count > 0 then
            p_new_gpa := least(
                round(v_average / reg_constants_pkg.c_gpa_divisor, 2),
                reg_constants_pkg.c_max_gpa
            );

            update students
            set gpa = p_new_gpa
            where student_id = p_student_id;

            log_action(
                reg_constants_pkg.c_log_gpa_update,
                p_student_id,
                null,
                'gpa changed from ' || p_old_gpa ||
                ' to ' || p_new_gpa
            );
            v_gpas_updated := v_gpas_updated + 1;
        else
            p_new_gpa := p_old_gpa;
        end if;
    end recalculate_gpa;

    ----------3.4---------
    -- prints the current session summary
    procedure print_session_summary
    is
    begin
        dbms_output.put_line('session started: ' || v_start_time);
        dbms_output.put_line('students enrolled: ' || v_enrolled);
        dbms_output.put_line('enrollments rejected: ' || v_rejected);
        dbms_output.put_line('scores saved: ' || v_scores_saved);
        dbms_output.put_line('scores rejected: ' || v_scores_rejected);
        dbms_output.put_line('gpas updated: ' || v_gpas_updated);
    end print_session_summary;

    -- resets all session counters
    procedure reset_session
    is
    begin
        v_enrolled := 0;
        v_rejected := 0;
        v_scores_saved := 0;
        v_scores_rejected := 0;
        v_gpas_updated := 0;

        dbms_output.put_line('session counters reset.');
    end reset_session;
    
-- package initialization section
begin
    v_start_time := systimestamp;
    select max(semester)
    into v_current_semester
    from courses;
    dbms_output.put_line(
        'registrar_pkg loaded for ' || v_current_semester
    );
end registrar_pkg;
/