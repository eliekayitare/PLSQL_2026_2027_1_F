-- package: registrar_pkg
-- purpose: enrollment, scores, gpa and session state
-- public: enroll_student (id/code), record_score, recalculate_gpa, print_session_summary, reset_session
-- private: can_enroll, log_action, counters, session start and semester
-- author: davy karl karuranga | id: 29197
create or replace package registrar_pkg is
    procedure enroll_student(p_student_id in number, p_course_id in number, p_message out varchar2);
    procedure enroll_student(p_student_id in number, p_course_code in varchar2, p_message out varchar2);
    procedure record_score(p_enrollment_id in number, p_score in number, p_message out varchar2);
    procedure recalculate_gpa(p_student_id in number, p_old_gpa out number, p_new_gpa out number);
    procedure print_session_summary;
    procedure reset_session;
end registrar_pkg;
/

create or replace package body registrar_pkg is
    v_enrolled number := 0;
    v_enroll_rejected number := 0;
    v_scores_saved number := 0;
    v_scores_rejected number := 0;
    v_gpas_updated number := 0;
    v_started timestamp;
    v_semester courses.semester%type;

    -- procedure: log_action (private)
    -- purpose: write one registrar event
    -- params: p_action in varchar2, p_student_id in number, p_course_id in number, p_details in varchar2
    -- rules: r8, r9
    procedure log_action(p_action in varchar2, p_student_id in number,
                         p_course_id in number, p_details in varchar2) is
    begin
        insert into registrar_log(log_id, action, student_id, course_id, details)
        values(registrar_log_seq.nextval, p_action, p_student_id, p_course_id, p_details);
    end;

    -- function: can_enroll (private)
    -- purpose: check registration rules in the given order
    -- params: p_student_id in number, p_course_id in number
    -- rules: r1-r4
    function can_enroll(p_student_id in number, p_course_id in number) return varchar2 is
        v_status students.status%type;
        v_gpa students.gpa%type;
        v_code courses.course_code%type;
        v_count number;
    begin
        begin
            select status, gpa into v_status, v_gpa from students where student_id = p_student_id;
        exception when no_data_found then return 'STUDENT NOT FOUND'; end;
        if v_status is null or v_status <> reg_constants_pkg.c_student_active then
            return 'STUDENT NOT ACTIVE';
        end if;
        begin
            select course_code into v_code from courses where course_id = p_course_id;
        exception when no_data_found then return 'COURSE NOT FOUND'; end;
        select count(*) into v_count from enrollments
        where student_id = p_student_id and course_id = p_course_id;
        if v_count > 0 then return 'ALREADY ENROLLED'; end if;
        if reg_util_pkg.seats_left(p_course_id) <= 0 then return 'COURSE FULL'; end if;
        if regexp_substr(v_code, '[0-9]') = reg_constants_pkg.c_level_500
           and (v_gpa is null or v_gpa < reg_constants_pkg.c_min_level_500_gpa) then
            return 'GPA TOO LOW';
        end if;
        return 'OK';
    end;

    -- procedure: enroll_student (course id)
    -- purpose: enroll or reject and log the outcome
    -- params: p_student_id in number, p_course_id in number, p_message out varchar2
    -- rules: r1-r4, r8-r9
    procedure enroll_student(p_student_id in number, p_course_id in number,
                             p_message out varchar2) is
        v_reason varchar2(100);
        v_code courses.course_code%type;
        v_course_semester courses.semester%type;
    begin
        v_reason := can_enroll(p_student_id, p_course_id);
        if v_reason = 'OK' then
            select course_code, semester into v_code, v_course_semester
            from courses where course_id = p_course_id;
            insert into enrollments(enrollment_id, student_id, course_id, enrollment_date,
                                    status, grade, score)
            values(enrollment_seq.nextval, p_student_id, p_course_id, sysdate,
                   reg_constants_pkg.c_enrollment_active, null, null);
            log_action(reg_constants_pkg.c_log_enroll, p_student_id, p_course_id, 'Student enrolled');
            v_enrolled := v_enrolled + 1;
            p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id) ||
                         ' in ' || v_code || ' (' || nvl(v_course_semester, v_semester) || ')';
        else
            log_action(reg_constants_pkg.c_log_enroll_rejected, p_student_id, p_course_id, v_reason);
            v_enroll_rejected := v_enroll_rejected + 1;
            p_message := 'Rejected: ' || v_reason;
        end if;
    end;

    -- procedure: enroll_student (course code)
    -- purpose: find the id then use the id version
    -- params: p_student_id in number, p_course_code in varchar2, p_message out varchar2
    -- rules: r1-r4, r8-r9
    procedure enroll_student(p_student_id in number, p_course_code in varchar2,
                             p_message out varchar2) is
        v_course_id courses.course_id%type;
    begin
        begin
            select course_id into v_course_id from courses where course_code = p_course_code;
        exception
            when no_data_found then
                log_action(reg_constants_pkg.c_log_enroll_rejected, p_student_id,
                           null, 'COURSE NOT FOUND: ' || p_course_code);
                v_enroll_rejected := v_enroll_rejected + 1;
                p_message := 'Rejected: COURSE NOT FOUND';
                return;
        end;
        enroll_student(p_student_id, v_course_id, p_message);
    end;

    -- procedure: record_score
    -- purpose: validate, round, grade, save and log a score
    -- params: p_enrollment_id in number, p_score in number, p_message out varchar2
    -- rules: r5-r6, r8-r9
    procedure record_score(p_enrollment_id in number, p_score in number,
                           p_message out varchar2) is
        v_student_id enrollments.student_id%type;
        v_course_id enrollments.course_id%type;
        v_old enrollments.score%type;
        v_score number;
        v_grade varchar2(1);
    begin
        begin
            select student_id, course_id, score into v_student_id, v_course_id, v_old
            from enrollments where enrollment_id = p_enrollment_id;
        exception
            when no_data_found then
                log_action(reg_constants_pkg.c_log_score_rejected, null, null,
                           'Enrollment not found: ' || p_enrollment_id);
                v_scores_rejected := v_scores_rejected + 1;
                p_message := 'Rejected: ENROLLMENT NOT FOUND';
                return;
        end;
        if p_score is null or p_score < reg_constants_pkg.c_score_min
           or p_score > reg_constants_pkg.c_score_max then
            log_action(reg_constants_pkg.c_log_score_rejected, v_student_id, v_course_id,
                       'Invalid score: ' || nvl(to_char(p_score), 'NULL'));
            v_scores_rejected := v_scores_rejected + 1;
            p_message := 'Rejected: INVALID SCORE';
            return;
        end if;
        v_score := reg_util_pkg.round_score(p_score);
        v_grade := reg_util_pkg.letter_grade(v_score);
        update enrollments set score = v_score, grade = v_grade where enrollment_id = p_enrollment_id;
        log_action(reg_constants_pkg.c_log_score, v_student_id, v_course_id,
                   'Old score: ' || nvl(to_char(v_old), 'NULL') || '; New score: ' || v_score);
        v_scores_saved := v_scores_saved + 1;
        p_message := 'Score saved: ' || to_char(v_score) || ' (' || v_grade || ')';
    end;

    -- procedure: recalculate_gpa
    -- purpose: update gpa from graded scores when needed
    -- params: p_student_id in number, p_old_gpa out number, p_new_gpa out number
    -- rules: r7-r9
    procedure recalculate_gpa(p_student_id in number, p_old_gpa out number,
                              p_new_gpa out number) is
        v_average number;
    begin
        select gpa into p_old_gpa from students where student_id = p_student_id;
        select avg(score) into v_average from enrollments
        where student_id = p_student_id and score is not null;
        p_new_gpa := p_old_gpa;
        if v_average is not null then
            p_new_gpa := round(least(reg_constants_pkg.c_gpa_max,
                             v_average / reg_constants_pkg.c_gpa_divisor), 2);
            if p_old_gpa is null or p_new_gpa <> p_old_gpa then
                update students set gpa = p_new_gpa where student_id = p_student_id;
                log_action(reg_constants_pkg.c_log_gpa_update, p_student_id, null,
                           'Old GPA: ' || nvl(to_char(p_old_gpa), 'NULL') ||
                           '; New GPA: ' || p_new_gpa);
                v_gpas_updated := v_gpas_updated + 1;
            end if;
        end if;
    exception
        when no_data_found then
            p_old_gpa := null;
            p_new_gpa := null;
    end;

    -- procedure: print_session_summary
    -- purpose: print private session counters and start time
    -- params: none; rules: r9
    procedure print_session_summary is
    begin
        dbms_output.put_line('Session started: ' || to_char(v_started, 'YYYY-MM-DD HH24:MI:SS'));
        dbms_output.put_line('Enrolled: ' || v_enrolled);
        dbms_output.put_line('Rejected: ' || v_enroll_rejected);
        dbms_output.put_line('Scores saved: ' || v_scores_saved);
        dbms_output.put_line('Scores rejected: ' || v_scores_rejected);
        dbms_output.put_line('GPA updates: ' || v_gpas_updated);
    end;

    -- procedure: reset_session
    -- purpose: clear counters without changing database rows
    -- params: none; rules: r9
    procedure reset_session is
    begin
        v_enrolled := 0;
        v_enroll_rejected := 0;
        v_scores_saved := 0;
        v_scores_rejected := 0;
        v_gpas_updated := 0;
    end;

begin
    v_started := systimestamp;
    select max(semester) into v_semester from courses where semester is not null;
    dbms_output.put_line('registrar_pkg loaded for ' || nvl(v_semester, 'Unknown semester'));
end registrar_pkg;
/
