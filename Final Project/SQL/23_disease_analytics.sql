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
  select count(*) into l_count from user_tables where table_name = 'BRFSS_RESPONDENTS';
  if l_count = 0 then
    raise_application_error(-20002, 'brfss_respondents not found - run 03_create_tables.sql and 06_clean_package.sql first');
  end if;
end;
/

create or replace view v_survey_disease_prevalence as
with t as (
  select count(*) as n,
         sum(diabetes_binary) as diabetes,
         sum(highbp) as hypertension,
         sum(highchol) as high_chol,
         sum(heartdiseaseorattack) as heart,
         sum(stroke) as stroke,
         sum(case when bmi >= 30 then 1 else 0 end) as obesity
    from brfss_respondents
)
select 'Hypertension' as disease, n as respondents, hypertension as cases, round(100 * hypertension / n, 1) as prevalence_pct, 1 as sort_order from t
union all select 'High cholesterol', n, high_chol, round(100 * high_chol / n, 1), 2 from t
union all select 'Obesity (BMI 30+)', n, obesity, round(100 * obesity / n, 1), 3 from t
union all select 'Diabetes', n, diabetes, round(100 * diabetes / n, 1), 4 from t
union all select 'Heart disease or attack', n, heart, round(100 * heart / n, 1), 5 from t
union all select 'Stroke', n, stroke, round(100 * stroke / n, 1), 6 from t;

create or replace view v_survey_disease_by_age as
select age as age_category,
       decode(age, 1, '18-24', 2, '25-29', 3, '30-34', 4, '35-39', 5, '40-44', 6, '45-49', 7, '50-54',
                   8, '55-59', 9, '60-64', 10, '65-69', 11, '70-74', 12, '75-79', 13, '80+') as age_group,
       count(*) as respondents,
       round(100 * avg(diabetes_binary), 1) as diabetes_pct,
       round(100 * avg(highbp), 1) as hypertension_pct,
       round(100 * avg(highchol), 1) as high_cholesterol_pct,
       round(100 * avg(heartdiseaseorattack), 1) as heart_disease_pct,
       round(100 * avg(stroke), 1) as stroke_pct,
       round(100 * avg(case when bmi >= 30 then 1 else 0 end), 1) as obesity_pct
  from brfss_respondents
 group by age;

create or replace view v_survey_comorbidity as
with g as (
  select diabetes_binary as dm,
         avg(highbp) as h, avg(highchol) as c, avg(heartdiseaseorattack) as hd, avg(stroke) as s,
         avg(case when bmi >= 30 then 1 else 0 end) as o
    from brfss_respondents
   group by diabetes_binary
)
select 'Hypertension' as condition_name,
       round(100 * max(case when dm = 1 then h end), 1) as pct_with_diabetes,
       round(100 * max(case when dm = 0 then h end), 1) as pct_without_diabetes,
       round(max(case when dm = 1 then h end) / max(case when dm = 0 then h end), 2) as ratio, 1 as sort_order from g
union all
select 'High cholesterol', round(100 * max(case when dm = 1 then c end), 1), round(100 * max(case when dm = 0 then c end), 1),
       round(max(case when dm = 1 then c end) / max(case when dm = 0 then c end), 2), 2 from g
union all
select 'Obesity (BMI 30+)', round(100 * max(case when dm = 1 then o end), 1), round(100 * max(case when dm = 0 then o end), 1),
       round(max(case when dm = 1 then o end) / max(case when dm = 0 then o end), 2), 3 from g
union all
select 'Heart disease or attack', round(100 * max(case when dm = 1 then hd end), 1), round(100 * max(case when dm = 0 then hd end), 1),
       round(max(case when dm = 1 then hd end) / max(case when dm = 0 then hd end), 2), 4 from g
union all
select 'Stroke', round(100 * max(case when dm = 1 then s end), 1), round(100 * max(case when dm = 0 then s end), 1),
       round(max(case when dm = 1 then s end) / max(case when dm = 0 then s end), 2), 5 from g;

create or replace package ncd_disease_analytics_pkg as
  function get_prevalence return sys_refcursor;
  function get_prevalence_by_age return sys_refcursor;
  function get_comorbidity return sys_refcursor;
end ncd_disease_analytics_pkg;
/

show errors

create or replace package body ncd_disease_analytics_pkg as

  procedure check_access is
  begin
    if not (ncd_security_pkg.has_permission(ncd_security_pkg.c_view_aggregates)
            or ncd_security_pkg.has_permission(ncd_security_pkg.c_view_centre_patients)) then
      raise_application_error(-20104, 'permission denied');
    end if;
  end check_access;

  function get_prevalence return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    check_access;
    open l_cursor for select * from v_survey_disease_prevalence order by sort_order;
    return l_cursor;
  end get_prevalence;

  function get_prevalence_by_age return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    check_access;
    open l_cursor for select * from v_survey_disease_by_age order by age_category;
    return l_cursor;
  end get_prevalence_by_age;

  function get_comorbidity return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    check_access;
    open l_cursor for select * from v_survey_comorbidity order by sort_order;
    return l_cursor;
  end get_comorbidity;

end ncd_disease_analytics_pkg;
/

show errors

column object_name format a32
column object_type format a14
column status      format a8
select object_name, object_type, status
  from user_objects
 where object_name in ('V_SURVEY_DISEASE_PREVALENCE', 'V_SURVEY_DISEASE_BY_AGE', 'V_SURVEY_COMORBIDITY', 'NCD_DISEASE_ANALYTICS_PKG')
 order by object_name, object_type;

column disease format a26
select disease, respondents, cases, prevalence_pct from v_survey_disease_prevalence order by sort_order;

declare
  c_pwd  constant varchar2(20) := 'Ncd@2026';
  l_pass number := 0;
  l_fail number := 0;
  l_cur       sys_refcursor;
  l_disease   varchar2(50);
  l_n         number;
  l_cases     number;
  l_pct       number;
  l_sort      number;
  l_rows      number;
  l_expected  number;
  l_diabetes  number;
  l_cond      varchar2(50);
  l_with      number;
  l_without   number;
  l_ratio     number;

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
begin
  heading('DISEASE ANALYTICS PER ROLE');
  login_as('nurse@ncdcare.test');
  try_sql('nurse reads the prevalence', 'declare c sys_refcursor; begin c := ncd_disease_analytics_pkg.get_prevalence; close c; end;', 'OK');
  login_as('doctor@ncdcare.test');
  try_sql('doctor reads the prevalence by age', 'declare c sys_refcursor; begin c := ncd_disease_analytics_pkg.get_prevalence_by_age; close c; end;', 'OK');
  login_as('manager@ncdcare.test');
  try_sql('district manager reads the comorbidity', 'declare c sys_refcursor; begin c := ncd_disease_analytics_pkg.get_comorbidity; close c; end;', 'OK');
  login_as('admin@ncdcare.test');
  try_sql('admin reads the prevalence', 'declare c sys_refcursor; begin c := ncd_disease_analytics_pkg.get_prevalence; close c; end;', '-20104');
  ncd_security_pkg.logout;

  heading('THE NUMBERS ARE RIGHT');
  login_as('manager@ncdcare.test');
  l_cur := ncd_disease_analytics_pkg.get_prevalence;
  l_rows := 0;
  loop
    fetch l_cur into l_disease, l_n, l_cases, l_pct, l_sort;
    exit when l_cur%notfound;
    l_rows := l_rows + 1;
    if l_disease = 'Diabetes' then
      l_diabetes := l_pct;
    end if;
  end loop;
  close l_cur;
  result_row('six diseases are listed', '6', to_char(l_rows));
  select round(100 * sum(diabetes_binary) / count(*), 1) into l_expected from brfss_respondents;
  result_row('diabetes prevalence equals the one computed from the survey', to_char(l_expected), to_char(l_diabetes));

  l_cur := ncd_disease_analytics_pkg.get_comorbidity;
  l_rows := 0;
  l_with := null;
  loop
    fetch l_cur into l_cond, l_with, l_without, l_ratio, l_sort;
    exit when l_cur%notfound;
    l_rows := l_rows + 1;
    if l_cond = 'Hypertension' then
      l_expected := case when l_with > l_without then 1 else 0 end;
    end if;
  end loop;
  close l_cur;
  result_row('five conditions are compared with diabetes', '5', to_char(l_rows));
  result_row('hypertension is more common among people with diabetes', '1', to_char(l_expected));

  select count(*) into l_rows from v_survey_disease_by_age;
  result_row('13 age groups are listed', '13', to_char(l_rows));

  ncd_security_pkg.logout;
  line(chr(10) || rpad('=', 98, '='));
  line(l_pass || ' passed, ' || l_fail || ' failed');
exception
  when others then
    ncd_security_pkg.logout;
    raise;
end;
/
