set verify off
set serveroutput on size unlimited
set linesize 220
set pagesize 200
set feedback on

define t_core = "'ROLES','APP_USERS','USER_ROLES','DISTRICTS','HEALTH_CENTRES','PATIENTS','SCREENINGS','RISK_ASSESSMENTS','DIAGNOSES','CARE_PLANS','FOLLOW_UPS','REFERRALS','ALERTS','IMPORT_BATCHES','STG_BRFSS_2015','BRFSS_RESPONDENTS','REJECTED_ROWS','AUDIT_LOG','SYSTEM_CONFIG','NOTIFICATIONS'"
define t_all = "&t_core,'EXT_BRFSS_2015'"
define t_views = "'V_SCREENING_LATEST_RISK','V_PATIENT_SUMMARY','V_SCREENING_DETAILS','V_CLINICAL_SUMMARY','V_FOLLOWUP_STATUS','V_DISTRICT_RISK_SUMMARY','V_DISTRICT_FOLLOWUP_SUMMARY','V_DISTRICT_ALERT_SUMMARY','V_MONTHLY_SCREENINGS','V_AGE_GROUP_RISK','V_SURVEY_PREVALENCE','V_SURVEY_CLEANING_SUMMARY','V_AUDIT_HISTORY','V_RISK_TRAINING_DATA','V_PATIENT_CONDITIONS','V_DISTRICT_CONDITIONS','V_SURVEY_DISEASE_PREVALENCE','V_SURVEY_DISEASE_BY_AGE','V_SURVEY_COMORBIDITY','V_TREND_BASE','V_AI_DISEASE_PREVALENCE','V_AI_COMORBIDITY','V_AI_DISTRICT_RISK','V_AI_AGE_GROUP_RISK','V_AI_MONTHLY_SCREENINGS','V_AI_FOLLOWUP_SUMMARY'"
define t_packages = "'NCD_IMPORT_PKG','NCD_CLEAN_PKG','NCD_SECURITY_PKG','NCD_TRG_SUPPORT_PKG','NCD_PATIENT_PKG','NCD_REFERENCE_PKG','NCD_CLINICAL_PKG','NCD_FOLLOWUP_PKG','NCD_FOLLOWUP_JOB_PKG','NCD_ALERT_PKG','NCD_AUDIT_PKG','NCD_REPORT_PKG','NCD_RISK_PKG','NCD_CONDITION_PKG','NCD_DISEASE_ANALYTICS_PKG','NCD_TREND_PKG','NCD_REFERRAL_REQUEST_PKG'"
define t_triggers = "'TRG_PATIENTS_AGE_BI','TRG_SCREENINGS_DATE_BI','TRG_SCREENINGS_ROLE_BI','TRG_DIAGNOSES_DOCTOR_BI','TRG_DIAGNOSES_DELETE_BD','TRG_DIAGNOSES_CHANGE_BU','TRG_DIAGNOSES_AUDIT_AIU','TRG_CAREPLANS_DOCTOR_BI','TRG_FOLLOWUPS_DATE_BI','TRG_FOLLOWUPS_WINDOW_BIU','TRG_RISK_HIGH_FOLLOWUP_AIU','TRG_REFERRALS_BASIS_BIU','TRG_REFERRALS_DOCTOR_BIU','TRG_AUDIT_LOG_IMMUTABLE_BUD','TRG_RISK_HIGH_ALERT_AIU','TRG_FU_DEFAULTED_ALERT_AU','TRG_PATIENTS_AUDIT_AIUD','TRG_SCREENINGS_AUDIT_AIUD','TRG_RISK_AUDIT_AIU','TRG_FOLLOWUPS_AUDIT_AIUD','TRG_REFERRALS_AUDIT_AIU','TRG_CAREPLANS_AUDIT_AIU','TRG_REFERRALS_REQUEST_AI'"

begin
  if user <> 'NCD_CARE' then
    raise_application_error(-20001, 'connected as ' || user || ' - run this script as ncd_care');
  end if;
end;
/

begin
  dbms_utility.compile_schema(schema => user, compile_all => false);
exception
  when others then
    null;
end;
/

column check_name format a52
column expected   format 99999
column actual     format 99999
column result     format a6
with checks as (
  select 1 as sort_no, 'tables (20 core + the external table)' as check_name, 21 as expected,
         (select count(*) from user_tables where table_name in (&t_all)) as actual from dual
  union all
  select 2, 'columns of the 20 core tables', 167,
         (select count(*) from user_tab_columns where table_name in (&t_core)) from dual
  union all
  select 3, 'primary keys', 19,
         (select count(*) from user_constraints where constraint_type = 'P' and table_name in (&t_core)) from dual
  union all
  select 4, 'foreign keys', 29,
         (select count(*) from user_constraints where constraint_type = 'R' and table_name in (&t_core)) from dual
  union all
  select 5, 'unique constraints', 7,
         (select count(*) from user_constraints where constraint_type = 'U' and table_name in (&t_core)) from dual
  union all
  select 6, 'named check constraints (ck_...)', 45,
         (select count(*) from user_constraints
           where constraint_type = 'C' and constraint_name like 'CK\_%' escape '\' and table_name in (&t_core)) from dual
  union all
  select 7, 'foreign key indexes (ix_...)', 25,
         (select count(*) from user_indexes where index_name like 'IX\_%' escape '\' and table_name in (&t_core)) from dual
  union all
  select 8, 'disabled constraints', 0,
         (select count(*) from user_constraints where table_name in (&t_core) and status <> 'ENABLED') from dual
  union all
  select 9, 'views (valid)', 26,
         (select count(*) from user_objects where object_type = 'VIEW' and status = 'VALID' and object_name in (&t_views)) from dual
  union all
  select 10, 'package specifications (valid)', 17,
         (select count(*) from user_objects where object_type = 'PACKAGE' and status = 'VALID' and object_name in (&t_packages)) from dual
  union all
  select 11, 'package bodies (valid)', 17,
         (select count(*) from user_objects where object_type = 'PACKAGE BODY' and status = 'VALID' and object_name in (&t_packages)) from dual
  union all
  select 12, 'triggers (enabled)', 23,
         (select count(*) from user_triggers where status = 'ENABLED' and trigger_name in (&t_triggers)) from dual
  union all
  select 13, 'scheduled job NCD_DEFAULTED_FOLLOWUP_JOB (enabled)', 1,
         (select count(*) from user_scheduler_jobs where job_name = 'NCD_DEFAULTED_FOLLOWUP_JOB' and enabled = 'TRUE') from dual
  union all
  select 14, 'invalid objects of any kind', 0,
         (select count(*) from user_objects where status <> 'VALID') from dual
  union all
  select 15, 'roles', 4, (select count(*) from roles) from dual
  union all
  select 16, 'system settings', 12, (select count(*) from system_config) from dual
  union all
  select 17, 'test users (@ncdcare.test)', 5, (select count(*) from app_users where email like '%@ncdcare.test') from dual
  union all
  select 18, 'test patients left behind by the tests', 0,
         (select count(*) from patients
           where full_name like 'Pkg Test%' or full_name like 'Clin Test%' or full_name like 'Fu Test%'
              or full_name like 'Job Test%' or full_name like 'Alert Test%' or full_name like 'Hist Test%'
              or full_name like 'Report Test%' or full_name like 'Risk Test%' or full_name like 'E2E Test%'
              or full_name like 'Rule Test%' or full_name like 'Trigger Test%' or full_name like 'Security Test%') from dual
),
graded as (
  select sort_no, check_name, expected, actual,
         case when expected = actual then 'PASS' else 'FAIL' end as result
    from checks
)
select check_name, expected, actual, result
  from (select 1 as s, sort_no as n, check_name, expected, actual, result from graded
        union all
        select 2, 0, 'ALL CHECKS (lines that pass / lines checked)', count(*),
               sum(case when result = 'PASS' then 1 else 0 end),
               case when sum(case when result = 'FAIL' then 1 else 0 end) = 0 then 'PASS' else 'FAIL' end
          from graded)
 order by s, n;

column problem     format a10
column object_type format a14
column object_name format a32
select 'MISSING' as problem, 'TABLE' as object_type, e.column_value as object_name
  from table(sys.odcivarchar2list(&t_all)) e
 where not exists (select 1 from user_tables t where t.table_name = e.column_value)
union all
select 'MISSING', 'VIEW', e.column_value
  from table(sys.odcivarchar2list(&t_views)) e
 where not exists (select 1 from user_objects o where o.object_type = 'VIEW' and o.object_name = e.column_value)
union all
select 'MISSING', 'PACKAGE', e.column_value
  from table(sys.odcivarchar2list(&t_packages)) e
 where not exists (select 1 from user_objects o where o.object_type = 'PACKAGE BODY' and o.object_name = e.column_value)
union all
select 'MISSING', 'TRIGGER', e.column_value
  from table(sys.odcivarchar2list(&t_triggers)) e
 where not exists (select 1 from user_triggers t where t.trigger_name = e.column_value)
union all
select 'INVALID', object_type, object_name
  from user_objects
 where status <> 'VALID'
 order by 1, 2, 3;

column status format a10
select 'PACKAGE' as object_type, object_name, status
  from user_objects
 where object_type = 'PACKAGE BODY' and object_name in (&t_packages)
union all
select 'VIEW', object_name, status
  from user_objects
 where object_type = 'VIEW' and object_name in (&t_views)
union all
select 'TRIGGER', trigger_name, status
  from user_triggers
 where trigger_name in (&t_triggers)
 order by 1, 2;

column job_name        format a30
column enabled         format a8
column repeat_interval format a42
select job_name, enabled, repeat_interval, to_char(next_run_date, 'yyyy-mm-dd hh24:mi') as next_run
  from user_scheduler_jobs
 where job_name = 'NCD_DEFAULTED_FOLLOWUP_JOB';

column table_name format a22
select 'STG_BRFSS_2015' as table_name, count(*) as row_count from stg_brfss_2015
union all select 'BRFSS_RESPONDENTS', count(*) from brfss_respondents
union all select 'REJECTED_ROWS', count(*) from rejected_rows
union all select 'IMPORT_BATCHES', count(*) from import_batches
union all select 'PATIENTS', count(*) from patients
union all select 'SCREENINGS', count(*) from screenings
union all select 'RISK_ASSESSMENTS', count(*) from risk_assessments
union all select 'DIAGNOSES', count(*) from diagnoses
union all select 'FOLLOW_UPS', count(*) from follow_ups
union all select 'ALERTS', count(*) from alerts
union all select 'AUDIT_LOG', count(*) from audit_log;
