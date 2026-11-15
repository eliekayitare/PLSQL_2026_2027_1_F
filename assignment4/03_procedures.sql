-- procedure: pr_log_action
-- purpose: insert a registrar audit log entry.
-- params: p_action in varchar2; p_student_id in students.student_id%type; p_course_id in courses.course_id%type default null; p_details in varchar2 default null
-- returns: none
-- rules: r8, r9
-- author: davy karl karuranga | id: 29197
create or replace procedure pr_log_action(
    p_action in varchar2,
    p_student_id in students.student_id%type,
    p_course_id in courses.course_id%type default null,
    p_details in varchar2 default null
) is
begin
    insert into registrar_log (log_id, action, student_id, course_id, details)
    values (registrar_log_seq.nextval, p_action, p_student_id, p_course_id, p_details);
end;
/

-- procedure: pr_round_score
-- purpose: round a score to the nearest half-point.
-- params: p_score in out number
-- returns: rounded value through p_score
-- rules: r5, r9
-- author: davy karl karuranga | id: 29197
create or replace procedure pr_round_score(p_score in out number) is
begin
    p_score := round(p_score * 2) / 2;
end;
/

declare
    v_score number := 87.3;
begin
    pr_round_score(v_score);
    dbms_output.put_line('Rounded score: ' || v_score);
end;
/

-- procedure: pr_enroll_student
-- purpose: enroll a student or report and log rejection.
-- params: p_student_id in students.student_id%type; p_course_id in courses.course_id%type; p_message out varchar2
-- returns: message through p_message
-- rules: r1, r2, r3, r4, r8, r9
-- author: davy karl karuranga | id: 29197
create or replace procedure pr_enroll_student(
    p_student_id in students.student_id%type,
    p_course_id in courses.course_id%type,
    p_message out varchar2
) is
    v_reason varchar2(100);
    v_code courses.course_code%type;
begin
    v_reason := fn_can_enroll(p_student_id, p_course_id);
    if v_reason = 'OK' then
        select course_code into v_code from courses where course_id = p_course_id;
        insert into enrollments (enrollment_id, student_id, course_id, enrollment_date, status, grade, score)
        values (enrollment_seq.nextval, p_student_id, p_course_id, sysdate, 'Active', null, null);
        pr_log_action('ENROLL', p_student_id, p_course_id, 'Student enrolled');
        p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
    else
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_reason);
        p_message := 'Rejected: ' || v_reason;
    end if;
end;
/

-- procedure: pr_record_score
-- purpose: validate, round, save and log a score.
-- params: p_enrollment_id in enrollments.enrollment_id%type; p_score in number; p_message out varchar2
-- returns: message through p_message
-- rules: r5, r6, r8, r9
-- author: davy karl karuranga | id: 29197
create or replace procedure pr_record_score(
    p_enrollment_id in enrollments.enrollment_id%type,
    p_score in number,
    p_message out varchar2
) is
    v_score number := p_score;
    v_old_score enrollments.score%type;
    v_student_id enrollments.student_id%type;
    v_course_id enrollments.course_id%type;
    v_grade varchar2(1);
begin
    begin
        select student_id, course_id, score into v_student_id, v_course_id, v_old_score
        from enrollments where enrollment_id = p_enrollment_id;
    exception
        when no_data_found then
            pr_log_action('SCORE_REJECTED', null, null, 'Enrollment not found: ' || p_enrollment_id);
            p_message := 'Rejected: ENROLLMENT NOT FOUND';
            return;
    end;
    if v_score is null or v_score < 0 or v_score > 100 then
        pr_log_action('SCORE_REJECTED', v_student_id, v_course_id, 'Invalid score: ' || nvl(to_char(v_score), 'NULL'));
        p_message := 'Rejected: INVALID SCORE';
        return;
    end if;
    pr_round_score(v_score);
    v_grade := fn_letter_grade(v_score);
    update enrollments set score = v_score, grade = v_grade
    where enrollment_id = p_enrollment_id;
    if sql%rowcount = 0 then
        pr_log_action('SCORE_REJECTED', v_student_id, v_course_id, 'Enrollment not found: ' || p_enrollment_id);
        p_message := 'Rejected: ENROLLMENT NOT FOUND';
    else
        pr_log_action('SCORE', v_student_id, v_course_id,
                      'Old score: ' || nvl(to_char(v_old_score), 'NULL') || '; New score: ' || v_score);
        p_message := 'Score saved: ' || to_char(v_score) || ' (' || v_grade || ')';
    end if;
end;
/

-- procedure: pr_recalculate_gpa
-- purpose: update gpa only when graded scores exist and value changes.
-- params: p_student_id in students.student_id%type; p_old_gpa out number; p_new_gpa out number
-- returns: old and new gpa through out parameters
-- rules: r7, r8, r9
-- author: davy karl karuranga | id: 29197
create or replace procedure pr_recalculate_gpa(
    p_student_id in students.student_id%type,
    p_old_gpa out number,
    p_new_gpa out number
) is
    v_average number;
begin
    select gpa into p_old_gpa from students where student_id = p_student_id;
    v_average := fn_student_average(p_student_id);
    p_new_gpa := p_old_gpa;
    if v_average is not null then
        p_new_gpa := round(least(4, v_average / 25), 2);
        if p_old_gpa is null or p_new_gpa <> p_old_gpa then
            update students set gpa = p_new_gpa where student_id = p_student_id;
            pr_log_action('GPA_UPDATE', p_student_id, null,
                          'Old GPA: ' || nvl(to_char(p_old_gpa), 'NULL') || '; New GPA: ' || p_new_gpa);
        end if;
    end if;
exception
    when no_data_found then
        p_old_gpa := null;
        p_new_gpa := null;
end;
/
