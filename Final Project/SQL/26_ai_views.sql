set verify off
set serveroutput on size unlimited
set linesize 200

declare
  l_count number;
begin
  if user <> 'NCD_CARE' then
    raise_application_error(-20001, 'connected as ' || user || ' - run this script as ncd_care');
  end if;
  select count(*) into l_count from all_users where username = 'AI_READER';
  if l_count = 0 then
    raise_application_error(-20002, 'user ai_reader not found - run 26_ai_reader_user.sql as sys first');
  end if;
end;
/

create or replace view v_ai_disease_prevalence as select * from v_survey_disease_prevalence;
create or replace view v_ai_comorbidity        as select * from v_survey_comorbidity;
create or replace view v_ai_district_risk      as select * from v_district_risk_summary;
create or replace view v_ai_age_group_risk     as select * from v_age_group_risk;
create or replace view v_ai_monthly_screenings as select * from v_monthly_screenings;
create or replace view v_ai_followup_summary   as select * from v_district_followup_summary;

grant select on v_ai_disease_prevalence to ai_reader;
grant select on v_ai_comorbidity        to ai_reader;
grant select on v_ai_district_risk      to ai_reader;
grant select on v_ai_age_group_risk     to ai_reader;
grant select on v_ai_monthly_screenings to ai_reader;
grant select on v_ai_followup_summary   to ai_reader;

column object_name format a28
select object_name, status from user_objects where object_name like 'V\_AI\_%' escape '\' order by object_name;

column table_name format a28
select table_name, privilege from user_tab_privs where grantee = 'AI_READER' order by table_name;

select case when (select count(*) from user_objects where object_name like 'V\_AI\_%' escape '\' and status = 'VALID') = 6
             and (select count(*) from user_tab_privs where grantee = 'AI_READER' and privilege = 'SELECT') = 6
             and (select count(*) from user_tab_privs where grantee = 'AI_READER' and privilege <> 'SELECT') = 0
            then 'PASS' else 'FAIL' end as ai_reader_check
  from dual;
