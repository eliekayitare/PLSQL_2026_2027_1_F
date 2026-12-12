-- 99_demo.sql : the video demo, in the order of the instructor's demo (14 steps)
-- Run as DROPOUT_APP in SQL Developer, one step at a time (select the step, press F5).
-- Before recording: clean rebuild (02 to 08), teacher1 and student1 ACTIVE, old_teacher INACTIVE.
-- Everything the demo changes is rolled back in the last step.
-- Comments sit on their own lines (an EXEC line must not end with a comment).

set serveroutput on
set linesize 200
set pagesize 100
set timing off


-- STEP 1. The problem (30 seconds, no code)
-- Say: problem, users (admin, teacher, student), data (OULAD, 3 CSV files), the row counts below,
-- the number of business rules and the number of questions from the proposal.
select (select count(*) from students)    as students,
       (select count(*) from enrollments) as enrollments,
       (select count(*) from scores)      as scores
from dual;


-- STEP 2. Branch and history (run these in the terminal, not here)
-- git branch
-- git log --oneline --date=short --format='%ad %s' | head -12


-- STEP 3. Database design: show docs/er_diagram.png first, then step 4.


-- STEP 4. Prove the tables and constraints exist (named constraints only, no NOT NULL checks)
select table_name,
       count(case when constraint_type = 'P' then 1 end) as pk,
       count(case when constraint_type = 'R' then 1 end) as fk,
       count(case when constraint_type = 'C' then 1 end) as chk,
       count(case when constraint_type = 'U' then 1 end) as uq
from user_constraints
where generated = 'USER NAME'
group by table_name
order by table_name;


-- STEP 5. The load report and the rejected rows
-- Say: staging tables are read first, pr_load_* clean the rows (BULK COLLECT with LIMIT, FORALL),
-- bad rows are kept in rejected_rows with the reason, never deleted.
select table_name, rows_read, rows_loaded, rows_rejected, rows_flagged
from load_report
order by report_id;

select source_table, reason, count(*) as rows_rejected
from rejected_rows
group by source_table, reason
order by source_table, rows_rejected desc;

select source_table, reason, substr(raw_data, 1, 80) as raw_data
from rejected_rows
where rownum <= 3;


-- STEP 6. Break each business rule once, then run it correctly
-- Test data: a student and an assessment that fit each case.
variable v_stu number
variable v_asm number
variable v_asm_other number
variable v_stu_u number
variable v_asm_u number
variable v_unreg number
variable v_enr number
begin
    select e.student_id, a.assessment_id, e.enrolment_id into :v_stu, :v_asm, :v_enr
    from enrollments e
    join assessments a on a.course_pres_id = e.course_pres_id
    where e.unreg_day is null
      and not exists (select 1 from scores s where s.assessment_id = a.assessment_id and s.student_id = e.student_id)
      and rownum = 1;

    select a.assessment_id into :v_asm_other
    from assessments a
    where not exists (select 1 from enrollments e where e.student_id = :v_stu and e.course_pres_id = a.course_pres_id)
      and rownum = 1;

    select e.student_id, a.assessment_id, e.unreg_day into :v_stu_u, :v_asm_u, :v_unreg
    from enrollments e
    join assessments a on a.course_pres_id = e.course_pres_id
    where e.unreg_day >= 0
      and not exists (select 1 from scores s where s.assessment_id = a.assessment_id and s.student_id = e.student_id)
      and rownum = 1;
end;
/

-- Rule: a score is between 0 and 100 (pkg_scores.pr_validate, ORA-20201)
exec pkg_scores.pr_add_score('teacher1', :v_asm, :v_stu, 10, 150);
-- Rule: the student must be enrolled in the presentation (ORA-20202)
exec pkg_scores.pr_add_score('teacher1', :v_asm_other, :v_stu, 10, 60);
-- Rule: no submission after the student unregistered (ORA-20203)
exec pkg_scores.pr_add_score('teacher1', :v_asm_u, :v_stu_u, :v_unreg + 5, 60);
-- Rule: no submission after the presentation ended (ORA-20204)
exec pkg_scores.pr_add_score('teacher1', :v_asm, :v_stu, 5000, 60);
-- Now the correct call
exec pkg_scores.pr_add_score('teacher1', :v_asm, :v_stu, 10, 72);
-- Rule: one score per student and assessment (ORA-20205)
exec pkg_scores.pr_add_score('teacher1', :v_asm, :v_stu, 11, 75);


-- Proposal rules 4 and 5 (pkg_enrol_rules, trigger trg_enrol_rules)
variable v_es number
variable v_ecp number
begin
    select student_id, course_pres_id into :v_es, :v_ecp
    from enrollments
    where final_result = 'Pass' and unreg_day is null and result_mismatch = 'N' and rownum = 1;
end;
/
-- Rule 4: the same student cannot register twice in a presentation (ORA-20207)
insert into enrollments (student_id, course_pres_id, age_band, studied_credits, final_result) values (:v_es, :v_ecp, '0-35', 60, 'Pass');
-- Rule 5: Withdrawn needs an unregistration day (ORA-20208)
insert into enrollments (student_id, course_pres_id, age_band, studied_credits, final_result) values (:v_es, :v_ecp, '0-35', 60, 'Withdrawn');


-- STEP 7. Inactive account and wrong role are stopped (every action calls pr_check_access first)
-- old_teacher was deactivated by the admin
exec pkg_scores.pr_add_score('old_teacher', :v_asm, :v_stu, 12, 60);
-- a student cannot add scores
exec pkg_scores.pr_add_score('student1', :v_asm_u, :v_stu_u, 1, 50);
-- a teacher cannot delete scores
exec pkg_scores.pr_delete_score('teacher1', :v_asm, :v_stu);
-- the admin can
exec pkg_scores.pr_delete_score('admin', :v_asm, :v_stu);
-- every refusal is kept in the history
select l.logged_at, nvl(u.username, 'system') as who, l.action_type, l.details
from audit_log l left join app_users u on u.user_id = l.user_id
where l.action_type = 'DENIED'
order by l.log_id desc
fetch first 3 rows only;


-- STEP 8. Triggers firing (say the event, do it, show the result)
select trigger_name, triggering_event, table_name
from user_triggers
order by trigger_name;

-- 8a. trg_scores_rules: before insert on scores. Direct SQL cannot skip the rules.
insert into scores (assessment_id, student_id, submitted_day, score) values (:v_asm, :v_stu, 10, 150);

-- 8b. trg_scores_risk and trg_scores_audit: adding a score recalculates the risk and writes the history.
select avg_score, risk_points, risk_level from risk_flags where enrolment_id = :v_enr;
exec pkg_scores.pr_add_score('teacher1', :v_asm, :v_stu, 20, 10);
select avg_score, risk_points, risk_level from risk_flags where enrolment_id = :v_enr;
select action_type, new_value, details
from audit_log
where table_name = 'SCORES' and record_id = :v_asm || '/' || :v_stu
order by log_id;

-- 8c. trg_enrol_risk and trg_risk_alert: a student reaching HIGH creates one alert.
-- For the demo the HIGH limit is set one point above this student's points, then a previous attempt is added.
variable v_enr2 number
variable v_pts number
begin
    select f.enrolment_id, f.risk_points into :v_enr2, :v_pts
    from risk_flags f
    join enrollments e on e.enrolment_id = f.enrolment_id
    where e.num_prev_attempts = 0 and f.risk_level <> 'HIGH' and rownum = 1;
    pkg_risk.pr_set_setting('admin', 'high_from_points', :v_pts + 1);
end;
/
select count(*) as alerts_before from alerts where enrolment_id = :v_enr2;
update enrollments set num_prev_attempts = 1 where enrolment_id = :v_enr2;
select alert_type, message, is_read from alerts where enrolment_id = :v_enr2;
-- Put the HIGH limit back to 4 so step 14 starts from the real setting
exec pkg_risk.pr_set_setting('admin', 'high_from_points', 4);
exec pkg_risk.pr_reload_settings;

-- 8d. trg_users_guard: the last active admin cannot be deactivated (ORA-20110)
exec pkg_security.pr_set_active('admin', 'admin', 0);

-- 8e. trg_audit_immutable: the history cannot be changed (ORA-20120)
delete from audit_log where rownum = 1;


-- STEP 9. History: who, what, when (application user, not the database user)
select l.logged_at, nvl(u.username, 'system') as changed_by, l.action_type, l.table_name,
       l.record_id, substr(l.new_value, 1, 30) as new_value
from audit_log l left join app_users u on u.user_id = l.user_id
order by l.log_id desc
fetch first 8 rows only;


-- STEP 10. Answers, charts and 3 findings
-- Show the notebook (app/analysis.ipynb): one chart per question, read each finding with its number.
-- Example finding query (withdrawal rate by risk level at the present day):
select f.risk_level, count(*) as enrollments,
       round(100 * avg(case when e.final_result = 'Withdrawn' then 1 else 0 end), 1) as withdrawn_pct
from risk_flags f
join enrollments e on e.enrolment_id = f.enrolment_id
group by f.risk_level
order by withdrawn_pct;


-- STEP 11. Prediction: two methods, same test weeks, the lower error is used
-- Say why the winner wins, then show the prediction used in the system (Forecast page, warning).
variable rc refcursor
exec :rc := pkg_forecast.fn_mae('admin');
print rc

variable cp number
begin
    select min(course_pres_id) into :cp from withdrawal_forecast;
end;
/
select week_no, actual_withdrawals, forecast_moving_avg, forecast_trend
from withdrawal_forecast
where course_pres_id = :cp
order by week_no;
-- the warning (pick a presentation and day in the app that shows warning = Y)
exec :rc := pkg_forecast.fn_warning('admin', :cp);
print rc


-- STEP 12. Ask your system: the AI user can only read the v_ai_* views
select table_name, grantee, privilege
from user_tab_privs_made
where grantee in ('AI_READER', 'AI_STUDENT')
order by grantee, table_name;
-- Then in the app: ask one question the data can answer and one it cannot.


-- STEP 13. Easy way to use it (Streamlit)
-- In the terminal: streamlit run streamlit_app.py
-- Scores page: add a score of 150 (red PL/SQL message), then a valid score (green).


-- STEP 14. Live change of a rule (the instructor names the rule)
-- A. A risk limit lives in risk_settings. Example: HIGH from 4 points to 3.
select pkg_risk.fn_level(3) as level_at_3_points from dual;
exec pkg_risk.pr_set_setting('admin', 'high_from_points', 3);
-- the new limit is read into the package
exec pkg_risk.pr_reload_settings;
select pkg_risk.fn_level(3) as level_at_3_points from dual;
-- B. A score rule lives in pkg_scores.pr_validate (05_scores.sql).
-- Edit the limit 100 in the line "Score must be between 0 and 100", recompile the package body,
-- then run: exec pkg_scores.pr_add_score('teacher1', :v_asm, :v_stu, 10, 95);


-- LAST STEP. Undo everything the demo changed (the DENIED rows stay: they are written separately)
rollback;
begin
    pkg_risk.pr_reload_settings;
end;
/

