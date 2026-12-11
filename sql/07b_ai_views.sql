-- Part A (run as SYSTEM): the two read-only users used only by the AI
create user ai_reader identified by "AUCA2025";
grant create session to ai_reader;
create user ai_student identified by "AUCA2025";
grant create session to ai_student;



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
