-- Part A (run as SYSTEM): the two read-only users used only by the AI
-- create user ai_reader identified by "AUCA2025";
-- grant create session to ai_reader;
-- create user ai_student identified by "AUCA2025";
-- grant create session to ai_student;



-- Part B (run as DROPOUT_APP): student context, views, grants, AI log

-- Holds the id of the student who is asking. The app sets it; the AI cannot (it can only run SELECT).
create or replace package pkg_ai_ctx as
    procedure pr_set_student(p_student_id number);
    function fn_student return number;
end pkg_ai_ctx;
/


create or replace package body pkg_ai_ctx as
    g_student number;

    -- Remembers the student for the rest of this database session
    procedure pr_set_student(p_student_id number) is
    begin
        g_student := p_student_id;
    end pr_set_student;

    -- Read by the v_ai_my_* views to keep only this student's rows
    function fn_student return number is
    begin
        return g_student;
    end fn_student;
end pkg_ai_ctx;
/

-- Staff views (read by ai_reader)
create or replace view v_ai_enrollments as
select s.student_id, s.full_name, s.gender, s.region, s.highest_education, s.imd_band, s.disability,
       cp.course_code, cp.presentation_code, e.age_band, e.age_estimate, e.num_prev_attempts,
       e.studied_credits, e.final_result, e.reg_day, e.unreg_day
from enrollments e
join students s on s.student_id = e.student_id
join course_presentations cp on cp.course_pres_id = e.course_pres_id;



create or replace view v_ai_scores as
select sc.student_id, cp.course_code, cp.presentation_code, a.assessment_type, a.weight, a.due_day,
       sc.submitted_day, sc.score, sc.is_banked,
       case when a.due_day is not null and sc.submitted_day > a.due_day then 'Y' else 'N' end as is_late
from scores sc
join assessments a on a.assessment_id = sc.assessment_id
join course_presentations cp on cp.course_pres_id = a.course_pres_id;


create or replace view v_ai_risk as
select e.student_id, s.full_name, cp.course_code, cp.presentation_code, f.risk_level, f.risk_points,
       f.avg_score, f.late_count, f.missed_count, e.num_prev_attempts
from risk_flags f
join enrollments e on e.enrolment_id = f.enrolment_id
join students s on s.student_id = e.student_id
join course_presentations cp on cp.course_pres_id = e.course_pres_id;


create or replace view v_ai_presentations as
select cp.course_code, cp.presentation_code, cp.length_days, count(*) as enrolled,
       sum(case when e.final_result = 'Withdrawn' then 1 else 0 end) as withdrawn,
       round(100 * avg(case when e.final_result = 'Withdrawn' then 1 else 0 end), 1) as withdrawn_pct,
       round(100 * avg(case when e.final_result in ('Pass', 'Distinction') then 1 else 0 end), 1) as pass_pct
from enrollments e
join course_presentations cp on cp.course_pres_id = e.course_pres_id
group by cp.course_code, cp.presentation_code, cp.length_days;





create or replace view v_ai_score_stats as
select cp.course_code, cp.presentation_code, a.assessment_type, count(*) as submissions,
       round(avg(sc.score), 1) as avg_score,
       round(100 * avg(case when a.due_day is not null and sc.submitted_day > a.due_day then 1 else 0 end), 1) as late_pct
from scores sc
join assessments a on a.assessment_id = sc.assessment_id
join course_presentations cp on cp.course_pres_id = a.course_pres_id
where sc.is_banked = 0
group by cp.course_code, cp.presentation_code, a.assessment_type;




create or replace view v_ai_forecast as
select cp.course_code, cp.presentation_code, w.week_no, w.actual_withdrawals,
       w.forecast_moving_avg, w.forecast_trend
from withdrawal_forecast w
join course_presentations cp on cp.course_pres_id = w.course_pres_id;


-- Student views: only the logged-in student's rows, plus the averages of the presentations they are in
create or replace view v_ai_my_scores as
select * from v_ai_scores
where student_id = (select pkg_ai_ctx.fn_student from dual);

create or replace view v_ai_my_risk as
select * from v_ai_risk
where student_id = (select pkg_ai_ctx.fn_student from dual);


create or replace view v_ai_my_presentations as
select p.course_code, p.presentation_code, p.enrolled, p.withdrawn_pct, p.pass_pct,
       (select round(avg(s.score), 1) from v_ai_scores s
         where s.course_code = p.course_code and s.presentation_code = p.presentation_code
           and s.is_banked = 0) as presentation_avg_score
from v_ai_presentations p
where (p.course_code, p.presentation_code) in
      (select course_code, presentation_code from v_ai_enrollments
        where student_id = (select pkg_ai_ctx.fn_student from dual));

-- What each AI user may read
grant select on v_ai_enrollments to ai_reader;
grant select on v_ai_scores to ai_reader;
grant select on v_ai_risk to ai_reader;
grant select on v_ai_presentations to ai_reader;
grant select on v_ai_score_stats to ai_reader;
grant select on v_ai_forecast to ai_reader;
grant select on v_ai_my_scores to ai_student;
grant select on v_ai_my_risk to ai_student;
grant select on v_ai_my_presentations to ai_student;
grant execute on pkg_ai_ctx to ai_student;


-- Writes each question to the history (called by the app after every AI answer)
create or replace procedure pr_log_ai_query(p_user varchar2, p_question varchar2, p_sql varchar2) is
begin
    pkg_security.pr_check_access(p_user, 'ADMIN,TEACHER,STUDENT');
    insert into audit_log(user_id, action_type, table_name, details, new_value)
    values (pkg_security.fn_user_id(p_user), 'AI_QUERY', 'AI', substr(p_question, 1, 500), substr(p_sql, 1, 4000));
end pr_log_ai_query;
/

select name, type, line, text from user_errors order by name, sequence;

