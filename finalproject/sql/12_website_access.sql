-- ==========================================
-- RwandaHire | Muyango Hirwa Herve | 29276
-- Run as RWANDAHIRE in XEPDB1 after phases 05-10.
-- ==========================================

set serveroutput on
whenever sqlerror exit sql.sqlcode rollback
create or replace package website_pkg authid definer as
procedure browse_jobs(p_rows out sys_refcursor);
procedure my_account(p_rows out sys_refcursor);
procedure my_profile(p_rows out sys_refcursor);
procedure my_skills(p_rows out sys_refcursor);
procedure skill_catalog(p_rows out sys_refcursor);
procedure my_jobs(p_rows out sys_refcursor);
procedure my_applications(p_rows out sys_refcursor);
procedure my_notifications(p_rows out sys_refcursor);
procedure list_accounts(p_rows out sys_refcursor);
procedure list_audit(p_rows out sys_refcursor);
procedure report_data(p_kind varchar2,p_rows out sys_refcursor);
end website_pkg;
/
create or replace package body website_pkg as
procedure browse_jobs(p_rows out sys_refcursor) is
begin
open p_rows for select j.job_id,j.title,c.company_name,j.location,j.min_salary,j.max_salary,j.currency,j.required_education,j.required_experience,to_char(j.posted_date,'YYYY-MM-DD') as posted_date,to_char(j.closing_date,'YYYY-MM-DD') as closing_date,j.data_source,j.status,(select listagg(s.skill_name,chr(10) on overflow truncate '...' without count) within group(order by s.skill_name) from job_skills js join skills s on s.skill_id=js.skill_id where js.job_id=j.job_id) as required_skills from jobs j join companies c on c.company_id=j.company_id where j.status='OPEN' and j.data_source in ('SYNTHETIC','SYSTEM') and j.posted_date<trunc(sysdate)+1 and (j.closing_date is null or j.closing_date>=trunc(sysdate)) order by j.posted_date desc,j.job_id fetch first 500 rows only;
end;
procedure my_account(p_rows out sys_refcursor) is
v_id varchar2(80);
begin
v_id := security_pkg.current_user_id;
open p_rows for select u.user_id,u.full_name,u.email,u.role_code,u.status,c.company_name from users u left join companies c on c.company_id=u.company_id where u.user_id=v_id;
end;
procedure my_profile(p_rows out sys_refcursor) is
v_id varchar2(80);
begin
security_pkg.require_role('JOB_SEEKER');
v_id := security_pkg.current_user_id;
open p_rows for select education,years_experience,cv_text,dbms_lob.getlength(cv_text) as cv_length from candidate_profiles where user_id=v_id;
end;
procedure my_skills(p_rows out sys_refcursor) is
v_id varchar2(80);
begin
security_pkg.require_role('JOB_SEEKER');
v_id := security_pkg.current_user_id;
open p_rows for select s.skill_name from candidate_skills c join skills s on s.skill_id=c.skill_id where c.user_id=v_id order by s.skill_name;
end;
procedure skill_catalog(p_rows out sys_refcursor) is
v_id varchar2(80);
begin
v_id := security_pkg.current_user_id;
open p_rows for select skill_name from (select min(skill_name) as skill_name from skills group by lower(skill_name)) order by lower(skill_name);
end;
procedure my_jobs(p_rows out sys_refcursor) is
v_id varchar2(80);
begin
security_pkg.require_role('EMPLOYER');
v_id := security_pkg.current_user_id;
open p_rows for select j.job_id,j.title,j.location,j.status,j.min_salary,j.max_salary,j.currency,to_char(j.closing_date,'YYYY-MM-DD') as closing_date,j.required_education,j.required_experience,(select listagg(s.skill_name,chr(10) on overflow truncate '...' without count) within group(order by s.skill_name) from job_skills js join skills s on s.skill_id=js.skill_id where js.job_id=j.job_id) as required_skills from jobs j join users u on u.company_id=j.company_id where u.user_id=v_id and j.data_source in ('SYNTHETIC','SYSTEM') order by j.posted_date desc,j.job_id fetch first 500 rows only;
end;
procedure my_applications(p_rows out sys_refcursor) is
v_id varchar2(80);
v_role varchar2(20);
begin
v_id := security_pkg.current_user_id;
v_role := security_pkg.current_role;
if v_role not in ('EMPLOYER','JOB_SEEKER') then raise_application_error(-20501,'Access denied.'); end if;
open p_rows for select a.application_id,j.title,u.full_name,a.status,a.screening_score,a.screening_reason,to_char(a.application_date,'YYYY-MM-DD') as application_date from applications a join jobs j on j.job_id=a.job_id join users u on u.user_id=a.user_id where (v_role='JOB_SEEKER' and a.user_id=v_id) or (v_role='EMPLOYER' and j.company_id=(select company_id from users where user_id=v_id)) order by a.application_date desc,a.application_id fetch first 500 rows only;
end;
procedure my_notifications(p_rows out sys_refcursor) is
v_id varchar2(80);
begin
v_id := security_pkg.current_user_id;
open p_rows for select notification_id,message,notification_type,read_flag,to_char(created_at,'YYYY-MM-DD HH24:MI:SS') as created_at from notifications where user_id=v_id order by notification_id desc fetch first 100 rows only;
end;
procedure list_accounts(p_rows out sys_refcursor) is
begin
security_pkg.require_role('ADMIN');
open p_rows for select user_id,full_name,email,role_code,status from users order by role_code,user_id fetch first 500 rows only;
end;
procedure list_audit(p_rows out sys_refcursor) is
begin
security_pkg.require_role('ADMIN');
open p_rows for select audit_id,actor_user_id,database_user,table_name,record_key,action_type,dbms_lob.substr(old_values,500,1) as old_values,dbms_lob.substr(new_values,500,1) as new_values,to_char(action_time,'YYYY-MM-DD HH24:MI:SS') as action_time from audit_logs order by audit_id desc fetch first 100 rows only;
end;
procedure report_data(p_kind varchar2,p_rows out sys_refcursor) is
v_id varchar2(80);
begin
v_id := security_pkg.current_user_id;
case p_kind
when 'skills' then open p_rows for select skill_name,total_postings,demand_percentage from v_historical_skill_demand order by total_postings desc,skill_name fetch first 10 rows only;
when 'labour' then open p_rows for select survey_year,unemployment_rate,participation_rate,employment_rate from v_rwanda_labour_summary order by survey_year;
when 'predictions' then open p_rows for select skill_name,to_char(forecast_period,'YYYY-MM') as forecast_period,method,predicted_percentage,round(test_mae*100,4) as mae_pp from v_selected_predictions order by predicted_percentage desc;
when 'screening' then open p_rows for select status,total_applications,average_score from v_recruitment_summary where data_source='SYNTHETIC' order by status;
else raise_application_error(-20502,'Unknown report.');
end case;
end;
end website_pkg;
/
show errors package website_pkg
show errors package body website_pkg
grant execute on website_pkg to rwandahire_app;
grant execute on recruitment_pkg to rwandahire_app;
grant execute on security_pkg to rwandahire_app;
select object_name,object_type,status from user_objects where object_name='WEBSITE_PKG';
-- Existing login accounts and passwords are unchanged.
select user_id,email,role_code from users where user_id in (select min(user_id) from users where status='ACTIVE' group by role_code) order by role_code;
