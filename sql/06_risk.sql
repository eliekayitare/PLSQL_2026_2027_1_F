-- =====================================================================
-- 06_risk.sql : risk levels, alerts, settings (package pkg_risk + 3 triggers)
-- The forecast package (pkg_forecast) is written separately in 06b_forecast.sql
-- =====================================================================

-- Run first and check: the PK column of enrollments must be ENROLMENT_ID
--   select table_name, column_name from user_tab_columns where column_name like 'ENROL%' order by 1;

-- 1. risk_flags gets two more columns: missed assessments and the points behind the level
begin
    execute immediate 'alter table risk_flags add (missed_count number(4) default 0 not null, risk_points number(2))';
exception when others then
    if sqlcode != -1430 then raise; end if;   -- ORA-01430: column already exists, nothing to do
end;
/

-- 2. alerts: one row each time a student reaches HIGH risk (filled by trg_risk_alert)
begin
    execute immediate 'drop table alerts purge';
exception when others then
    if sqlcode != -942 then raise; end if;
end;
/

create table alerts (
    alert_id number generated always as identity,
    enrolment_id number not null,
    alert_type varchar2(20) not null,
    message varchar2(300) not null,
    is_read number(1) default 0 not null,
    created_at timestamp default systimestamp not null,
    constraint pk_alerts primary key (alert_id),
    constraint fk_alert_enrolment foreign key (enrolment_id) references enrollments (enrolment_id),
    constraint ck_alert_type check (alert_type in ('HIGH_RISK')),
    constraint ck_alert_read check (is_read in (0, 1))
);

create index ix_alert_enr on alerts (enrolment_id);

-- 3. Settings: every limit used by the risk score and the forecast warning is one row here.
--    Starting values; they are tuned by checking the withdrawal rate per level (see the end of this file).
merge into risk_settings t
using (
    select 'as_of_day' n, 100 v, 'Present day: only data up to this day of each presentation is used' d from dual union all
    select 'avg_high_below', 40, 'Weighted average score below this adds 2 points' from dual union all
    select 'avg_mid_below', 60, 'Weighted average score below this adds 1 point' from dual union all
    select 'late_high_from', 3, 'This many late submissions or more adds 2 points' from dual union all
    select 'late_mid_from', 1, 'This many late submissions or more adds 1 point' from dual union all
    select 'missed_high_from', 2, 'This many missed assessments or more adds 2 points' from dual union all
    select 'missed_mid_from', 1, 'This many missed assessments or more adds 1 point' from dual union all
    select 'prev_attempts_points', 1, 'Points added when the student has a previous attempt' from dual union all
    select 'medium_from_points', 2, 'Total points for MEDIUM risk' from dual union all
    select 'high_from_points', 4, 'Total points for HIGH risk' from dual union all
    select 'warn_rise_pct', 20, 'Forecast warning when next 4 weeks exceed the last 4 by this percent' from dual
) s on (t.setting_name = s.n)
when not matched then
    insert (setting_name, setting_value, description) values (s.n, s.v, s.d);

commit;

-- 4. pkg_risk: computes the risk of every active enrolment from data up to as_of_day
create or replace package pkg_risk as
    -- error codes: 20301 unknown setting, 20302 invalid setting value
    e_unknown_setting exception; pragma exception_init(e_unknown_setting, -20301);
    e_bad_value exception; pragma exception_init(e_bad_value, -20302);

    -- TRUE while pr_refresh_all runs, so trg_risk_alert does not create thousands of alerts
    g_bulk boolean := false;

    function fn_points(p_avg number, p_late number, p_missed number, p_prev number) return number;
    function fn_level(p_points number) return varchar2;
    function fn_reason(p_avg number, p_late number, p_missed number, p_prev number) return varchar2;
    procedure pr_reload_settings;
    procedure pr_refresh_one(p_enrolment_id number);
    procedure pr_refresh_for_score(p_assessment_id number, p_student_id number);
    procedure pr_refresh_all(p_user varchar2);
    procedure pr_set_setting(p_user varchar2, p_name varchar2, p_value number);
end pkg_risk;
/

create or replace package body pkg_risk as

    -- the settings kept in memory, so the bulk refresh does not read risk_settings for every row
    type t_cfg is record (
        as_of number, avg_high number, avg_mid number,
        late_high number, late_mid number, missed_high number, missed_mid number,
        prev_pts number, med_from number, high_from number
    );
    g_cfg t_cfg;

    -- Metrics of every enrolment still active at day p_asof (or of one enrolment when p_enrol is given).
    -- Only data up to p_asof is used, so a later withdrawal can never leak into the risk.
    cursor c_metrics(p_asof number, p_enrol number) is
        select e.enrolment_id,
               e.num_prev_attempts as prev_attempts,
               -- average score weighted by assessment weight (banked scores are left out)
               (select round(decode(sum(a.weight), 0, avg(s.score), sum(s.score * a.weight) / sum(a.weight)), 2)
                  from scores s
                  join assessments a on a.assessment_id = s.assessment_id
                 where s.student_id = e.student_id and a.course_pres_id = e.course_pres_id
                   and s.is_banked = 0 and s.submitted_day <= p_asof) as avg_score,
               -- scores handed in after their deadline
               (select count(*)
                  from scores s
                  join assessments a on a.assessment_id = s.assessment_id
                 where s.student_id = e.student_id and a.course_pres_id = e.course_pres_id
                   and s.is_banked = 0 and a.due_day is not null
                   and s.submitted_day > a.due_day and s.submitted_day <= p_asof) as late_count,
               -- assessments already due with nothing handed in by p_asof
               (select count(*)
                  from assessments a
                 where a.course_pres_id = e.course_pres_id
                   and a.due_day is not null and a.due_day <= p_asof
                   and not exists (select 1 from scores s
                                    where s.assessment_id = a.assessment_id and s.student_id = e.student_id
                                      and (s.is_banked = 1 or s.submitted_day <= p_asof))) as missed_count
          from enrollments e
         where (e.reg_day is null or e.reg_day <= p_asof)
           and (e.unreg_day is null or e.unreg_day > p_asof)
           and (p_enrol is null or e.enrolment_id = p_enrol);

    -- Loads risk_settings into g_cfg (defaults are used for any missing row)
    procedure load_settings is
    begin
        g_cfg.as_of := 100;
        g_cfg.avg_high := 40;
        g_cfg.avg_mid := 60;
        g_cfg.late_high := 3;
        g_cfg.late_mid := 1;
        g_cfg.missed_high := 2;
        g_cfg.missed_mid := 1;
        g_cfg.prev_pts := 1;
        g_cfg.med_from := 2;
        g_cfg.high_from := 4;
        for r in (select setting_name, setting_value from risk_settings) loop
            case r.setting_name
                when 'as_of_day' then g_cfg.as_of := r.setting_value;
                when 'avg_high_below' then g_cfg.avg_high := r.setting_value;
                when 'avg_mid_below' then g_cfg.avg_mid := r.setting_value;
                when 'late_high_from' then g_cfg.late_high := r.setting_value;
                when 'late_mid_from' then g_cfg.late_mid := r.setting_value;
                when 'missed_high_from' then g_cfg.missed_high := r.setting_value;
                when 'missed_mid_from' then g_cfg.missed_mid := r.setting_value;
                when 'prev_attempts_points' then g_cfg.prev_pts := r.setting_value;
                when 'medium_from_points' then g_cfg.med_from := r.setting_value;
                when 'high_from_points' then g_cfg.high_from := r.setting_value;
                else null;
            end case;
        end loop;
    end load_settings;

    -- Public wrapper, used after a rollback or when a setting was changed in another session
    procedure pr_reload_settings is
    begin
        load_settings;
    end pr_reload_settings;

    -- Total risk points: 0 to 2 for score, 0 to 2 for late, 0 to 2 for missed, plus the previous-attempts points
    function fn_points(p_avg number, p_late number, p_missed number, p_prev number) return number is
        v number := 0;
    begin
        if p_avg is not null then
            if p_avg < g_cfg.avg_high then
                v := v + 2;
            elsif p_avg < g_cfg.avg_mid then
                v := v + 1;
            end if;
        end if;
        if nvl(p_late, 0) >= g_cfg.late_high then
            v := v + 2;
        elsif nvl(p_late, 0) >= g_cfg.late_mid then
            v := v + 1;
        end if;
        if nvl(p_missed, 0) >= g_cfg.missed_high then
            v := v + 2;
        elsif nvl(p_missed, 0) >= g_cfg.missed_mid then
            v := v + 1;
        end if;
        if nvl(p_prev, 0) >= 1 then
            v := v + g_cfg.prev_pts;
        end if;
        return v;
    end fn_points;

    -- Turns the points into LOW, MEDIUM or HIGH using the limits in risk_settings
    function fn_level(p_points number) return varchar2 is
    begin
        return case when p_points >= g_cfg.high_from then 'HIGH'
                    when p_points >= g_cfg.med_from then 'MEDIUM'
                    else 'LOW' end;
    end fn_level;

    -- Short text for the reports: which inputs raised the risk
    function fn_reason(p_avg number, p_late number, p_missed number, p_prev number) return varchar2 is
        v varchar2(200);
    begin
        if p_avg is not null and p_avg < g_cfg.avg_mid then
            v := v || 'low average score; ';
        end if;
        if nvl(p_late, 0) >= g_cfg.late_mid then
            v := v || 'late submissions; ';
        end if;
        if nvl(p_missed, 0) >= g_cfg.missed_mid then
            v := v || 'missed assessments; ';
        end if;
        if nvl(p_prev, 0) >= 1 then
            v := v || 'previous attempts; ';
        end if;
        return nvl(rtrim(v, '; '), 'no risk factor');
    end fn_reason;

    -- Recomputes the flag of one enrolment. Called by the triggers (no role check: system action).
    -- If the student is no longer active at the present day, the flag is removed.
    procedure pr_refresh_one(p_enrolment_id number) is
        v_m c_metrics%rowtype;
        v_pts number;
        v_level varchar2(6);
    begin
        load_settings;
        if c_metrics%isopen then close c_metrics; end if;   -- left open by an earlier error
        open c_metrics(g_cfg.as_of, p_enrolment_id);
        fetch c_metrics into v_m;
        if c_metrics%found then
            v_pts := fn_points(v_m.avg_score, v_m.late_count, v_m.missed_count, v_m.prev_attempts);
            v_level := fn_level(v_pts);
            merge into risk_flags f
            using (select p_enrolment_id as enrolment_id from dual) d
            on (f.enrolment_id = d.enrolment_id)
            when matched then
                update set f.avg_score = v_m.avg_score, f.late_count = v_m.late_count,
                           f.missed_count = v_m.missed_count, f.risk_points = v_pts,
                           f.risk_level = v_level, f.flagged_at = systimestamp
            when not matched then
                insert (enrolment_id, avg_score, late_count, missed_count, risk_points, risk_level)
                values (p_enrolment_id, v_m.avg_score, v_m.late_count, v_m.missed_count, v_pts, v_level);
        else
            delete from risk_flags where enrolment_id = p_enrolment_id;
        end if;
        close c_metrics;
    end pr_refresh_one;

    -- Finds the enrolment behind a score and refreshes it (called by trg_scores_risk)
    procedure pr_refresh_for_score(p_assessment_id number, p_student_id number) is
        v_enr number;
    begin
        begin
            select e.enrolment_id into v_enr
            from enrollments e
            join assessments a on a.course_pres_id = e.course_pres_id
            where a.assessment_id = p_assessment_id and e.student_id = p_student_id;
        exception when no_data_found then
            return;
        end;
        pr_refresh_one(v_enr);
    end pr_refresh_for_score;

    -- Rebuilds every risk flag from scratch. Admin only. Uses BULK COLLECT and FORALL (5,000 rows per batch).
    procedure pr_refresh_all(p_user varchar2) is
        type t_metrics is table of c_metrics%rowtype;
        type t_num is table of number index by pls_integer;
        type t_str is table of varchar2(6) index by pls_integer;
        v_rows t_metrics;
        v_pts t_num;
        v_lvl t_str;
        v_total pls_integer := 0;
        v_high pls_integer := 0;
        v_med pls_integer := 0;
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN');
        load_settings;
        g_bulk := true;
        delete from risk_flags;
        if c_metrics%isopen then close c_metrics; end if;
        open c_metrics(g_cfg.as_of, null);
        loop
            fetch c_metrics bulk collect into v_rows limit 5000;
            exit when v_rows.count = 0;
            for i in 1 .. v_rows.count loop
                v_pts(i) := fn_points(v_rows(i).avg_score, v_rows(i).late_count, v_rows(i).missed_count, v_rows(i).prev_attempts);
                v_lvl(i) := fn_level(v_pts(i));
                if v_lvl(i) = 'HIGH' then
                    v_high := v_high + 1;
                elsif v_lvl(i) = 'MEDIUM' then
                    v_med := v_med + 1;
                end if;
            end loop;
            forall i in 1 .. v_rows.count
                insert into risk_flags(enrolment_id, avg_score, late_count, missed_count, risk_points, risk_level)
                values (v_rows(i).enrolment_id, v_rows(i).avg_score, v_rows(i).late_count,
                        v_rows(i).missed_count, v_pts(i), v_lvl(i));
            v_total := v_total + v_rows.count;
        end loop;
        close c_metrics;
        insert into audit_log(user_id, action_type, table_name, details)
        values (pkg_security.fn_user_id(p_user), 'FLAG', 'RISK_FLAGS',
                'Risk refreshed as of day ' || g_cfg.as_of || ': ' || v_total || ' students, '
                || v_high || ' HIGH, ' || v_med || ' MEDIUM');
        g_bulk := false;
    exception when others then
        g_bulk := false;   -- never leave the alert trigger switched off after a failure
        raise;
    end pr_refresh_all;

    -- Changes one setting (admin only) and records the old and new value in the history.
    -- The flags are not recomputed here: the admin runs pr_refresh_all to apply the change.
    procedure pr_set_setting(p_user varchar2, p_name varchar2, p_value number) is
        v_old number;
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN');
        begin
            select setting_value into v_old from risk_settings where setting_name = p_name;
        exception when no_data_found then
            raise_application_error(-20301, 'Unknown setting: ' || p_name);
        end;
        if p_value is null or p_value < 0 then
            raise_application_error(-20302, 'A setting must be a number of 0 or more');
        end if;
        update risk_settings set setting_value = p_value where setting_name = p_name;
        insert into audit_log(user_id, action_type, table_name, record_id, old_value, new_value, details)
        values (pkg_security.fn_user_id(p_user), 'UPDATE', 'RISK_SETTINGS', p_name,
                to_char(v_old), to_char(p_value), 'Run pr_refresh_all to apply');
    end pr_set_setting;

begin
    load_settings;   -- runs once per session, the first time the package is used
end pkg_risk;
/

-- 5. Triggers

-- Trigger (automatic action: keeps the risk up to date after any score change).
-- A compound trigger is needed: the refresh reads scores, which a row trigger may not do while scores is changing.
create or replace trigger trg_scores_risk
for insert or update or delete on scores
compound trigger
    type t_ids is table of number index by pls_integer;
    v_asm t_ids;
    v_stu t_ids;
    v_n pls_integer := 0;

    -- remember which assessment/student pairs were touched
    after each row is
    begin
        v_n := v_n + 1;
        v_asm(v_n) := nvl(:new.assessment_id, :old.assessment_id);
        v_stu(v_n) := nvl(:new.student_id, :old.student_id);
    end after each row;

    -- refresh them once the statement has finished
    after statement is
    begin
        for i in 1 .. v_n loop
            pkg_risk.pr_refresh_for_score(v_asm(i), v_stu(i));
        end loop;
        v_n := 0;
    end after statement;
end trg_scores_risk;
/

-- Trigger (automatic action: keeps the risk up to date when the enrolment itself changes).
-- Compound for the same reason: the refresh reads enrollments.
create or replace trigger trg_enrol_risk
for update of unreg_day, reg_day, num_prev_attempts on enrollments
compound trigger
    type t_ids is table of number index by pls_integer;
    v_ids t_ids;
    v_n pls_integer := 0;

    after each row is
    begin
        v_n := v_n + 1;
        v_ids(v_n) := :new.enrolment_id;
    end after each row;

    after statement is
    begin
        for i in 1 .. v_n loop
            pkg_risk.pr_refresh_one(v_ids(i));
        end loop;
        v_n := 0;
    end after statement;
end trg_enrol_risk;
/

-- Trigger (automatic action: creates an alert when a student reaches HIGH risk).
-- It stays quiet during pr_refresh_all, so only real changes raise an alert.
create or replace trigger trg_risk_alert
after insert or update of risk_level on risk_flags
for each row
when (new.risk_level = 'HIGH')
begin
    if not pkg_risk.g_bulk and (inserting or :old.risk_level <> 'HIGH') then
        insert into alerts(enrolment_id, alert_type, message)
        values (:new.enrolment_id, 'HIGH_RISK',
                substr('Reached HIGH risk: average ' || nvl(to_char(:new.avg_score), 'none')
                       || ', late ' || :new.late_count || ', missed ' || :new.missed_count, 1, 300));
    end if;
end trg_risk_alert;
/

select name, type, line, text from user_errors order by name, sequence;   -- expect no rows

-- 6. Build all the flags (takes a short while), then check the result
begin
    pkg_risk.pr_refresh_all('admin');
end;
/
commit;

select risk_level, count(*) as students from risk_flags group by risk_level order by decode(risk_level, 'LOW', 1, 'MEDIUM', 2, 3);

-- 7. Does the risk predict withdrawal? The rate must rise from LOW to HIGH.
select f.risk_level, count(*) as students,
       round(100 * avg(case when e.final_result = 'Withdrawn' then 1 else 0 end), 1) as withdrawn_pct
from risk_flags f
join enrollments e on e.enrolment_id = f.enrolment_id
group by f.risk_level
order by decode(f.risk_level, 'LOW', 1, 'MEDIUM', 2, 3);

-- Same check per points (0 to 7): used to tune medium_from_points and high_from_points
select f.risk_points, count(*) as students,
       round(100 * avg(case when e.final_result = 'Withdrawn' then 1 else 0 end), 1) as withdrawn_pct
from risk_flags f
join enrollments e on e.enrolment_id = f.enrolment_id
group by f.risk_points
order by f.risk_points;

-- 8. Tests: everything is rolled back at the end
set serveroutput on
declare
    v_enr number;
    v_stu number;
    v_asm number;
    v_avg_b number;
    v_avg_a number;
    v_enr2 number;
    v_n number;
    v_pts number;
begin
    -- test 1: adding a score refreshes the risk by itself (trg_scores_risk)
    select f.enrolment_id, e.student_id, a.assessment_id, f.avg_score
    into v_enr, v_stu, v_asm, v_avg_b
    from risk_flags f
    join enrollments e on e.enrolment_id = f.enrolment_id
    join assessments a on a.course_pres_id = e.course_pres_id
    where not exists (select 1 from scores s where s.assessment_id = a.assessment_id and s.student_id = e.student_id)
      and rownum = 1;
    pkg_scores.pr_add_score('teacher1', v_asm, v_stu, 50, 10);
    select avg_score into v_avg_a from risk_flags where enrolment_id = v_enr;
    dbms_output.put_line('1 average score before: ' || nvl(to_char(v_avg_b), 'none') || ', after adding a score of 10: ' || nvl(to_char(v_avg_a), 'none'));

    -- test 2: a student reaching HIGH creates an alert (the HIGH limit is set one point above this student's points)
    select f.enrolment_id, f.risk_points into v_enr2, v_pts
    from risk_flags f
    join enrollments e on e.enrolment_id = f.enrolment_id
    where e.num_prev_attempts = 0 and f.risk_level <> 'HIGH' and rownum = 1;
    pkg_risk.pr_set_setting('admin', 'high_from_points', v_pts + 1);
    update enrollments set num_prev_attempts = 1 where enrolment_id = v_enr2;   -- fires trg_enrol_risk
    select count(*) into v_n from alerts where enrolment_id = v_enr2;
    dbms_output.put_line('2 alerts after the student reached HIGH: ' || v_n);

    -- test 3: only an admin can change a setting
    begin
        pkg_risk.pr_set_setting('teacher1', 'high_from_points', 3);
        dbms_output.put_line('3 teacher changes a setting -> NO ERROR');
    exception when others then
        dbms_output.put_line('3 teacher changes a setting -> ' || sqlerrm);
    end;
end;
/
rollback;

-- after the rollback the settings in memory must be read again
begin
    pkg_risk.pr_reload_settings;
end;
/
