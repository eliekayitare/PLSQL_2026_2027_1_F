-- =====================================================================
-- 07_reports.sql : reports for the app (package pkg_reports)
-- Every function checks the caller's role first and returns a REF CURSOR,
-- so the website only displays rows and holds no rules.
-- The AI views and users are written separately in 07b_ai_views.sql
-- =====================================================================

create or replace package pkg_reports as
    -- error code: 20401 unknown chart name
    e_unknown_chart exception; pragma exception_init(e_unknown_chart, -20401);

    function fn_presentation_summary(p_user varchar2) return sys_refcursor;
    function fn_at_risk(p_user varchar2, p_course_pres_id number, p_level varchar2 default null, p_limit number default 200) return sys_refcursor;
    function fn_student_scores(p_user varchar2, p_student_id number) return sys_refcursor;
    function fn_student_risk(p_user varchar2, p_student_id number) return sys_refcursor;
    function fn_my_presentations(p_user varchar2) return sys_refcursor;
    function fn_chart_data(p_user varchar2, p_chart varchar2) return sys_refcursor;
    function fn_load_report(p_user varchar2) return sys_refcursor;
    function fn_rejected_summary(p_user varchar2) return sys_refcursor;
    function fn_audit(p_user varchar2, p_action varchar2 default null, p_limit number default 200) return sys_refcursor;
    function fn_alerts(p_user varchar2) return sys_refcursor;
    procedure pr_mark_alert_read(p_user varchar2, p_alert_id number);
end pkg_reports;
/

create or replace package body pkg_reports as

    -- Admin and teacher may read any student. A student may only read their own data.
    procedure pr_check_student(p_user varchar2, p_student_id number) is
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN,TEACHER,STUDENT');
        if pkg_security.fn_role(p_user) = 'STUDENT'
           and nvl(pkg_security.fn_student_id(p_user), -1) <> nvl(p_student_id, -2) then
            pkg_security.pr_log_denied(p_user, 'REPORT', 'Tried to read student ' || p_student_id);
            raise_application_error(-20103, 'Access denied: a student can only see their own data');
        end if;
    end pr_check_student;

    -- One line per presentation: size, withdrawal and pass rates, number of HIGH-risk students
    function fn_presentation_summary(p_user varchar2) return sys_refcursor is
        v_rc sys_refcursor;
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN,TEACHER');
        open v_rc for
            select cp.course_pres_id, cp.course_code, cp.presentation_code, cp.length_days,
                   st.enrolled, st.withdrawn_pct, st.pass_pct,
                   nvl(r.high_risk, 0) as high_risk_students
            from course_presentations cp
            join (select course_pres_id,
                         count(*) as enrolled,
                         round(100 * avg(case when final_result = 'Withdrawn' then 1 else 0 end), 1) as withdrawn_pct,
                         round(100 * avg(case when final_result in ('Pass', 'Distinction') then 1 else 0 end), 1) as pass_pct
                  from enrollments
                  group by course_pres_id) st on st.course_pres_id = cp.course_pres_id
            left join (select e.course_pres_id, count(*) as high_risk
                       from risk_flags f
                       join enrollments e on e.enrolment_id = f.enrolment_id
                       where f.risk_level = 'HIGH'
                       group by e.course_pres_id) r on r.course_pres_id = cp.course_pres_id
            order by cp.course_code, cp.presentation_code;
        return v_rc;
    end fn_presentation_summary;

    -- The at-risk list of one presentation, worst first, with the reason for each student
    function fn_at_risk(p_user varchar2, p_course_pres_id number, p_level varchar2 default null, p_limit number default 200) return sys_refcursor is
        v_rc sys_refcursor;
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN,TEACHER');
        open v_rc for
            select e.student_id, s.full_name, f.risk_level, f.risk_points, f.avg_score,
                   f.late_count, f.missed_count, e.num_prev_attempts, e.age_band,
                   pkg_risk.fn_reason(f.avg_score, f.late_count, f.missed_count, e.num_prev_attempts) as reasons
            from risk_flags f
            join enrollments e on e.enrolment_id = f.enrolment_id
            join students s on s.student_id = e.student_id
            where e.course_pres_id = p_course_pres_id
              and (p_level is null or f.risk_level = upper(p_level))
            order by f.risk_points desc, f.avg_score nulls first
            fetch first p_limit rows only;
        return v_rc;
    end fn_at_risk;

    -- Every score of one student, with a late flag
    function fn_student_scores(p_user varchar2, p_student_id number) return sys_refcursor is
        v_rc sys_refcursor;
    begin
        pr_check_student(p_user, p_student_id);
        open v_rc for
            select cp.course_code, cp.presentation_code, a.assessment_type, a.due_day,
                   sc.submitted_day, sc.score,
                   case when a.due_day is not null and sc.submitted_day > a.due_day then 'Y' else 'N' end as late,
                   sc.is_banked
            from scores sc
            join assessments a on a.assessment_id = sc.assessment_id
            join course_presentations cp on cp.course_pres_id = a.course_pres_id
            where sc.student_id = p_student_id
            order by cp.course_code, cp.presentation_code, a.due_day nulls last, a.assessment_id;
        return v_rc;
    end fn_student_scores;

    -- The risk level of one student in each presentation, and why
    function fn_student_risk(p_user varchar2, p_student_id number) return sys_refcursor is
        v_rc sys_refcursor;
    begin
        pr_check_student(p_user, p_student_id);
        open v_rc for
            select cp.course_code, cp.presentation_code, f.risk_level, f.risk_points,
                   f.avg_score, f.late_count, f.missed_count, e.num_prev_attempts,
                   pkg_risk.fn_reason(f.avg_score, f.late_count, f.missed_count, e.num_prev_attempts) as reasons
            from enrollments e
            join course_presentations cp on cp.course_pres_id = e.course_pres_id
            left join risk_flags f on f.enrolment_id = e.enrolment_id
            where e.student_id = p_student_id
            order by cp.course_code, cp.presentation_code;
        return v_rc;
    end fn_student_risk;

    -- For a student account: averages of the presentations the student is enrolled in,
    -- next to the student's own average. No other student's data is shown.
    function fn_my_presentations(p_user varchar2) return sys_refcursor is
        v_rc sys_refcursor;
        v_sid number;
    begin
        pkg_security.pr_check_access(p_user, 'STUDENT');
        v_sid := pkg_security.fn_student_id(p_user);
        open v_rc for
            select cp.course_code, cp.presentation_code, st.enrolled, st.withdrawn_pct, st.pass_pct,
                   (select round(avg(sc.score), 1)
                      from scores sc join assessments a on a.assessment_id = sc.assessment_id
                     where a.course_pres_id = cp.course_pres_id and sc.is_banked = 0) as presentation_avg_score,
                   (select round(avg(sc.score), 1)
                      from scores sc join assessments a on a.assessment_id = sc.assessment_id
                     where a.course_pres_id = cp.course_pres_id and sc.student_id = me.student_id
                       and sc.is_banked = 0) as my_avg_score
            from enrollments me
            join course_presentations cp on cp.course_pres_id = me.course_pres_id
            join (select course_pres_id,
                         count(*) as enrolled,
                         round(100 * avg(case when final_result = 'Withdrawn' then 1 else 0 end), 1) as withdrawn_pct,
                         round(100 * avg(case when final_result in ('Pass', 'Distinction') then 1 else 0 end), 1) as pass_pct
                  from enrollments
                  group by course_pres_id) st on st.course_pres_id = cp.course_pres_id
            where me.student_id = v_sid
            order by cp.course_code, cp.presentation_code;
        return v_rc;
    end fn_my_presentations;

    -- Data for the five charts built from the database (the forecast chart comes from pkg_forecast).
    -- Every chart returns two columns: category (the label) and metric (the number to plot).
    function fn_chart_data(p_user varchar2, p_chart varchar2) return sys_refcursor is
        v_rc sys_refcursor;
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN,TEACHER');
        if upper(p_chart) = 'WITHDRAWAL_BY_PRESENTATION' then
            open v_rc for
                select cp.course_code || cp.presentation_code as category,
                       round(100 * avg(case when e.final_result = 'Withdrawn' then 1 else 0 end), 1) as metric
                from enrollments e
                join course_presentations cp on cp.course_pres_id = e.course_pres_id
                group by cp.course_code, cp.presentation_code
                order by cp.course_code, cp.presentation_code;
        elsif upper(p_chart) = 'SCORE_BY_TYPE' then
            open v_rc for
                select a.assessment_type as category, round(avg(sc.score), 1) as metric
                from scores sc
                join assessments a on a.assessment_id = sc.assessment_id
                where sc.is_banked = 0
                group by a.assessment_type
                order by a.assessment_type;
        elsif upper(p_chart) = 'LATE_BY_COURSE' then
            open v_rc for
                select cp.course_code as category,
                       round(100 * avg(case when sc.submitted_day > a.due_day then 1 else 0 end), 1) as metric
                from scores sc
                join assessments a on a.assessment_id = sc.assessment_id
                join course_presentations cp on cp.course_pres_id = a.course_pres_id
                where sc.is_banked = 0 and a.due_day is not null
                group by cp.course_code
                order by cp.course_code;
        elsif upper(p_chart) = 'RISK_LEVELS' then
            open v_rc for
                select risk_level as category, count(*) as metric
                from risk_flags
                group by risk_level
                order by decode(risk_level, 'LOW', 1, 'MEDIUM', 2, 3);
        elsif upper(p_chart) = 'WITHDRAWAL_BY_RISK' then
            open v_rc for
                select f.risk_level as category,
                       round(100 * avg(case when e.final_result = 'Withdrawn' then 1 else 0 end), 1) as metric
                from risk_flags f
                join enrollments e on e.enrolment_id = f.enrolment_id
                group by f.risk_level
                order by decode(f.risk_level, 'LOW', 1, 'MEDIUM', 2, 3);
        else
            raise_application_error(-20401, 'Unknown chart: ' || p_chart);
        end if;
        return v_rc;
    end fn_chart_data;

    -- The load report: rows read, loaded, rejected and flagged per table (admin)
    function fn_load_report(p_user varchar2) return sys_refcursor is
        v_rc sys_refcursor;
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN');
        open v_rc for
            select report_id, run_at, table_name, rows_read, rows_loaded, rows_rejected, rows_flagged
            from load_report
            order by report_id;
        return v_rc;
    end fn_load_report;

    -- Rejected rows grouped by reason (admin)
    function fn_rejected_summary(p_user varchar2) return sys_refcursor is
        v_rc sys_refcursor;
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN');
        open v_rc for
            select source_table, reason, count(*) as rows_rejected
            from rejected_rows
            group by source_table, reason
            order by count(*) desc;
        return v_rc;
    end fn_rejected_summary;

    -- The history, newest first, optionally for one action type (admin)
    function fn_audit(p_user varchar2, p_action varchar2 default null, p_limit number default 200) return sys_refcursor is
        v_rc sys_refcursor;
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN');
        open v_rc for
            select l.logged_at, nvl(u.username, 'system') as username, l.action_type, l.table_name,
                   l.record_id, l.old_value, l.new_value, l.details
            from audit_log l
            left join app_users u on u.user_id = l.user_id
            where p_action is null or l.action_type = upper(p_action)
            order by l.log_id desc
            fetch first p_limit rows only;
        return v_rc;
    end fn_audit;

    -- Unread HIGH-risk alerts, newest first (admin and teacher)
    function fn_alerts(p_user varchar2) return sys_refcursor is
        v_rc sys_refcursor;
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN,TEACHER');
        open v_rc for
            select al.alert_id, al.created_at, s.student_id, s.full_name,
                   cp.course_code, cp.presentation_code, al.message
            from alerts al
            join enrollments e on e.enrolment_id = al.enrolment_id
            join students s on s.student_id = e.student_id
            join course_presentations cp on cp.course_pres_id = e.course_pres_id
            where al.is_read = 0
            order by al.alert_id desc
            fetch first 200 rows only;
        return v_rc;
    end fn_alerts;

    -- Marks one alert as read (admin and teacher)
    procedure pr_mark_alert_read(p_user varchar2, p_alert_id number) is
        v_n number;
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN,TEACHER');
        update alerts set is_read = 1 where alert_id = p_alert_id;
        v_n := sql%rowcount;
        if v_n = 0 then
            raise_application_error(-20206, 'Alert not found: ' || p_alert_id);
        end if;
    end pr_mark_alert_read;

end pkg_reports;
/

select name, type, line, text from user_errors order by name, sequence;   -- expect no rows

-- Tests: each result is printed in the script output
var rc refcursor
var cp number

begin
    select min(course_pres_id) into :cp from course_presentations;
end;
/

-- 1. teacher: summary per presentation
exec :rc := pkg_reports.fn_presentation_summary('teacher1')
print rc

-- 2. teacher: five worst HIGH-risk students of the first presentation
exec :rc := pkg_reports.fn_at_risk('teacher1', :cp, 'HIGH', 5)
print rc

-- 3. teacher: data of one chart
exec :rc := pkg_reports.fn_chart_data('teacher1', 'WITHDRAWAL_BY_RISK')
print rc

-- 4. student: own scores and own risk (allowed)
exec :rc := pkg_reports.fn_student_scores('student1', pkg_security.fn_student_id('student1'))
print rc
exec :rc := pkg_reports.fn_my_presentations('student1')
print rc

-- 5. student: another student's scores (must be denied, ORA-20103)
exec :rc := pkg_reports.fn_student_scores('student1', 999999999)

-- 6. teacher: the audit log is admin only (must be denied, ORA-20103)
exec :rc := pkg_reports.fn_audit('teacher1')

-- 7. admin: load report, rejected rows and the latest history
exec :rc := pkg_reports.fn_load_report('admin')
print rc
exec :rc := pkg_reports.fn_audit('admin', null, 10)
print rc
