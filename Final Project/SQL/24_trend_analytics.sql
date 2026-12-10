set verify off
set serveroutput on size unlimited
set linesize 200
set timing on

declare
  l_count number;
begin
  if user <> 'NCD_CARE' then
    raise_application_error(-20001, 'connected as ' || user || ' - run this script as ncd_care');
  end if;
  select count(*) into l_count from user_views where view_name = 'V_SCREENING_DETAILS';
  if l_count = 0 then
    raise_application_error(-20002, 'v_screening_details not found - run 18_reporting_views.sql first');
  end if;
end;
/

create or replace view v_trend_base as
select s.screening_id, s.centre_id, trunc(s.screening_date) as screening_date, s.risk_level,
       case when s.systolic_bp >= 140 or s.diastolic_bp >= 90 then 1 else 0 end as hypertension,
       case when s.bmi >= 30 then 1 else 0 end as obese,
       nvl(s.high_chol, 0) as high_chol,
       nvl(s.smoker, 0) as smoker
  from v_screening_details s;

create or replace package ncd_trend_pkg as
  function get_trend (p_period in varchar2 default 'DAY') return sys_refcursor;
end ncd_trend_pkg;
/

show errors

create or replace package body ncd_trend_pkg as

  function get_trend (p_period in varchar2 default 'DAY') return sys_refcursor is
    l_cursor sys_refcursor;
    l_centre number := null;
    l_format varchar2(2);
  begin
    if ncd_security_pkg.has_permission(ncd_security_pkg.c_view_aggregates) then
      l_centre := null;
    elsif ncd_security_pkg.has_permission(ncd_security_pkg.c_view_centre_patients) then
      l_centre := ncd_security_pkg.current_centre_id;
    else
      raise_application_error(-20104, 'permission denied');
    end if;

    l_format := case upper(p_period) when 'DAY' then 'DD' when 'WEEK' then 'IW' when 'MONTH' then 'MM' else null end;
    if l_format is null then
      raise_application_error(-20330, 'the period must be DAY, WEEK or MONTH');
    end if;

    open l_cursor for
      select period_start, screenings, low_risk, medium_risk, high_risk,
             round(100 * high_risk / screenings, 1) as high_risk_pct,
             hypertension, obese, high_cholesterol, smokers,
             sum(high_risk) over (order by period_start) as cumulative_high_risk,
             high_risk - lag(high_risk) over (order by period_start) as change_high_risk
        from (select trunc(screening_date, l_format) as period_start,
                     count(*) as screenings,
                     sum(case when risk_level = 'Low' then 1 else 0 end) as low_risk,
                     sum(case when risk_level = 'Medium' then 1 else 0 end) as medium_risk,
                     sum(case when risk_level = 'High' then 1 else 0 end) as high_risk,
                     sum(hypertension) as hypertension,
                     sum(obese) as obese,
                     sum(high_chol) as high_cholesterol,
                     sum(smoker) as smokers
                from v_trend_base
               where (l_centre is null or centre_id = l_centre)
               group by trunc(screening_date, l_format))
       order by period_start;
    return l_cursor;
  end get_trend;

end ncd_trend_pkg;
/

show errors

column object_name format a24
column object_type format a14
column status      format a8
select object_name, object_type, status
  from user_objects
 where object_name in ('V_TREND_BASE', 'NCD_TREND_PKG')
 order by object_name, object_type;

declare
  c_pwd  constant varchar2(20) := 'Ncd@2026';
  l_pass number := 0;
  l_fail number := 0;
  l_district  number;
  l_p         number;
  l_s         number;
  b_scr       number;
  b_hyp       number;
  b_obese     number;
  a_scr       number;
  a_hyp       number;
  a_obese     number;
  l_total     number;
  l_expected  number;

  procedure line (p_text in varchar2) is
  begin
    dbms_output.put_line(p_text);
  end line;

  procedure heading (p_title in varchar2) is
  begin
    line(chr(10) || p_title);
    line(rpad('test', 70) || rpad('expected', 10) || rpad('actual', 10) || 'result');
    line(rpad('-', 98, '-'));
  end heading;

  procedure result_row (p_label in varchar2, p_expected in varchar2, p_actual in varchar2) is
    l_result varchar2(4);
  begin
    if p_expected = p_actual then
      l_pass := l_pass + 1;
      l_result := 'PASS';
    else
      l_fail := l_fail + 1;
      l_result := 'FAIL';
    end if;
    line(rpad(p_label, 70) || rpad(p_expected, 10) || rpad(p_actual, 10) || l_result);
  end result_row;

  procedure try_sql (p_label in varchar2, p_sql in varchar2, p_expected in varchar2) is
    l_actual varchar2(20);
  begin
    begin
      execute immediate p_sql;
      l_actual := 'OK';
    exception
      when others then
        l_actual := to_char(sqlcode);
    end;
    result_row(p_label, p_expected, l_actual);
  end try_sql;

  function login_code (p_email in varchar2, p_pwd in varchar2) return varchar2 is
    l_dummy number;
  begin
    ncd_security_pkg.logout;
    l_dummy := ncd_security_pkg.login(p_email, p_pwd);
    return 'OK';
  exception
    when others then
      return to_char(sqlcode);
  end login_code;

  procedure login_as (p_email in varchar2) is
  begin
    if login_code(p_email, c_pwd) <> 'OK' then
      raise_application_error(-20999, 'test login failed for ' || p_email || ' - was 07_seed_reference_data.sql run?');
    end if;
  end login_as;

  procedure totals (p_period in varchar2, p_screenings out number, p_hyp out number, p_obese out number) is
    l_cur sys_refcursor;
    l_period date; l_scr number; l_low number; l_med number; l_high number; l_pct number;
    l_h number; l_o number; l_c number; l_sm number; l_cum number; l_chg number;
  begin
    p_screenings := 0; p_hyp := 0; p_obese := 0;
    l_cur := ncd_trend_pkg.get_trend(p_period);
    loop
      fetch l_cur into l_period, l_scr, l_low, l_med, l_high, l_pct, l_h, l_o, l_c, l_sm, l_cum, l_chg;
      exit when l_cur%notfound;
      p_screenings := p_screenings + l_scr;
      p_hyp := p_hyp + l_h;
      p_obese := p_obese + l_o;
    end loop;
    close l_cur;
  end totals;

  procedure cleanup is
  begin
    delete from notifications
     where alert_id in (select alert_id from alerts
                         where patient_id in (select patient_id from patients where full_name like 'Trend Test%'));
    delete from alerts where patient_id in (select patient_id from patients where full_name like 'Trend Test%');
    delete from follow_ups where patient_id in (select patient_id from patients where full_name like 'Trend Test%');
    delete from risk_assessments
     where screening_id in (select screening_id from screenings
                             where patient_id in (select patient_id from patients where full_name like 'Trend Test%'));
    delete from screenings where patient_id in (select patient_id from patients where full_name like 'Trend Test%');
    delete from patients where full_name like 'Trend Test%';
    commit;
  end cleanup;
begin
  cleanup;
  select district_id into l_district from districts where district_name = 'Gasabo';

  heading('TREND OF RISK AND DISEASE PER ROLE');
  login_as('nurse@ncdcare.test');
  try_sql('nurse reads the daily trend', 'declare c sys_refcursor; begin c := ncd_trend_pkg.get_trend(''DAY''); close c; end;', 'OK');
  try_sql('nurse reads the weekly trend', 'declare c sys_refcursor; begin c := ncd_trend_pkg.get_trend(''WEEK''); close c; end;', 'OK');
  try_sql('nurse reads the monthly trend', 'declare c sys_refcursor; begin c := ncd_trend_pkg.get_trend(''month''); close c; end;', 'OK');
  try_sql('an unknown period is refused', 'declare c sys_refcursor; begin c := ncd_trend_pkg.get_trend(''YEAR''); close c; end;', '-20330');
  login_as('doctor@ncdcare.test');
  try_sql('doctor reads the daily trend', 'declare c sys_refcursor; begin c := ncd_trend_pkg.get_trend(''DAY''); close c; end;', 'OK');
  login_as('manager@ncdcare.test');
  try_sql('district manager reads the daily trend', 'declare c sys_refcursor; begin c := ncd_trend_pkg.get_trend(''DAY''); close c; end;', 'OK');
  login_as('admin@ncdcare.test');
  try_sql('admin reads the daily trend', 'declare c sys_refcursor; begin c := ncd_trend_pkg.get_trend(''DAY''); close c; end;', '-20104');

  heading('THE TREND COUNTS ARE RIGHT');
  login_as('nurse@ncdcare.test');
  totals('DAY', b_scr, b_hyp, b_obese);
  l_p := ncd_patient_pkg.register_patient('Trend Test Patient', 'M', add_months(trunc(sysdate), -540), '0788000999', l_district);
  l_s := ncd_patient_pkg.record_screening(l_p, 34, 165, 105, 1, 1, 0, 4, 'trend test');
  totals('DAY', a_scr, a_hyp, a_obese);
  result_row('one more screening is counted', to_char(b_scr + 1), to_char(a_scr));
  result_row('one more screening with hypertension (165/105)', to_char(b_hyp + 1), to_char(a_hyp));
  result_row('one more screening with obesity (bmi 34)', to_char(b_obese + 1), to_char(a_obese));
  totals('MONTH', a_scr, a_hyp, a_obese);
  result_row('the monthly trend adds up to the same screenings as the daily one', to_char(b_scr + 1), to_char(a_scr));

  login_as('manager@ncdcare.test');
  totals('WEEK', l_total, a_hyp, a_obese);
  select count(*) into l_expected from v_screening_details;
  result_row('the manager trend adds up to all screenings of all centres', to_char(l_expected), to_char(l_total));

  ncd_security_pkg.logout;
  cleanup;
  line(chr(10) || rpad('=', 98, '='));
  line(l_pass || ' passed, ' || l_fail || ' failed');
exception
  when others then
    rollback;
    ncd_security_pkg.logout;
    cleanup;
    raise;
end;
/
