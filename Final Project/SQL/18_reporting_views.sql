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
  select count(*) into l_count from user_objects
   where object_name = 'NCD_PATIENT_PKG' and object_type = 'PACKAGE BODY' and status = 'VALID';
  if l_count = 0 then
    raise_application_error(-20002, 'ncd_patient_pkg not found or invalid - run 12_patient_screening_package.sql first');
  end if;
end;
/

create or replace view v_screening_latest_risk as
select s.screening_id, s.patient_id, s.centre_id, s.screening_date,
       ra.assessment_id, ra.risk_score, ra.risk_level, ra.method
  from screenings s
  left join (select r.assessment_id, r.screening_id, r.risk_score, r.risk_level, r.method,
                    row_number() over (partition by r.screening_id order by r.assessed_at desc, r.assessment_id desc) as rn
               from risk_assessments r) ra
         on ra.screening_id = s.screening_id and ra.rn = 1;

create or replace view v_patient_summary as
select p.patient_id, p.full_name, p.sex,
       floor(months_between(trunc(sysdate), p.date_of_birth) / 12) as age,
       d.district_name, h.centre_id, h.centre_name,
       ls.screening_date as last_screening_date,
       ls.risk_level     as last_risk_level,
       (select count(*) from alerts a where a.patient_id = p.patient_id and a.resolved_at is null) as open_alerts,
       (select count(*) from follow_ups f where f.patient_id = p.patient_id and f.status = 'Pending') as pending_followups,
       (select count(*) from follow_ups f where f.patient_id = p.patient_id and f.status = 'Defaulted') as defaulted_followups,
       case when exists (select 1 from diagnoses g where g.patient_id = p.patient_id and g.status = 'Confirmed')
            then 'Y' else 'N' end as confirmed_diagnosis
  from patients p
  join districts d on d.district_id = p.district_id
  join health_centres h on h.centre_id = p.registered_centre_id
  left join (select v.patient_id, v.screening_date, v.risk_level,
                    row_number() over (partition by v.patient_id order by v.screening_date desc, v.screening_id desc) as rn
               from v_screening_latest_risk v) ls
         on ls.patient_id = p.patient_id and ls.rn = 1;

create or replace view v_screening_details as
select s.screening_id, s.patient_id, p.full_name as patient_name, s.centre_id, h.centre_name,
       s.screening_date, s.bmi, s.systolic_bp, s.diastolic_bp, s.high_chol, s.smoker, s.phys_activity, s.gen_health,
       u.full_name as screened_by_name, lr.risk_score, lr.risk_level
  from screenings s
  join patients p on p.patient_id = s.patient_id
  join health_centres h on h.centre_id = s.centre_id
  join app_users u on u.user_id = s.screened_by
  left join v_screening_latest_risk lr on lr.screening_id = s.screening_id;

create or replace view v_clinical_summary as
select g.diagnosis_id, g.patient_id, p.full_name as patient_name, p.registered_centre_id as centre_id,
       g.condition, g.status, g.diagnosis_date, u.full_name as diagnosed_by_name,
       (select count(*) from care_plans c where c.diagnosis_id = g.diagnosis_id) as care_plans,
       (select count(*) from referrals r where r.diagnosis_id = g.diagnosis_id) as referrals
  from diagnoses g
  join patients p on p.patient_id = g.patient_id
  join app_users u on u.user_id = g.diagnosed_by;

create or replace view v_followup_status as
select f.followup_id, f.patient_id, p.full_name as patient_name, f.centre_id, h.centre_name,
       f.scheduled_date, f.completed_date, f.status,
       case when f.status in ('Pending', 'Defaulted') and f.scheduled_date < trunc(sysdate)
            then trunc(sysdate) - f.scheduled_date else 0 end as days_overdue
  from follow_ups f
  join patients p on p.patient_id = f.patient_id
  join health_centres h on h.centre_id = f.centre_id;

create or replace view v_district_risk_summary as
select d.district_name,
       count(distinct p.patient_id) as patients,
       count(s.screening_id) as screenings,
       sum(case when s.risk_level = 'Low' then 1 else 0 end) as low_risk,
       sum(case when s.risk_level = 'Medium' then 1 else 0 end) as medium_risk,
       sum(case when s.risk_level = 'High' then 1 else 0 end) as high_risk,
       sum(case when s.screening_id is not null and s.risk_level is null then 1 else 0 end) as not_assessed,
       round(100 * sum(case when s.risk_level = 'High' then 1 else 0 end) / nullif(count(s.screening_id), 0), 1) as high_risk_pct
  from districts d
  left join patients p on p.district_id = d.district_id
  left join v_screening_latest_risk s on s.patient_id = p.patient_id
 group by d.district_name;

create or replace view v_district_followup_summary as
select d.district_name,
       sum(case when f.status = 'Pending' then 1 else 0 end) as pending,
       sum(case when f.status = 'Done' then 1 else 0 end) as done,
       sum(case when f.status = 'Defaulted' then 1 else 0 end) as defaulted,
       count(f.followup_id) as total,
       round(100 * sum(case when f.status = 'Defaulted' then 1 else 0 end) / nullif(count(f.followup_id), 0), 1) as defaulted_pct
  from districts d
  left join patients p on p.district_id = d.district_id
  left join follow_ups f on f.patient_id = p.patient_id
 group by d.district_name;

create or replace view v_district_alert_summary as
select d.district_name, a.alert_type, a.severity,
       sum(case when a.resolved_at is null then 1 else 0 end) as open_alerts,
       sum(case when a.resolved_at is not null then 1 else 0 end) as resolved_alerts
  from alerts a
  join patients p on p.patient_id = a.patient_id
  join districts d on d.district_id = p.district_id
 group by d.district_name, a.alert_type, a.severity;

create or replace view v_monthly_screenings as
select d.district_name, to_char(s.screening_date, 'yyyy-mm') as month, count(*) as screenings
  from screenings s
  join patients p on p.patient_id = s.patient_id
  join districts d on d.district_id = p.district_id
 group by d.district_name, to_char(s.screening_date, 'yyyy-mm');

create or replace view v_age_group_risk as
select case when age < 30 then '18-29' when age < 40 then '30-39' when age < 50 then '40-49'
            when age < 60 then '50-59' else '60+' end as age_group,
       sex,
       count(*) as patients,
       sum(case when last_risk_level = 'Low' then 1 else 0 end) as low_risk,
       sum(case when last_risk_level = 'Medium' then 1 else 0 end) as medium_risk,
       sum(case when last_risk_level = 'High' then 1 else 0 end) as high_risk,
       sum(case when last_risk_level is null then 1 else 0 end) as not_assessed
  from v_patient_summary
 group by case when age < 30 then '18-29' when age < 40 then '30-39' when age < 50 then '40-49'
               when age < 60 then '50-59' else '60+' end, sex;

create or replace view v_survey_prevalence as
select r.age as age_category,
       decode(r.sex, 0, 'F', 1, 'M') as sex,
       count(*) as respondents,
       sum(r.diabetes_binary) as diabetic,
       round(100 * sum(r.diabetes_binary) / count(*), 1) as prevalence_pct
  from brfss_respondents r
 group by r.age, r.sex;

create or replace view v_survey_cleaning_summary as
select b.batch_id, r.column_name, r.reject_reason, count(*) as rows_rejected
  from rejected_rows r
  join import_batches b on b.batch_id = r.batch_id
 where b.batch_id = (select max(batch_id) from import_batches)
 group by b.batch_id, r.column_name, r.reject_reason;

create or replace package ncd_report_pkg as

  function get_district_risk return sys_refcursor;
  function get_district_followups return sys_refcursor;
  function get_district_alerts return sys_refcursor;
  function get_monthly_screenings return sys_refcursor;
  function get_age_group_risk return sys_refcursor;
  function get_survey_prevalence return sys_refcursor;
  function get_survey_cleaning return sys_refcursor;

  function get_centre_patients return sys_refcursor;
  function get_centre_screenings return sys_refcursor;
  function get_centre_followups return sys_refcursor;

  function get_centre_clinical return sys_refcursor;
end ncd_report_pkg;
/

show errors

create or replace package body ncd_report_pkg as

  function get_district_risk return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_view_aggregates);
    open l_cursor for select * from v_district_risk_summary order by district_name;
    return l_cursor;
  end get_district_risk;

  function get_district_followups return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_view_aggregates);
    open l_cursor for select * from v_district_followup_summary order by district_name;
    return l_cursor;
  end get_district_followups;

  function get_district_alerts return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_view_aggregates);
    open l_cursor for select * from v_district_alert_summary order by district_name, alert_type, severity;
    return l_cursor;
  end get_district_alerts;

  function get_monthly_screenings return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_view_aggregates);
    open l_cursor for select * from v_monthly_screenings order by month, district_name;
    return l_cursor;
  end get_monthly_screenings;

  function get_age_group_risk return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_view_aggregates);
    open l_cursor for select * from v_age_group_risk order by age_group, sex;
    return l_cursor;
  end get_age_group_risk;

  function get_survey_prevalence return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_view_aggregates);
    open l_cursor for select * from v_survey_prevalence order by age_category, sex;
    return l_cursor;
  end get_survey_prevalence;

  function get_survey_cleaning return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_view_aggregates);
    open l_cursor for select * from v_survey_cleaning_summary order by rows_rejected desc;
    return l_cursor;
  end get_survey_cleaning;

  function get_centre_patients return sys_refcursor is
    l_centre number;
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_view_centre_patients);
    l_centre := ncd_security_pkg.current_centre_id;
    open l_cursor for select * from v_patient_summary where centre_id = l_centre order by full_name;
    return l_cursor;
  end get_centre_patients;

  function get_centre_screenings return sys_refcursor is
    l_centre number;
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_view_centre_patients);
    l_centre := ncd_security_pkg.current_centre_id;
    open l_cursor for select * from v_screening_details where centre_id = l_centre order by screening_date desc, screening_id desc;
    return l_cursor;
  end get_centre_screenings;

  function get_centre_followups return sys_refcursor is
    l_centre number;
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_view_centre_patients);
    l_centre := ncd_security_pkg.current_centre_id;
    open l_cursor for select * from v_followup_status where centre_id = l_centre order by scheduled_date, followup_id;
    return l_cursor;
  end get_centre_followups;

  function get_centre_clinical return sys_refcursor is
    l_centre number;
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_diagnose);
    l_centre := ncd_security_pkg.current_centre_id;
    open l_cursor for select * from v_clinical_summary where centre_id = l_centre order by diagnosis_date desc, diagnosis_id desc;
    return l_cursor;
  end get_centre_clinical;

end ncd_report_pkg;
/

show errors

column object_name format a30
column object_type format a14
column status      format a8
select object_name, object_type, status
  from user_objects
 where object_name in ('V_SCREENING_LATEST_RISK', 'V_PATIENT_SUMMARY', 'V_SCREENING_DETAILS', 'V_CLINICAL_SUMMARY',
                       'V_FOLLOWUP_STATUS', 'V_DISTRICT_RISK_SUMMARY', 'V_DISTRICT_FOLLOWUP_SUMMARY',
                       'V_DISTRICT_ALERT_SUMMARY', 'V_MONTHLY_SCREENINGS', 'V_AGE_GROUP_RISK',
                       'V_SURVEY_PREVALENCE', 'V_SURVEY_CLEANING_SUMMARY', 'NCD_REPORT_PKG')
 order by object_type, object_name;

select count(*) as personal_columns
  from user_tab_columns
 where (table_name like 'V\_DISTRICT\_%' escape '\' or table_name in ('V_MONTHLY_SCREENINGS', 'V_AGE_GROUP_RISK',
                                                                      'V_SURVEY_PREVALENCE', 'V_SURVEY_CLEANING_SUMMARY'))
   and column_name in ('FULL_NAME', 'PATIENT_NAME', 'PHONE', 'PATIENT_ID', 'DATE_OF_BIRTH', 'EMAIL');

declare
  c_pwd  constant varchar2(20) := 'Ncd@2026';
  l_pass number := 0;
  l_fail number := 0;
  l_nurse     number;
  l_centre    number;
  l_district  number;
  l_p         number;
  l_scr       number;
  l_n         number;
  l_before    number;
  l_after     number;
  l_survey    number;
  l_view      number;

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

  procedure try_func (p_label in varchar2, p_block in varchar2, p_expected in varchar2, p_result out number) is
    l_actual varchar2(20);
  begin
    p_result := null;
    begin
      execute immediate p_block using out p_result;
      l_actual := 'OK';
    exception
      when others then
        l_actual := to_char(sqlcode);
        p_result := null;
    end;
    result_row(p_label, p_expected, l_actual);
  end try_func;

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
  procedure cleanup is
  begin
    delete from notifications
     where alert_id in (select alert_id from alerts
                         where patient_id in (select patient_id from patients where full_name like 'Report Test%'));
    delete from alerts where patient_id in (select patient_id from patients where full_name like 'Report Test%');
    delete from follow_ups where patient_id in (select patient_id from patients where full_name like 'Report Test%');
    delete from risk_assessments
     where screening_id in (select screening_id from screenings
                             where patient_id in (select patient_id from patients where full_name like 'Report Test%'));
    delete from screenings where patient_id in (select patient_id from patients where full_name like 'Report Test%');
    delete from patients where full_name like 'Report Test%';
    commit;
  end cleanup;

  function high_risk_gasabo return number is
    l_count number;
  begin
    select nvl(max(high_risk), 0) into l_count from v_district_risk_summary where district_name = 'Gasabo';
    return l_count;
  end high_risk_gasabo;
begin
  cleanup;
  select user_id into l_nurse from app_users where email = 'nurse@ncdcare.test';
  select centre_id into l_centre from health_centres where centre_name = 'Gasabo Health Centre';
  select district_id into l_district from districts where district_name = 'Gasabo';

  l_before := high_risk_gasabo;

  login_as('doctor@ncdcare.test');
  insert into patients (full_name, sex, date_of_birth, district_id, registered_centre_id)
  values ('Report Test Patient', 'F', add_months(trunc(sysdate), -540), l_district, l_centre)
  returning patient_id into l_p;
  insert into screenings (patient_id, centre_id, screened_by, screening_date, bmi, systolic_bp, diastolic_bp)
  values (l_p, l_centre, l_nurse, trunc(sysdate), 35, 170, 105) returning screening_id into l_scr;
  insert into risk_assessments (screening_id, risk_score, risk_level, method)
  values (l_scr, 0.9, 'High', 'report test high');

  heading('THE VIEWS FOLLOW THE DATA');
  l_after := high_risk_gasabo;
  result_row('the Gasabo district summary counts the new High risk screening', '1', to_char(l_after - l_before));
  select count(*) into l_n from v_patient_summary where patient_id = l_p and last_risk_level = 'High' and open_alerts >= 0;
  result_row('the patient summary shows the High latest risk', '1', to_char(l_n));
  select count(*) into l_n from v_screening_details where patient_id = l_p and risk_level = 'High';
  result_row('the screening details show the High risk', '1', to_char(l_n));
  select count(*) into l_n from v_followup_status where patient_id = l_p and status = 'Pending';
  result_row('the automatic follow-up of the High risk is in the follow-up status', '1', to_char(l_n));
  select nvl(sum(respondents), 0) into l_survey from v_survey_prevalence;
  select count(*) into l_view from brfss_respondents;
  result_row('the survey prevalence view covers every cleaned respondent', to_char(l_view), to_char(l_survey));

  heading('THE DISTRICT HEALTH MANAGER SEES ONLY AGGREGATES');
  login_as('manager@ncdcare.test');
  try_sql('manager reads the district risk summary',
    'declare c sys_refcursor; begin c := ncd_report_pkg.get_district_risk; close c; end;', 'OK');
  try_sql('manager reads the district follow-up summary',
    'declare c sys_refcursor; begin c := ncd_report_pkg.get_district_followups; close c; end;', 'OK');
  try_sql('manager reads the district alert summary',
    'declare c sys_refcursor; begin c := ncd_report_pkg.get_district_alerts; close c; end;', 'OK');
  try_sql('manager reads the monthly screenings',
    'declare c sys_refcursor; begin c := ncd_report_pkg.get_monthly_screenings; close c; end;', 'OK');
  try_sql('manager reads the age group report',
    'declare c sys_refcursor; begin c := ncd_report_pkg.get_age_group_risk; close c; end;', 'OK');
  try_sql('manager reads the survey prevalence',
    'declare c sys_refcursor; begin c := ncd_report_pkg.get_survey_prevalence; close c; end;', 'OK');
  try_sql('manager reads the survey cleaning summary',
    'declare c sys_refcursor; begin c := ncd_report_pkg.get_survey_cleaning; close c; end;', 'OK');
  try_sql('manager reads the patients of a centre',
    'declare c sys_refcursor; begin c := ncd_report_pkg.get_centre_patients; close c; end;', '-20104');
  try_sql('manager reads the screenings of a centre',
    'declare c sys_refcursor; begin c := ncd_report_pkg.get_centre_screenings; close c; end;', '-20104');
  try_sql('manager reads the clinical report',
    'declare c sys_refcursor; begin c := ncd_report_pkg.get_centre_clinical; close c; end;', '-20104');

  heading('NURSES AND DOCTORS SEE THEIR OWN HEALTH CENTRE');
  login_as('nurse@ncdcare.test');
  try_sql('nurse reads the patients of the own centre',
    'declare c sys_refcursor; begin c := ncd_report_pkg.get_centre_patients; close c; end;', 'OK');
  try_sql('nurse reads the screenings of the own centre',
    'declare c sys_refcursor; begin c := ncd_report_pkg.get_centre_screenings; close c; end;', 'OK');
  try_sql('nurse reads the follow-ups of the own centre',
    'declare c sys_refcursor; begin c := ncd_report_pkg.get_centre_followups; close c; end;', 'OK');
  try_sql('nurse reads the clinical report',
    'declare c sys_refcursor; begin c := ncd_report_pkg.get_centre_clinical; close c; end;', '-20104');
  try_sql('nurse reads the district risk summary',
    'declare c sys_refcursor; begin c := ncd_report_pkg.get_district_risk; close c; end;', '-20104');
  login_as('doctor@ncdcare.test');
  try_sql('doctor reads the clinical report',
    'declare c sys_refcursor; begin c := ncd_report_pkg.get_centre_clinical; close c; end;', 'OK');
  login_as('admin@ncdcare.test');
  try_sql('admin reads the patients of a centre',
    'declare c sys_refcursor; begin c := ncd_report_pkg.get_centre_patients; close c; end;', '-20104');
  try_sql('admin reads the district risk summary',
    'declare c sys_refcursor; begin c := ncd_report_pkg.get_district_risk; close c; end;', '-20104');
  ncd_security_pkg.logout;
  try_sql('nobody is logged in and reads a report',
    'declare c sys_refcursor; begin c := ncd_report_pkg.get_district_risk; close c; end;', '-20103');

  heading('THE OWN CENTRE FILTER');
  select count(*) into l_n from v_patient_summary
   where patient_id = l_p
     and centre_id = (select centre_id from app_users where email = 'doctor2@ncdcare.test');
  result_row('the patient is not in the Kicukiro centre report', '0', to_char(l_n));
  select count(*) into l_n from v_patient_summary
   where patient_id = l_p
     and centre_id = (select centre_id from app_users where email = 'nurse@ncdcare.test');
  result_row('the patient is in the Gasabo centre report', '1', to_char(l_n));

  cleanup;
  line(chr(10) || rpad('=', 98, '='));
  line(l_pass || ' passed, ' || l_fail || ' failed');
exception
  when others then
    rollback;
    cleanup;
    ncd_security_pkg.logout;
    raise;
end;
/
