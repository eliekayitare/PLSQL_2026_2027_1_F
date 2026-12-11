-- =====================================================================
-- 05_scores.sql : business rules for scores (package pkg_scores + 2 triggers)
-- =====================================================================

-- pkg_scores is the only entry point for adding, changing or removing a score.
-- Every score rule lives in pr_validate. The package and the trigger trg_scores_rules
-- both call it, so the same rules apply from the website and from direct SQL.

create or replace package pkg_scores as
    -- error codes: 20201 invalid score or day, 20202 not enrolled, 20203 after unregistering,
    --              20204 after course end, 20205 duplicate score, 20206 not found
    e_invalid_score exception; pragma exception_init(e_invalid_score, -20201);
    e_not_enrolled exception; pragma exception_init(e_not_enrolled, -20202);
    e_after_unreg exception; pragma exception_init(e_after_unreg, -20203);
    e_after_end exception; pragma exception_init(e_after_end, -20204);
    e_duplicate exception; pragma exception_init(e_duplicate, -20205);
    e_not_found exception; pragma exception_init(e_not_found, -20206);

    procedure pr_validate(p_assessment_id number, p_student_id number, p_submitted_day number, p_score number);
    procedure pr_add_score(p_user varchar2, p_assessment_id number, p_student_id number, p_submitted_day number, p_score number, p_is_banked number default 0);
    procedure pr_update_score(p_user varchar2, p_assessment_id number, p_student_id number, p_new_score number, p_new_day number default null);
    procedure pr_delete_score(p_user varchar2, p_assessment_id number, p_student_id number);
    function fn_actor return varchar2;
end pkg_scores;
/

create or replace package body pkg_scores as

    -- App user running the current action. The audit trigger reads it (NULL = direct SQL).
    g_actor varchar2(50);

    -- Returns the app user of the current action, so the trigger can record who did it
    function fn_actor return varchar2 is
    begin
        return g_actor;
    end fn_actor;

    -- Checks every score rule and raises a clear error for the first one that is broken
    procedure pr_validate(p_assessment_id number, p_student_id number, p_submitted_day number, p_score number) is
        v_cp number;
        v_len number;
        v_unreg number;
    begin
        if p_score is null or p_score < 0 or p_score > 100 then
            raise_application_error(-20201, 'Score must be between 0 and 100');
        end if;
        if p_submitted_day is null then
            raise_application_error(-20201, 'Submission day is required');
        end if;

        -- the assessment tells us which presentation the score belongs to
        begin
            select a.course_pres_id, cp.length_days into v_cp, v_len
            from assessments a
            join course_presentations cp on cp.course_pres_id = a.course_pres_id
            where a.assessment_id = p_assessment_id;
        exception when no_data_found then
            raise_application_error(-20206, 'Assessment not found: ' || p_assessment_id);
        end;

        -- rule: the student must be enrolled in that presentation
        begin
            select unreg_day into v_unreg
            from enrollments
            where student_id = p_student_id and course_pres_id = v_cp;
        exception when no_data_found then
            raise_application_error(-20202, 'Student ' || p_student_id || ' is not enrolled in the presentation of assessment ' || p_assessment_id);
        end;

        -- rule: no submission after the student unregistered
        if v_unreg is not null and p_submitted_day > v_unreg then
            raise_application_error(-20203, 'Submission on day ' || p_submitted_day || ' is after the student unregistered (day ' || v_unreg || ')');
        end if;

        -- rule: no submission after the course ended
        if p_submitted_day > v_len then
            raise_application_error(-20204, 'Submission on day ' || p_submitted_day || ' is after the course ended (day ' || v_len || ')');
        end if;
    end pr_validate;

    -- Adds a score. Allowed for admin and teacher. The trigger runs pr_validate on the insert.
    procedure pr_add_score(p_user varchar2, p_assessment_id number, p_student_id number, p_submitted_day number, p_score number, p_is_banked number default 0) is
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN,TEACHER');
        g_actor := p_user;
        begin
            insert into scores(assessment_id, student_id, submitted_day, is_banked, score)
            values (p_assessment_id, p_student_id, p_submitted_day, nvl(p_is_banked, 0), p_score);
        exception when dup_val_on_index then
            raise_application_error(-20205, 'A score already exists for student ' || p_student_id || ' on assessment ' || p_assessment_id);
        end;
        g_actor := null;
    exception when others then
        g_actor := null;   -- never leave the actor set after a failed action
        raise;
    end pr_add_score;

    -- Changes the score (and optionally the submission day). Allowed for admin and teacher.
    procedure pr_update_score(p_user varchar2, p_assessment_id number, p_student_id number, p_new_score number, p_new_day number default null) is
        v_n number;
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN,TEACHER');
        g_actor := p_user;
        update scores
        set score = p_new_score,
            submitted_day = nvl(p_new_day, submitted_day)
        where assessment_id = p_assessment_id and student_id = p_student_id;
        v_n := sql%rowcount;
        if v_n = 0 then
            raise_application_error(-20206, 'No score found for student ' || p_student_id || ' on assessment ' || p_assessment_id);
        end if;
        g_actor := null;
    exception when others then
        g_actor := null;
        raise;
    end pr_update_score;

    -- Deletes a score. Only an admin may do this.
    procedure pr_delete_score(p_user varchar2, p_assessment_id number, p_student_id number) is
        v_n number;
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN');
        g_actor := p_user;
        delete from scores
        where assessment_id = p_assessment_id and student_id = p_student_id;
        v_n := sql%rowcount;
        if v_n = 0 then
            raise_application_error(-20206, 'No score found for student ' || p_student_id || ' on assessment ' || p_assessment_id);
        end if;
        g_actor := null;
    exception when others then
        g_actor := null;
        raise;
    end pr_delete_score;

end pkg_scores;
/

-- Trigger (automatic action: blocks a rule-breaking score, even from direct SQL)
create or replace trigger trg_scores_rules
before insert or update of assessment_id, student_id, submitted_day, score on scores
for each row
begin
    pkg_scores.pr_validate(:new.assessment_id, :new.student_id, :new.submitted_day, :new.score);
end trg_scores_rules;
/

-- Trigger (history): records who changed a score, the old and new values, and when
create or replace trigger trg_scores_audit
after insert or update or delete on scores
for each row
begin
    if inserting then
        insert into audit_log(user_id, action_type, table_name, record_id, new_value, details)
        values (pkg_security.fn_user_id(pkg_scores.fn_actor), 'INSERT', 'SCORES',
                :new.assessment_id || '/' || :new.student_id,
                'score=' || :new.score || ', day=' || :new.submitted_day,
                nvl2(pkg_scores.fn_actor, 'By ' || pkg_scores.fn_actor, 'Direct SQL change'));
    elsif updating then
        insert into audit_log(user_id, action_type, table_name, record_id, old_value, new_value, details)
        values (pkg_security.fn_user_id(pkg_scores.fn_actor), 'UPDATE', 'SCORES',
                :new.assessment_id || '/' || :new.student_id,
                'score=' || :old.score || ', day=' || :old.submitted_day,
                'score=' || :new.score || ', day=' || :new.submitted_day,
                nvl2(pkg_scores.fn_actor, 'By ' || pkg_scores.fn_actor, 'Direct SQL change'));
    else
        insert into audit_log(user_id, action_type, table_name, record_id, old_value, details)
        values (pkg_security.fn_user_id(pkg_scores.fn_actor), 'DELETE', 'SCORES',
                :old.assessment_id || '/' || :old.student_id,
                'score=' || :old.score || ', day=' || :old.submitted_day,
                nvl2(pkg_scores.fn_actor, 'By ' || pkg_scores.fn_actor, 'Direct SQL change'));
    end if;
end trg_scores_audit;
/

select name, type, line, text from user_errors order by name, sequence;   -- expect no rows

-- Tests: everything is rolled back at the end. DENIED rows stay (autonomous transaction).
set serveroutput on
declare
    v_stu number;
    v_asm number;
    v_asm_other number;
    v_stu_u number;
    v_asm_u number;
    v_unreg number;

    -- prints one test result line
    procedure show(p_label varchar2, p_msg varchar2) is
    begin
        dbms_output.put_line(p_label || ' -> ' || p_msg);
    end show;
begin
    -- test data 1: an active student with no score yet on an assessment of their presentation
    select e.student_id, a.assessment_id into v_stu, v_asm
    from enrollments e
    join assessments a on a.course_pres_id = e.course_pres_id
    where e.unreg_day is null
      and not exists (select 1 from scores s where s.assessment_id = a.assessment_id and s.student_id = e.student_id)
      and rownum = 1;

    -- test data 2: an assessment from a presentation this student is not enrolled in
    select a.assessment_id into v_asm_other
    from assessments a
    where not exists (select 1 from enrollments e where e.student_id = v_stu and e.course_pres_id = a.course_pres_id)
      and rownum = 1;

    -- test data 3: a student who unregistered (day 0 or later) with no score on one of their assessments
    select e.student_id, a.assessment_id, e.unreg_day into v_stu_u, v_asm_u, v_unreg
    from enrollments e
    join assessments a on a.course_pres_id = e.course_pres_id
    where e.unreg_day >= 0
      and not exists (select 1 from scores s where s.assessment_id = a.assessment_id and s.student_id = e.student_id)
      and rownum = 1;

    begin
        pkg_scores.pr_add_score('teacher1', v_asm, v_stu, 10, 150);
        show('1 score of 150          ', 'NO ERROR');
    exception when others then show('1 score of 150          ', sqlerrm); end;

    begin
        pkg_scores.pr_add_score('teacher1', v_asm_other, v_stu, 10, 60);
        show('2 not enrolled          ', 'NO ERROR');
    exception when others then show('2 not enrolled          ', sqlerrm); end;

    begin
        pkg_scores.pr_add_score('teacher1', v_asm_u, v_stu_u, v_unreg + 5, 60);
        show('3 after unregistering   ', 'NO ERROR');
    exception when others then show('3 after unregistering   ', sqlerrm); end;

    begin
        pkg_scores.pr_add_score('teacher1', v_asm, v_stu, 5000, 60);
        show('4 after course end      ', 'NO ERROR');
    exception when others then show('4 after course end      ', sqlerrm); end;

    begin
        pkg_scores.pr_add_score('teacher1', v_asm, v_stu, 10, 72);
        show('5 valid score           ', 'OK');
    exception when others then show('5 valid score           ', sqlerrm); end;

    begin
        pkg_scores.pr_add_score('teacher1', v_asm, v_stu, 11, 75);
        show('6 duplicate             ', 'NO ERROR');
    exception when others then show('6 duplicate             ', sqlerrm); end;

    begin
        pkg_scores.pr_update_score('teacher1', v_asm, v_stu, 80);
        show('7 update to 80          ', 'OK');
    exception when others then show('7 update to 80          ', sqlerrm); end;

    begin
        pkg_scores.pr_add_score('student1', v_asm_u, v_stu_u, 1, 50);
        show('8 student adds a score  ', 'NO ERROR');
    exception when others then show('8 student adds a score  ', sqlerrm); end;

    begin
        pkg_scores.pr_delete_score('teacher1', v_asm, v_stu);
        show('9 teacher deletes       ', 'NO ERROR');
    exception when others then show('9 teacher deletes       ', sqlerrm); end;

    begin
        pkg_scores.pr_delete_score('admin', v_asm, v_stu);
        show('10 admin deletes        ', 'OK');
    exception when others then show('10 admin deletes        ', sqlerrm); end;

    -- direct SQL (no app user): the trigger still blocks the broken rule
    begin
        insert into scores(assessment_id, student_id, submitted_day, score) values (v_asm, v_stu, 10, 150);
        show('11 direct SQL, score 150', 'NO ERROR');
    exception when others then show('11 direct SQL, score 150', sqlerrm); end;

    -- the history written by the audit trigger for the score above
    for r in (select action_type, old_value, new_value, details
              from audit_log
              where table_name = 'SCORES' and record_id = v_asm || '/' || v_stu
              order by log_id) loop
        dbms_output.put_line('history: ' || r.action_type || ' | ' || r.old_value || ' | ' || r.new_value || ' | ' || r.details);
    end loop;
end;
/
rollback;
