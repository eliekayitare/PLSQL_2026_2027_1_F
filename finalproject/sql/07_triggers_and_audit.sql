-- ==========================================
-- Project: RwandaHire
-- Author: Muyango Hirwa Herve
-- Student ID: 29276
-- Script: 07_triggers_and_audit.sql
-- Purpose: Automatic triggers, notifications and audit history
-- ==========================================

set serveroutput on size unlimited
whenever sqlerror exit sql.sqlcode rollback

-- ==========================================
-- TRIGGER 1: Automatic CV screening
-- Table: APPLICATIONS
-- Timing: BEFORE INSERT
-- Level: ROW
-- ==========================================
create or replace trigger trg_auto_screening
before insert on applications
for each row
declare
v_score number;
v_reason varchar2(2000);
v_account_status varchar2(10);
v_role varchar2(20);
v_job_status varchar2(15);
v_posted_date date;
v_closing_date date;
begin
select status,role_code into v_account_status,v_role from users where user_id=:new.user_id;
if v_account_status<>'ACTIVE' or v_role<>'JOB_SEEKER' then
raise_application_error(-20301,'Only active job seekers can submit applications.');
end if;
select status,posted_date,closing_date into v_job_status,v_posted_date,v_closing_date from jobs where job_id=:new.job_id;
if v_job_status<>'OPEN' then
raise_application_error(-20302,'Vacancy is not open for applications.');
end if;
if :new.application_date is null then
:new.application_date := sysdate;
end if;
if trunc(:new.application_date)<trunc(v_posted_date) or (v_closing_date is not null and trunc(:new.application_date)>trunc(v_closing_date)) then
raise_application_error(-20303,'Application is outside the vacancy period.');
end if;
screening_pkg.evaluate(:new.user_id,:new.job_id,v_score,v_reason);
:new.screening_score := v_score;
:new.screening_reason := v_reason;
:new.screened_at := systimestamp;
:new.status := screening_pkg.result_status(v_score);
exception
when no_data_found then
raise_application_error(-20304,'Invalid candidate or vacancy reference.');
end;
/
show errors trigger trg_auto_screening

-- ==========================================
-- TRIGGER 2: Application status notification
-- Table: APPLICATIONS
-- Timing: AFTER INSERT OR UPDATE
-- Level: ROW
-- ==========================================
create or replace trigger trg_application_notify
after insert or update of status on applications
for each row
begin
if inserting then
insert into notifications(user_id,message,notification_type) values(:new.user_id,'Application '||:new.application_id||' submitted successfully. Screening score: '||:new.screening_score||'/100. Status: '||:new.status,'APPLICATION');
elsif :old.status<>:new.status then
insert into notifications(user_id,message,notification_type) values(:new.user_id,'Application '||:new.application_id||' changed from '||:old.status||' to '||:new.status,'APPLICATION_STATUS');
end if;
end;
/
show errors trigger trg_application_notify

-- ==========================================
-- TRIGGER 3: New vacancy notification
-- Table: JOBS
-- Timing: AFTER INSERT OR UPDATE
-- Level: ROW
-- ==========================================
create or replace trigger trg_job_publish_notify
after insert or update of status on jobs
for each row
begin
if :new.status='OPEN' and (inserting or nvl(:old.status,'NONE')<>'OPEN') then
insert into notifications(user_id,message,notification_type)
select u.user_id,'New matching vacancy: '||substr(:new.title,1,150)||' ['||:new.job_id||']','NEW_JOB' from users u where u.role_code='JOB_SEEKER' and u.status='ACTIVE' and exists (select 1 from candidate_skills c join job_skills j on j.skill_id=c.skill_id where c.user_id=u.user_id and j.job_id=:new.job_id);
end if;
end;
/
show errors trigger trg_job_publish_notify

-- ==========================================
-- TRIGGER 4: Predicted skill demand notification
-- Table: SKILL_PREDICTIONS
-- Timing: AFTER INSERT OR UPDATE
-- Level: ROW
-- ==========================================
create or replace trigger trg_prediction_alert
after insert or update of selected_method,predicted_share on skill_predictions
for each row
declare
v_skill_name varchar2(250);
begin
if :new.selected_method='Y' and :new.predicted_share>=0.20 then
if inserting or nvl(:old.selected_method,'N')<>'Y' or nvl(:old.predicted_share,0)<0.20 then
select skill_name into v_skill_name from skills where skill_id=:new.skill_id;
insert into notifications(user_id,message,notification_type)
select u.user_id,'Skill forecast: '||substr(v_skill_name,1,150)||' has a predicted demand share of '||round(:new.predicted_share*100,2)||'% for '||to_char(:new.forecast_period,'YYYY-MM')||'. Prediction ID: '||:new.prediction_id,'SKILL_DEMAND' from users u where u.role_code='JOB_SEEKER' and u.status='ACTIVE' and exists (select 1 from candidate_skills c where c.user_id=u.user_id and c.skill_id=:new.skill_id);
end if;
end if;
end;
/
show errors trigger trg_prediction_alert

-- ==========================================
-- Audit support package
-- ==========================================

create or replace package audit_pkg authid definer as
function current_actor return varchar2;
procedure log_event(p_actor varchar2,p_table varchar2,p_key varchar2,p_action varchar2,p_old clob,p_new clob);
end audit_pkg;
/
create or replace package body audit_pkg as
function current_actor return varchar2 is
begin
return security_pkg.current_user_id;
exception
when others then
if sqlcode in (-20105,-20106,-20107) then
return null;
else
raise;
end if;
end current_actor;
procedure log_event(p_actor varchar2,p_table varchar2,p_key varchar2,p_action varchar2,p_old clob,p_new clob) is
begin
insert into audit_logs(actor_user_id,database_user,table_name,record_key,action_type,old_values,new_values,action_time) values(p_actor,sys_context('USERENV','SESSION_USER'),p_table,p_key,p_action,p_old,p_new,systimestamp);
end log_event;
end audit_pkg;
/
show errors package audit_pkg
show errors package body audit_pkg

-- ==========================================
-- AUDIT TRIGGER 1: Job vacancy history
-- ==========================================

create or replace trigger trg_jobs_audit
after insert or update or delete on jobs
for each row
declare
v_actor varchar2(80);
v_old varchar2(4000);
v_new varchar2(4000);
begin
v_actor := audit_pkg.current_actor;
if inserting or updating then
v_new := 'Title='||:new.title||'; Status='||:new.status||'; Company='||:new.company_id||'; Min salary='||:new.min_salary||'; Max salary='||:new.max_salary||'; Education='||:new.required_education||'; Experience='||:new.required_experience;
end if;
if updating or deleting then
v_old := 'Title='||:old.title||'; Status='||:old.status||'; Company='||:old.company_id||'; Min salary='||:old.min_salary||'; Max salary='||:old.max_salary||'; Education='||:old.required_education||'; Experience='||:old.required_experience;
end if;
if inserting then
audit_pkg.log_event(v_actor,'JOBS',:new.job_id,'INSERT',null,v_new);
elsif updating then
audit_pkg.log_event(v_actor,'JOBS',:new.job_id,'UPDATE',v_old,v_new);
else
audit_pkg.log_event(v_actor,'JOBS',:old.job_id,'DELETE',v_old,null);
end if;
end;
/
show errors trigger trg_jobs_audit
-- AUDIT TRIGGER 2: Application history
create or replace trigger trg_applications_audit
after insert or update or delete on applications
for each row
declare
v_actor varchar2(80);
v_old varchar2(4000);
v_new varchar2(4000);
begin
v_actor := audit_pkg.current_actor;
if inserting or updating then
v_new := 'Candidate='||:new.user_id||'; Job='||:new.job_id||'; Status='||:new.status||'; Score='||:new.screening_score;
end if;
if updating or deleting then
v_old := 'Candidate='||:old.user_id||'; Job='||:old.job_id||'; Status='||:old.status||'; Score='||:old.screening_score;
end if;
if inserting then
audit_pkg.log_event(v_actor,'APPLICATIONS',:new.application_id,'INSERT',null,v_new);
elsif updating then
audit_pkg.log_event(v_actor,'APPLICATIONS',:new.application_id,'UPDATE',v_old,v_new);
else
audit_pkg.log_event(v_actor,'APPLICATIONS',:old.application_id,'DELETE',v_old,null);
end if;
end;
/
show errors trigger trg_applications_audit
-- AUDIT TRIGGER 3: User account status history
create or replace trigger trg_users_status_audit
for update of status on users
compound trigger
v_actor varchar2(80);
before statement is
begin
v_actor := audit_pkg.current_actor;
end before statement;
after each row is
begin
if :old.status<>:new.status then
audit_pkg.log_event(v_actor,'USERS',:new.user_id,'UPDATE','Status='||:old.status,'Status='||:new.status);
end if;
end after each row;
end trg_users_status_audit;
/
show errors trigger trg_users_status_audit
-- AUDIT TRIGGER 4: Candidate profile history
create or replace trigger trg_profiles_audit
after insert or update or delete on candidate_profiles
for each row
declare
v_actor varchar2(80);
v_old varchar2(4000);
v_new varchar2(4000);
begin
v_actor := audit_pkg.current_actor;
if inserting or updating then
v_new := 'Education='||:new.education||'; Experience='||:new.years_experience||'; CV length='||dbms_lob.getlength(:new.cv_text);
end if;
if updating or deleting then
v_old := 'Education='||:old.education||'; Experience='||:old.years_experience||'; CV length='||dbms_lob.getlength(:old.cv_text);
end if;
if inserting then
audit_pkg.log_event(v_actor,'CANDIDATE_PROFILES',:new.user_id,'INSERT',null,v_new);
elsif updating then
audit_pkg.log_event(v_actor,'CANDIDATE_PROFILES',:new.user_id,'UPDATE',v_old,v_new);
else
audit_pkg.log_event(v_actor,'CANDIDATE_PROFILES',:old.user_id,'DELETE',v_old,null);
end if;
end;
/
show errors trigger trg_profiles_audit
-- AUDIT TRIGGER 5: Vacancy skill requirements
create or replace trigger trg_job_skills_audit
after insert or delete on job_skills
for each row
declare
v_actor varchar2(80);
begin
v_actor := audit_pkg.current_actor;
if inserting then
audit_pkg.log_event(v_actor,'JOB_SKILLS',:new.job_id,'INSERT',null,'Skill ID='||:new.skill_id);
else
audit_pkg.log_event(v_actor,'JOB_SKILLS',:old.job_id,'DELETE','Skill ID='||:old.skill_id,null);
end if;
end;
/
show errors trigger trg_job_skills_audit
-- AUDIT TRIGGER 6: Candidate skill history
create or replace trigger trg_candidate_skills_audit
after insert or delete on candidate_skills
for each row
declare
v_actor varchar2(80);
begin
v_actor := audit_pkg.current_actor;
if inserting then
audit_pkg.log_event(v_actor,'CANDIDATE_SKILLS',:new.user_id,'INSERT',null,'Skill ID='||:new.skill_id);
else
audit_pkg.log_event(v_actor,'CANDIDATE_SKILLS',:old.user_id,'DELETE','Skill ID='||:old.skill_id,null);
end if;
end;
/
show errors trigger trg_candidate_skills_audit
-- Verify all triggers
select trigger_name,table_name,triggering_event,status from user_triggers order by trigger_name;
select object_name,object_type,status from user_objects where object_type='TRIGGER' or object_name='AUDIT_PKG' order by object_type,object_name;

-- ==========================================
-- Trigger and audit validation tests
-- ==========================================

declare
v_employer_id varchar2(80);
v_employer_email varchar2(254);
v_candidate_id varchar2(80);
v_candidate_email varchar2(254);
v_password varchar2(100);
v_skill_id number;
v_skill_name varchar2(250);
v_job_id varchar2(80);
v_application_id varchar2(80);
v_prediction_id number;
v_score number;
v_status varchar2(20);
v_count number;
procedure assert_test(p_condition boolean,p_message varchar2) is
begin
if p_condition is null or not p_condition then
raise_application_error(-20399,p_message);
end if;
end;
begin
savepoint trigger_test;
security_pkg.logout;
select min(user_id) into v_employer_id from users where role_code='EMPLOYER' and status='ACTIVE';
select email into v_employer_email from users where user_id=v_employer_id;
select min(c.user_id) into v_candidate_id from candidate_skills c join users u on u.user_id=c.user_id where u.role_code='JOB_SEEKER' and u.status='ACTIVE';
select email into v_candidate_email from users where user_id=v_candidate_id;
select min(skill_id) into v_skill_id from candidate_skills where user_id=v_candidate_id;
select skill_name into v_skill_name from skills where skill_id=v_skill_id;
v_password := rawtohex(dbms_crypto.randombytes(16));
security_pkg.set_password(v_employer_id,v_password);
security_pkg.set_password(v_candidate_id,v_password);
security_pkg.login(v_employer_email,v_password);
dbms_output.put_line('========================================');
dbms_output.put_line('RWANDAHIRE TRIGGER VALIDATION REPORT');
dbms_output.put_line('========================================');
-- Test 1: Vacancy publishing notification
recruitment_pkg.create_job('Trigger demonstration vacancy','Kigali',400000,800000,null,0,sysdate+30,v_job_id);
recruitment_pkg.add_job_skill(v_job_id,v_skill_name);
recruitment_pkg.publish_job(v_job_id);
select count(*) into v_count from notifications where user_id=v_candidate_id and notification_type='NEW_JOB' and instr(message,v_job_id)>0;
assert_test(v_count=1,'Vacancy notification failed.');
dbms_output.put_line('TEST 1: Matching vacancy notification - PASS');
-- Test 2: Automatic screening directly on insertion
security_pkg.logout;
security_pkg.login(v_candidate_email,v_password);
v_application_id := 'SYS:'||rawtohex(sys_guid());
insert into applications(application_id,user_id,job_id,application_date,status,data_source) values(v_application_id,v_candidate_id,v_job_id,sysdate,'PENDING','SYSTEM');
select screening_score,status into v_score,v_status from applications where application_id=v_application_id;
assert_test(v_score=100 and v_status='SHORTLISTED','Automatic screening trigger failed.');
dbms_output.put_line('TEST 2: Automatic CV screening - PASS');
dbms_output.put_line('Screening score: '||v_score||'/100');
dbms_output.put_line('Automatic status: '||v_status);
-- Test 3: Application submission notification
select count(*) into v_count from notifications where user_id=v_candidate_id and notification_type='APPLICATION' and instr(message,v_application_id)>0;
assert_test(v_count=1,'Application submission notification failed.');
dbms_output.put_line('TEST 3: Application notification - PASS');
-- Test 4: Application status notification
security_pkg.logout;
security_pkg.login(v_employer_email,v_password);
recruitment_pkg.review_application(v_application_id,'ACCEPTED');
select count(*) into v_count from notifications where user_id=v_candidate_id and notification_type='APPLICATION_STATUS' and instr(message,v_application_id)>0 and instr(message,'ACCEPTED')>0;
assert_test(v_count=1,'Status notification failed.');
dbms_output.put_line('TEST 4: Application status notification - PASS');
-- Test 5: Prediction notification
security_pkg.logout;
insert into skill_predictions(skill_id,forecast_period,method,predicted_share,test_mae,selected_method) values(v_skill_id,date '2099-01-01','MOVING_AVERAGE',0.35,0.05,'Y') returning prediction_id into v_prediction_id;
select count(*) into v_count from notifications where user_id=v_candidate_id and notification_type='SKILL_DEMAND' and instr(message,'Prediction ID: '||v_prediction_id)>0;
assert_test(v_count=1,'Prediction notification failed.');
dbms_output.put_line('TEST 5: Predicted skill demand notification - PASS');
-- Test 6: Account status auditing
update users set status='INACTIVE' where user_id=v_candidate_id;
select count(*) into v_count from audit_logs where table_name='USERS' and record_key=v_candidate_id and dbms_lob.substr(new_values,100,1)='Status=INACTIVE';
assert_test(v_count>=1,'User status audit failed.');
dbms_output.put_line('TEST 6: Account status auditing - PASS');
-- Test 7: Authenticated application audit
select count(*) into v_count from audit_logs where table_name='APPLICATIONS' and record_key=v_application_id and actor_user_id=v_candidate_id and action_type='INSERT';
assert_test(v_count=1,'Candidate actor audit failed.');
select count(*) into v_count from audit_logs where table_name='APPLICATIONS' and record_key=v_application_id and actor_user_id=v_employer_id and action_type='UPDATE';
assert_test(v_count=1,'Employer actor audit failed.');
dbms_output.put_line('TEST 7: Authenticated audit history - PASS');
dbms_output.put_line('----------------------------------------');
dbms_output.put_line('AUDIT HISTORY SAMPLE');
for r in (select actor_user_id,database_user,action_type,old_values,new_values,action_time from audit_logs where table_name='APPLICATIONS' and record_key=v_application_id order by audit_id) loop
dbms_output.put_line('Actor: '||r.actor_user_id);
dbms_output.put_line('Database user: '||r.database_user);
dbms_output.put_line('Action: '||r.action_type);
dbms_output.put_line('Before: '||dbms_lob.substr(r.old_values,500,1));
dbms_output.put_line('After: '||dbms_lob.substr(r.new_values,500,1));
dbms_output.put_line('Time: '||to_char(r.action_time,'YYYY-MM-DD HH24:MI:SS'));
end loop;
rollback to trigger_test;
security_pkg.logout;
dbms_output.put_line('========================================');
dbms_output.put_line('ALL 7 TRIGGER AND AUDIT TESTS PASSED');
dbms_output.put_line('Temporary test changes rolled back.');
dbms_output.put_line('========================================');
exception
when others then
rollback to trigger_test;
security_pkg.logout;
raise;
end;
/