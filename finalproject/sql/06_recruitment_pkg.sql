-- ==========================================
-- Project: RwandaHire
-- Author: Muyango Hirwa Herve
-- Student ID: 29276
-- Script: 06_recruitment_pkg.sql
-- Purpose: Business rules and automatic CV screening
-- ==========================================

set serveroutput on size unlimited
whenever sqlerror exit sql.sqlcode rollback

create or replace package screening_pkg as
function education_rank(p_education varchar2) return number;
function result_status(p_score number) return varchar2;
procedure evaluate(p_user_id varchar2,p_job_id varchar2,p_score out number,p_reason out varchar2);
procedure screen_existing;
end screening_pkg;
/
create or replace package body screening_pkg as
c_skill_weight constant number := 60;
c_education_weight constant number := 20;
c_experience_weight constant number := 20;
c_shortlist_score constant number := 70;
function education_rank(p_education varchar2) return number is
v_education varchar2(500);
begin
v_education := upper(trim(replace(p_education,chr(39),'')));
case
when v_education in ('SECONDARY','HIGH SCHOOL') then return 1;
when v_education in ('DIPLOMA','ADVANCED DIPLOMA') then return 2;
when v_education in ('BACHELOR','BACHELORS','BACHELOR DEGREE','BACHELORS DEGREE') then return 3;
when v_education in ('MASTER','MASTERS','MASTER DEGREE','MASTERS DEGREE') then return 4;
when v_education in ('PHD','DOCTORATE') then return 5;
else return 0;
end case;
end education_rank;
function result_status(p_score number) return varchar2 is
begin
if p_score>=c_shortlist_score then
return 'SHORTLISTED';
else
return 'PENDING';
end if;
end result_status;
procedure evaluate(p_user_id varchar2,p_job_id varchar2,p_score out number,p_reason out varchar2) is
v_required_skills number;
v_matched_skills number;
v_required_education varchar2(100);
v_candidate_education varchar2(100);
v_required_experience number;
v_candidate_experience number;
v_skill_score number := 0;
v_education_score number := 0;
v_experience_score number := 0;
begin
select required_education,required_experience into v_required_education,v_required_experience from jobs where job_id=p_job_id;
select education,years_experience into v_candidate_education,v_candidate_experience from candidate_profiles where user_id=p_user_id;
select count(*) into v_required_skills from job_skills where job_id=p_job_id;
select count(*) into v_matched_skills from job_skills j join candidate_skills c on c.skill_id=j.skill_id where j.job_id=p_job_id and c.user_id=p_user_id;
if v_required_skills=0 then
v_skill_score := c_skill_weight;
else
v_skill_score := (v_matched_skills/v_required_skills)*c_skill_weight;
end if;
if v_required_education is null then
v_education_score := c_education_weight;
elsif education_rank(v_required_education)>0 and education_rank(v_candidate_education)>=education_rank(v_required_education) then
v_education_score := c_education_weight;
elsif education_rank(v_required_education)=0 and upper(trim(v_candidate_education))=upper(trim(v_required_education)) then
v_education_score := c_education_weight;
end if;
if nvl(v_required_experience,0)=0 then
v_experience_score := c_experience_weight;
elsif v_candidate_experience>=v_required_experience then
v_experience_score := c_experience_weight;
end if;
p_score := round(v_skill_score+v_education_score+v_experience_score,2);
p_reason := 'Matched skills: '||v_matched_skills||'/'||v_required_skills||'; Skills score: '||round(v_skill_score,2)||'/60; Education score: '||v_education_score||'/20; Experience score: '||v_experience_score||'/20; Final score: '||p_score||'/100';
exception
when no_data_found then
raise_application_error(-20201,'Candidate profile or vacancy does not exist.');
end evaluate;
procedure screen_existing is
v_score number;
v_reason varchar2(2000);
v_status varchar2(20);
v_total number := 0;
v_shortlisted number := 0;
v_pending number := 0;
begin
if sys_context('USERENV','SESSION_USER')<>'RWANDAHIRE' then
raise_application_error(-20202,'Only the trusted database owner can run initial batch screening.');
end if;
for r in (select application_id,user_id,job_id from applications where status='PENDING' and screening_score is null for update) loop
evaluate(r.user_id,r.job_id,v_score,v_reason);
v_status := result_status(v_score);
update applications set screening_score=v_score,screening_reason=v_reason,screened_at=systimestamp,status=v_status where application_id=r.application_id;
v_total := v_total+1;
if v_status='SHORTLISTED' then
v_shortlisted := v_shortlisted+1;
else
v_pending := v_pending+1;
end if;
end loop;
dbms_output.put_line('APPLICATIONS SCREENED: '||v_total);
dbms_output.put_line('SHORTLISTED: '||v_shortlisted);
dbms_output.put_line('PENDING REVIEW: '||v_pending);
end screen_existing;
end screening_pkg;
/
show errors package screening_pkg
show errors package body screening_pkg

-- ==========================================
-- Recruitment operations and business rules
-- ==========================================

create or replace package recruitment_pkg authid definer as
procedure create_job(p_title varchar2,p_location varchar2,p_min_salary number,p_max_salary number,p_education varchar2,p_experience number,p_closing_date date,p_job_id out varchar2);
procedure add_job_skill(p_job_id varchar2,p_skill_name varchar2);
procedure publish_job(p_job_id varchar2);
procedure save_profile(p_education varchar2,p_experience number,p_cv_text clob);
procedure add_candidate_skill(p_skill_name varchar2);
procedure apply_job(p_job_id varchar2,p_application_id out varchar2);
procedure review_application(p_application_id varchar2,p_status varchar2);
procedure withdraw_application(p_application_id varchar2);
procedure set_account_status(p_user_id varchar2,p_status varchar2);
end recruitment_pkg;
/
create or replace package body recruitment_pkg as
-- Identify authenticated employer's company
function employer_company return varchar2 is
v_user_id varchar2(80);
v_company_id varchar2(80);
begin
security_pkg.require_role('EMPLOYER');
v_user_id := security_pkg.current_user_id;
select company_id into v_company_id from users where user_id=v_user_id;
if v_company_id is null then
raise_application_error(-20203,'Employer has no registered company.');
end if;
return v_company_id;
end employer_company;
-- Find or create a technical skill
function get_skill(p_name varchar2) return number is
v_name varchar2(32767);
v_skill_id number;
begin
v_name := lower(trim(p_name));
if v_name is null or lengthb(v_name)>250 then
raise_application_error(-20204,'Invalid skill name.');
end if;
begin
select skill_id into v_skill_id from skills where skill_name=v_name and skill_kind='TECHNICAL';
exception
when no_data_found then
begin
insert into skills(skill_name,skill_kind) values(v_name,'TECHNICAL') returning skill_id into v_skill_id;
exception
when dup_val_on_index then
select skill_id into v_skill_id from skills where skill_name=v_name and skill_kind='TECHNICAL';
end;
end;
return v_skill_id;
end get_skill;
-- Create a draft vacancy
procedure create_job(p_title varchar2,p_location varchar2,p_min_salary number,p_max_salary number,p_education varchar2,p_experience number,p_closing_date date,p_job_id out varchar2) is
v_company_id varchar2(80);
v_source_id varchar2(80);
begin
v_company_id := employer_company;
if trim(p_title) is null or lengthb(trim(p_title))>500 then
raise_application_error(-20205,'A valid vacancy title is required.');
end if;
if lengthb(trim(p_location))>500 then
raise_application_error(-20206,'Vacancy location is too long.');
end if;
if p_min_salary<0 or p_max_salary<0 or p_min_salary>p_max_salary or round(p_min_salary,2)>=10000000000000000 or round(p_max_salary,2)>=10000000000000000 then
raise_application_error(-20207,'Invalid salary range.');
end if;
if p_experience<0 or round(p_experience,2)>=1000 then
raise_application_error(-20208,'Invalid experience requirement.');
end if;
if trim(p_education) is not null and (screening_pkg.education_rank(p_education)=0 or lengthb(trim(p_education))>100) then
raise_application_error(-20209,'Invalid education requirement.');
end if;
if p_closing_date is null or trunc(p_closing_date)<trunc(sysdate) then
raise_application_error(-20210,'Closing date cannot be in the past.');
end if;
v_source_id := rawtohex(sys_guid());
p_job_id := 'SYS:'||v_source_id;
insert into jobs(job_id,source_job_id,company_id,title,location,country,min_salary,max_salary,currency,pay_period,required_education,required_experience,posted_date,closing_date,status,data_source) values(p_job_id,v_source_id,v_company_id,trim(p_title),trim(p_location),'Rwanda',p_min_salary,p_max_salary,'RWF','MONTHLY',upper(trim(p_education)),p_experience,trunc(sysdate),trunc(p_closing_date),'DRAFT','SYSTEM');
end create_job;
-- Add skills to a draft vacancy
procedure add_job_skill(p_job_id varchar2,p_skill_name varchar2) is
v_company_id varchar2(80);
v_owner varchar2(80);
v_status varchar2(15);
v_skill_id number;
begin
v_company_id := employer_company;
select company_id,status into v_owner,v_status from jobs where job_id=p_job_id for update;
if v_owner is null or v_owner<>v_company_id then
raise_application_error(-20211,'Access denied. Vacancy belongs to another company.');
end if;
if v_status<>'DRAFT' then
raise_application_error(-20212,'Requirements can only be modified on draft vacancies.');
end if;
v_skill_id := get_skill(p_skill_name);
insert into job_skills(job_id,skill_id) values(p_job_id,v_skill_id);
exception
when no_data_found then
raise_application_error(-20213,'Vacancy does not exist.');
when dup_val_on_index then
raise_application_error(-20214,'Skill already exists on this vacancy.');
end add_job_skill;
-- Publish a vacancy
procedure publish_job(p_job_id varchar2) is
v_company_id varchar2(80);
v_owner varchar2(80);
v_status varchar2(15);
v_closing_date date;
begin
v_company_id := employer_company;
select company_id,status,closing_date into v_owner,v_status,v_closing_date from jobs where job_id=p_job_id for update;
if v_owner is null or v_owner<>v_company_id then
raise_application_error(-20211,'Access denied. Vacancy belongs to another company.');
end if;
if v_status<>'DRAFT' then
raise_application_error(-20215,'Only draft vacancies can be published.');
end if;
if v_closing_date is null or trunc(v_closing_date)<trunc(sysdate) then
raise_application_error(-20210,'Invalid vacancy closing date.');
end if;
update jobs set status='OPEN' where job_id=p_job_id;
exception
when no_data_found then
raise_application_error(-20213,'Vacancy does not exist.');
end publish_job;
-- Create or update own candidate profile
procedure save_profile(p_education varchar2,p_experience number,p_cv_text clob) is
v_user_id varchar2(80);
begin
security_pkg.require_role('JOB_SEEKER');
v_user_id := security_pkg.current_user_id;
if trim(p_education) is not null and (screening_pkg.education_rank(p_education)=0 or lengthb(trim(p_education))>100) then
raise_application_error(-20209,'Invalid education level.');
end if;
if p_experience<0 or round(p_experience,2)>=1000 then
raise_application_error(-20208,'Invalid years of experience.');
end if;
update candidate_profiles set education=upper(trim(p_education)),years_experience=p_experience,cv_text=p_cv_text where user_id=v_user_id;
if sql%rowcount=0 then
insert into candidate_profiles(user_id,education,years_experience,cv_text,data_source) values(v_user_id,upper(trim(p_education)),p_experience,p_cv_text,'SYSTEM');
end if;
end save_profile;
-- Add a skill to own profile
procedure add_candidate_skill(p_skill_name varchar2) is
v_user_id varchar2(80);
v_skill_id number;
v_count number;
begin
security_pkg.require_role('JOB_SEEKER');
v_user_id := security_pkg.current_user_id;
select count(*) into v_count from candidate_profiles where user_id=v_user_id;
if v_count=0 then
raise_application_error(-20216,'Complete your candidate profile first.');
end if;
v_skill_id := get_skill(p_skill_name);
insert into candidate_skills(user_id,skill_id) values(v_user_id,v_skill_id);
exception
when dup_val_on_index then
raise_application_error(-20217,'Skill already exists in your profile.');
end add_candidate_skill;
-- Submit an application and calculate screening score
procedure apply_job(p_job_id varchar2,p_application_id out varchar2) is
v_user_id varchar2(80);
v_status varchar2(15);
v_posted_date date;
v_closing_date date;
v_count number;
v_score number;
v_reason varchar2(2000);
v_result varchar2(20);
begin
security_pkg.require_role('JOB_SEEKER');
v_user_id := security_pkg.current_user_id;
select count(*) into v_count from candidate_profiles where user_id=v_user_id;
if v_count=0 then
raise_application_error(-20216,'Complete your candidate profile first.');
end if;
select status,posted_date,closing_date into v_status,v_posted_date,v_closing_date from jobs where job_id=p_job_id for update;
if v_status<>'OPEN' then
raise_application_error(-20218,'Applications are allowed only for open vacancies.');
end if;
if trunc(sysdate)<trunc(v_posted_date) or (v_closing_date is not null and trunc(sysdate)>trunc(v_closing_date)) then
raise_application_error(-20219,'Application is outside the vacancy period.');
end if;
select count(*) into v_count from applications where user_id=v_user_id and job_id=p_job_id;
if v_count>0 then
raise_application_error(-20220,'You have already applied for this vacancy.');
end if;
screening_pkg.evaluate(v_user_id,p_job_id,v_score,v_reason);
v_result := screening_pkg.result_status(v_score);
p_application_id := 'SYS:'||rawtohex(sys_guid());
insert into applications(application_id,user_id,job_id,application_date,status,screening_score,screening_reason,screened_at,data_source) values(p_application_id,v_user_id,p_job_id,sysdate,v_result,v_score,v_reason,systimestamp,'SYSTEM');
end apply_job;
-- Employer reviews applications belonging to own company
procedure review_application(p_application_id varchar2,p_status varchar2) is
v_company_id varchar2(80);
v_owner varchar2(80);
v_old_status varchar2(20);
v_new_status varchar2(100);
begin
v_company_id := employer_company;
v_new_status := upper(trim(p_status));
select j.company_id,a.status into v_owner,v_old_status from applications a join jobs j on j.job_id=a.job_id where a.application_id=p_application_id for update of a.status;
if v_owner is null or v_owner<>v_company_id then
raise_application_error(-20221,'Access denied. Application belongs to another company.');
end if;
if v_new_status is null or not ((v_old_status='PENDING' and v_new_status in ('SHORTLISTED','REJECTED')) or (v_old_status='SHORTLISTED' and v_new_status in ('ACCEPTED','REJECTED'))) then
raise_application_error(-20222,'Invalid application status transition.');
end if;
update applications set status=v_new_status where application_id=p_application_id;
exception
when no_data_found then
raise_application_error(-20223,'Application does not exist.');
end review_application;
-- Candidate withdraws own application
procedure withdraw_application(p_application_id varchar2) is
v_user_id varchar2(80);
begin
security_pkg.require_role('JOB_SEEKER');
v_user_id := security_pkg.current_user_id;
update applications set status='WITHDRAWN' where application_id=p_application_id and user_id=v_user_id and status in ('PENDING','SHORTLISTED');
if sql%rowcount=0 then
raise_application_error(-20224,'Application cannot be withdrawn or access is denied.');
end if;
end withdraw_application;
-- Administrator activates or deactivates accounts
procedure set_account_status(p_user_id varchar2,p_status varchar2) is
v_admin_id varchar2(80);
v_status varchar2(100);
begin
security_pkg.require_role('ADMIN');
v_admin_id := security_pkg.current_user_id;
v_status := upper(trim(p_status));
if v_status is null or v_status not in ('ACTIVE','INACTIVE') then
raise_application_error(-20225,'Invalid account status.');
end if;
if p_user_id=v_admin_id and v_status='INACTIVE' then
raise_application_error(-20226,'Administrator cannot deactivate own account.');
end if;
update users set status=v_status where user_id=p_user_id;
if sql%rowcount=0 then
raise_application_error(-20227,'User account does not exist.');
end if;
end set_account_status;
end recruitment_pkg;
/
show errors package recruitment_pkg
show errors package body recruitment_pkg
select object_name,object_type,status from user_objects where object_name in ('SCREENING_PKG','RECRUITMENT_PKG') order by object_name,object_type;

-- ==========================================
-- Business rules and screening tests
-- ==========================================

declare
v_employer_id varchar2(80);
v_employer_email varchar2(254);
v_company_id varchar2(80);
v_candidate_id varchar2(80);
v_candidate_email varchar2(254);
v_password varchar2(100);
v_skill_name varchar2(250);
v_job_id varchar2(80);
v_low_job_id varchar2(80);
v_foreign_job_id varchar2(80);
v_application_id varchar2(80);
v_low_application_id varchar2(80);
v_temp_id varchar2(80);
v_score number;
v_status varchar2(20);
procedure assert_test(p_condition boolean,p_message varchar2) is
begin
if p_condition is null or not p_condition then
raise_application_error(-20299,p_message);
end if;
end;
begin
savepoint recruitment_test;
select min(user_id) into v_employer_id from users where role_code='EMPLOYER' and status='ACTIVE';
select email,company_id into v_employer_email,v_company_id from users where user_id=v_employer_id;
select min(c.user_id) into v_candidate_id from candidate_skills c join users u on u.user_id=c.user_id where u.role_code='JOB_SEEKER' and u.status='ACTIVE';
select email into v_candidate_email from users where user_id=v_candidate_id;
select min(s.skill_name) into v_skill_name from skills s join candidate_skills c on c.skill_id=s.skill_id where c.user_id=v_candidate_id;
select min(job_id) into v_foreign_job_id from jobs where data_source='SYNTHETIC' and company_id<>v_company_id;
v_password := rawtohex(dbms_crypto.randombytes(16));
security_pkg.set_password(v_employer_id,v_password);
security_pkg.set_password(v_candidate_id,v_password);
security_pkg.login(v_employer_email,v_password);
dbms_output.put_line('RWANDAHIRE BUSINESS RULE TEST REPORT');
dbms_output.put_line('----------------------------------------');
-- Test 1: Invalid salary
begin
recruitment_pkg.create_job('Invalid salary test','Kigali',900000,300000,null,0,sysdate+30,v_temp_id);
raise_application_error(-20299,'Invalid salary was accepted.');
exception
when others then
if sqlcode<>-20207 then raise; end if;
dbms_output.put_line('TEST 1: Invalid salary rejected - PASS');
end;
-- Test 2: Valid vacancy
recruitment_pkg.create_job('Screening test vacancy','Kigali',300000,900000,null,0,sysdate+30,v_job_id);
recruitment_pkg.add_job_skill(v_job_id,v_skill_name);
recruitment_pkg.publish_job(v_job_id);
select status into v_status from jobs where job_id=v_job_id;
assert_test(v_status='OPEN','Vacancy publishing failed.');
dbms_output.put_line('TEST 2: Vacancy creation and publishing - PASS');
-- Test 3: Employer ownership
assert_test(v_foreign_job_id is not null,'No foreign-company vacancy available for test.');
begin
recruitment_pkg.publish_job(v_foreign_job_id);
raise_application_error(-20299,'Foreign vacancy access was accepted.');
exception
when others then
if sqlcode<>-20211 then raise; end if;
dbms_output.put_line('TEST 3: Foreign company access blocked - PASS');
end;
-- Prepare a vacancy with an unmatched skill
recruitment_pkg.create_job('Low screening score test','Kigali',300000,900000,null,0,sysdate+30,v_low_job_id);
recruitment_pkg.add_job_skill(v_low_job_id,'test-skill-'||rawtohex(sys_guid()));
recruitment_pkg.publish_job(v_low_job_id);
-- Test 4: Employer cannot apply
begin
recruitment_pkg.apply_job(v_job_id,v_temp_id);
raise_application_error(-20299,'Employer application was accepted.');
exception
when others then
if sqlcode<>-20108 then raise; end if;
dbms_output.put_line('TEST 4: Employer cannot apply - PASS');
end;
security_pkg.logout;
security_pkg.login(v_candidate_email,v_password);
-- Test 5: Automatic shortlisting
recruitment_pkg.apply_job(v_job_id,v_application_id);
select screening_score,status into v_score,v_status from applications where application_id=v_application_id;
assert_test(v_score=100 and v_status='SHORTLISTED','High score screening failed.');
dbms_output.put_line('TEST 5: Automatic screening and shortlist - PASS ('||v_score||'/100)');
-- Test 6: Duplicate applications
begin
recruitment_pkg.apply_job(v_job_id,v_temp_id);
raise_application_error(-20299,'Duplicate application was accepted.');
exception
when others then
if sqlcode<>-20220 then raise; end if;
dbms_output.put_line('TEST 6: Duplicate application blocked - PASS');
end;
-- Test 7: Low score remains pending
recruitment_pkg.apply_job(v_low_job_id,v_low_application_id);
select screening_score,status into v_score,v_status from applications where application_id=v_low_application_id;
assert_test(v_score=40 and v_status='PENDING','Low score screening failed.');
dbms_output.put_line('TEST 7: Low score retained for review - PASS ('||v_score||'/100)');
-- Test 8: Candidate cannot publish
begin
recruitment_pkg.publish_job(v_job_id);
raise_application_error(-20299,'Candidate publishing was accepted.');
exception
when others then
if sqlcode<>-20108 then raise; end if;
dbms_output.put_line('TEST 8: Unauthorized publishing blocked - PASS');
end;
security_pkg.logout;
security_pkg.login(v_employer_email,v_password);
-- Test 9: Employer accepts shortlisted application
recruitment_pkg.review_application(v_application_id,'ACCEPTED');
select status into v_status from applications where application_id=v_application_id;
assert_test(v_status='ACCEPTED','Application acceptance failed.');
dbms_output.put_line('TEST 9: Employer application review - PASS');
-- Test 10: Invalid status transition
begin
recruitment_pkg.review_application(v_application_id,'PENDING');
raise_application_error(-20299,'Invalid transition was accepted.');
exception
when others then
if sqlcode<>-20222 then raise; end if;
dbms_output.put_line('TEST 10: Invalid status transition blocked - PASS');
end;
rollback to recruitment_test;
security_pkg.logout;
dbms_output.put_line('----------------------------------------');
dbms_output.put_line('ALL 10 RECRUITMENT TESTS PASSED');
dbms_output.put_line('Temporary test changes rolled back.');
exception
when others then
rollback to recruitment_test;
security_pkg.logout;
raise;
end;
/

-- ==========================================
-- Initial screening of existing applications
-- ==========================================
begin
screening_pkg.screen_existing;
end;
/
commit;
select status,count(*) as total,round(avg(screening_score),2) as average_score,min(screening_score) as minimum_score,max(screening_score) as maximum_score from applications group by status order by status;

grant execute on recruitment_pkg to rwandahire_app;