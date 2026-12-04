-- ==========================================
-- Project: RwandaHire
-- Author: Muyango Hirwa Herve
-- Student ID: 29276
-- Script: 04d_clean_recruitment_data.sql
-- Section 1: Final NISR corrections
-- ==========================================

set serveroutput on size unlimited
whenever sqlerror exit sql.sqlcode rollback
alter session set nls_numeric_characters = '.,';
alter table labour_force modify (province varchar2(500),district varchar2(500),area_type varchar2(500),education_level varchar2(1000),occupation_code varchar2(1000),industry_code varchar2(1000));
declare
v_recovered number;
v_excluded number;
v_removed number;
begin
for r in (select import_id,source_name,to_number(substr(source_name,6)) as survey_year from import_logs where source_name in ('NISR_2023','NISR_2025') and status='COMPLETED') loop
insert into labour_force(survey_year,source_row_no,province,district,area_type,age,survey_weight,labour_status,education_level,occupation_code,industry_code)
select r.survey_year,s.source_row_no,trim(s.province),trim(s.code_dis),trim(s.code_ur),to_number(trim(s.a04)),to_number(trim(s.weight2)),upper(trim(s.status1)),trim(s.attained),trim(s.isco2digit),trim(s.isic2digitdigit) from stg_labour_force s join rejected_records x on x.source_row_no=s.source_row_no where x.import_id=r.import_id and x.reason='Employment field exceeds allowed length' and trim(s.lfs_year)=to_char(r.survey_year);
v_recovered := sql%rowcount;
delete from rejected_records where import_id=r.import_id and reason='Employment field exceeds allowed length';
v_removed := sql%rowcount;
if v_removed<>v_recovered then
raise_application_error(-20097,'Recovered records do not reconcile.');
end if;
delete from rejected_records where import_id=r.import_id and reason='Employment status supplied below working age';
v_excluded := sql%rowcount;
update import_logs set rows_loaded=rows_loaded+v_recovered,rows_corrected=rows_corrected+v_recovered,rows_rejected=rows_rejected-v_recovered-v_excluded,rows_excluded=rows_excluded+v_excluded,finished_at=systimestamp where import_id=r.import_id;
dbms_output.put_line('SOURCE: '||r.source_name);
dbms_output.put_line('RECOVERED RECORDS: '||v_recovered);
dbms_output.put_line('RECLASSIFIED AS EXCLUDED: '||v_excluded);
end loop;
commit;
exception
when others then
rollback;
raise;
end;
/
select source_name,rows_read,rows_loaded,rows_corrected,rows_rejected,rows_excluded,case when rows_read=rows_loaded+rows_rejected+rows_excluded then 'PASS' else 'FAIL' end as verification from import_logs where source_name in ('NISR_2023','NISR_2025') order by source_name;
select count(*) as total_labour_force from labour_force;

-- Section 2: Recruitment data cleaning
set serveroutput on size unlimited
whenever sqlerror exit sql.sqlcode rollback
alter session set nls_numeric_characters = '.,';
create or replace package recruitment_cleaning_pkg as
procedure clean_data(p_source varchar2);
end recruitment_cleaning_pkg;
/
create or replace package body recruitment_cleaning_pkg as
procedure clean_data(p_source varchar2) is
v_import_id number;
v_read number := 0;
v_loaded number := 0;
v_corrected number := 0;
v_rejected number := 0;
v_existing number;
v_skill_id number;
v_id varchar2(200);
v_name varchar2(4000);
v_email varchar2(4000);
v_role varchar2(100);
v_status varchar2(100);
v_education varchar2(1000);
v_experience number;
v_date date;
v_reason varchar2(2000);
procedure reject_row(p_row number,p_key varchar2,p_reason varchar2) is
begin
insert into rejected_records(import_id,source_row_no,raw_key,reason) values(v_import_id,p_row,p_key,p_reason);
v_rejected := v_rejected+1;
end;
procedure loaded_row(p_fixed boolean default false) is
begin
v_loaded := v_loaded+1;
if p_fixed then
v_corrected := v_corrected+1;
end if;
end;
function get_skill(p_name varchar2) return number is
l_id number;
begin
select skill_id into l_id from skills where skill_name=p_name and skill_kind='TECHNICAL';
return l_id;
exception
when no_data_found then
insert into skills(skill_name,skill_kind) values(p_name,'TECHNICAL') returning skill_id into l_id;
return l_id;
end;
begin
if p_source is null or p_source not in ('SYNTHETIC_USERS','SYNTHETIC_PROFILES','SYNTHETIC_CANDIDATE_SKILLS','SYNTHETIC_APPLICATIONS') then
raise_application_error(-20098,'Invalid recruitment data source.');
end if;
select count(*) into v_existing from import_logs where source_name=p_source and status='COMPLETED';
if v_existing>0 then
dbms_output.put_line(p_source||': Already completed. Skipping.');
return;
end if;
insert into import_logs(source_name) values(p_source) returning import_id into v_import_id;
-- 1. Clean user accounts
if p_source='SYNTHETIC_USERS' then
for r in (select s.*,c.company_id as valid_company from stg_syn_users s left join companies c on c.company_id='SYN:'||upper(trim(s.company_id)) order by s.source_row_no) loop
v_read := v_read+1;
v_id := upper(trim(r.user_id));
v_name := trim(r.full_name);
v_email := lower(trim(r.email));
v_role := upper(trim(r.role));
v_status := upper(trim(r.status));
v_reason := null;
if nvl(upper(trim(r.data_source)),'?')<>'SYNTHETIC' then
v_reason := 'Invalid synthetic source label';
elsif v_id is null or lengthb('SYN:'||v_id)>80 then
v_reason := 'Missing or invalid user ID';
elsif v_name is null or lengthb(v_name)>200 then
v_reason := 'Missing or oversized user name';
elsif v_email is null or lengthb(v_email)>254 or not regexp_like(v_email,'^[[:alnum:]._%+-]+@[[:alnum:].-]+\.[[:alpha:]]{2,}$') then
v_reason := 'Missing or invalid email address';
elsif nvl(v_role,'?') not in ('ADMIN','EMPLOYER','JOB_SEEKER') then
v_reason := 'Invalid user role';
elsif nvl(v_status,'?') not in ('ACTIVE','INACTIVE') then
v_reason := 'Invalid account status';
elsif v_role='EMPLOYER' and r.valid_company is null then
v_reason := 'Employer has invalid company reference';
elsif v_role<>'EMPLOYER' and trim(r.company_id) is not null then
v_reason := 'Non-employer cannot have company reference';
end if;
if v_reason is not null then
reject_row(r.source_row_no,r.user_id,v_reason);
else
begin
insert into users(user_id,full_name,email,role_code,status,company_id,data_source) values('SYN:'||v_id,v_name,v_email,v_role,v_status,r.valid_company,'SYNTHETIC');
loaded_row(v_id<>r.user_id or v_name<>r.full_name or v_email<>r.email or v_role<>r.role or v_status<>r.status);
exception
when dup_val_on_index then
reject_row(r.source_row_no,r.user_id,'Duplicate user ID or email address');
end;
end if;
end loop;
-- 2. Clean candidate profiles
elsif p_source='SYNTHETIC_PROFILES' then
for r in (select s.*,u.user_id as valid_user,u.role_code from stg_syn_profiles s left join users u on u.user_id='SYN:'||upper(trim(s.user_id)) order by s.source_row_no) loop
v_read := v_read+1;
v_education := upper(trim(r.education));
v_experience := to_number(trim(r.years_experience) default null on conversion error);
v_reason := null;
if nvl(upper(trim(r.data_source)),'?')<>'SYNTHETIC' then
v_reason := 'Invalid synthetic source label';
elsif r.valid_user is null then
v_reason := 'Missing or invalid candidate reference';
elsif r.role_code<>'JOB_SEEKER' then
v_reason := 'Only job seekers can have candidate profiles';
elsif v_education is not null and v_education not in ('SECONDARY','DIPLOMA','BACHELOR','MASTER','PHD') then
v_reason := 'Invalid education level';
elsif trim(r.years_experience) is not null and (v_experience is null or v_experience<0 or round(v_experience,2)>=1000) then
v_reason := 'Invalid years of experience';
end if;
if v_reason is not null then
reject_row(r.source_row_no,r.user_id,v_reason);
else
begin
insert into candidate_profiles(user_id,education,years_experience,cv_text,data_source) values(r.valid_user,v_education,v_experience,r.cv_text,'SYNTHETIC');
loaded_row(v_education<>r.education or upper(trim(r.user_id))<>r.user_id);
exception
when dup_val_on_index then
reject_row(r.source_row_no,r.user_id,'Duplicate candidate profile');
end;
end if;
end loop;
-- 3. Clean candidate skills
elsif p_source='SYNTHETIC_CANDIDATE_SKILLS' then
for r in (select s.*,p.user_id as valid_candidate from stg_syn_candidate_skills s left join candidate_profiles p on p.user_id='SYN:'||upper(trim(s.user_id)) order by s.source_row_no) loop
v_read := v_read+1;
v_name := lower(trim(r.skill_name));
v_reason := null;
if nvl(upper(trim(r.data_source)),'?')<>'SYNTHETIC' then
v_reason := 'Invalid synthetic source label';
elsif r.valid_candidate is null then
v_reason := 'Missing or invalid candidate profile';
elsif v_name is null or lengthb(v_name)>250 then
v_reason := 'Missing or oversized candidate skill';
end if;
if v_reason is not null then
reject_row(r.source_row_no,r.user_id,v_reason);
else
v_skill_id := get_skill(v_name);
begin
insert into candidate_skills(user_id,skill_id) values(r.valid_candidate,v_skill_id);
loaded_row(v_name<>r.skill_name or upper(trim(r.user_id))<>r.user_id);
exception
when dup_val_on_index then
reject_row(r.source_row_no,r.user_id,'Duplicate candidate-skill relationship');
end;
end if;
end loop;
-- 4. Clean job applications
elsif p_source='SYNTHETIC_APPLICATIONS' then
for r in (select s.*,p.user_id as valid_candidate,u.status as account_status,j.job_id as valid_job,j.status as job_status,j.posted_date,j.closing_date from stg_syn_applications s left join candidate_profiles p on p.user_id='SYN:'||upper(trim(s.user_id)) left join users u on u.user_id=p.user_id left join jobs j on j.job_id='SYN:'||upper(trim(s.job_id)) order by s.source_row_no) loop
v_read := v_read+1;
v_id := upper(trim(r.application_id));
v_status := upper(trim(r.status));
v_date := to_date(trim(r.application_date) default null on conversion error,'FXYYYY-MM-DD');
v_reason := null;
if nvl(upper(trim(r.data_source)),'?')<>'SYNTHETIC' then
v_reason := 'Invalid synthetic source label';
elsif v_id is null or lengthb('SYN:'||v_id)>80 then
v_reason := 'Missing or invalid application ID';
elsif r.valid_candidate is null then
v_reason := 'Missing or invalid candidate profile';
elsif r.account_status<>'ACTIVE' then
v_reason := 'Candidate account is inactive';
elsif r.valid_job is null then
v_reason := 'Missing or invalid job reference';
elsif r.job_status<>'OPEN' then
v_reason := 'Job vacancy is not open';
elsif v_date is null then
v_reason := 'Missing or invalid application date';
elsif v_date<r.posted_date or (r.closing_date is not null and v_date>r.closing_date) then
v_reason := 'Application date outside vacancy period';
elsif nvl(v_status,'?') not in ('PENDING','SHORTLISTED','ACCEPTED','REJECTED','WITHDRAWN') then
v_reason := 'Invalid application status';
end if;
if v_reason is not null then
reject_row(r.source_row_no,r.application_id,v_reason);
else
begin
insert into applications(application_id,user_id,job_id,application_date,status,data_source) values('SYN:'||v_id,r.valid_candidate,r.valid_job,v_date,v_status,'SYNTHETIC');
loaded_row(v_id<>r.application_id or v_status<>r.status or upper(trim(r.user_id))<>r.user_id or upper(trim(r.job_id))<>r.job_id);
exception
when dup_val_on_index then
reject_row(r.source_row_no,r.application_id,'Duplicate application ID or repeated job application');
end;
end if;
end loop;
end if;
-- Reconciliation and batch report
if v_read<>v_loaded+v_rejected then
raise_application_error(-20099,'Recruitment cleaning reconciliation failed.');
end if;
update import_logs set finished_at=systimestamp,rows_read=v_read,rows_loaded=v_loaded,rows_corrected=v_corrected,rows_rejected=v_rejected,status='COMPLETED' where import_id=v_import_id;
dbms_output.put_line('SOURCE: '||p_source);
dbms_output.put_line('RAW RECORDS: '||v_read);
dbms_output.put_line('LOADED: '||v_loaded);
dbms_output.put_line('CORRECTED: '||v_corrected);
dbms_output.put_line('REJECTED: '||v_rejected);
dbms_output.put_line('VERIFICATION: PASS');
dbms_output.put_line('----------------------------------------');
end clean_data;
end recruitment_cleaning_pkg;
/
show errors package recruitment_cleaning_pkg
show errors package body recruitment_cleaning_pkg
-- Execute recruitment data cleaning
begin
recruitment_cleaning_pkg.clean_data('SYNTHETIC_USERS');
commit;
recruitment_cleaning_pkg.clean_data('SYNTHETIC_PROFILES');
commit;
recruitment_cleaning_pkg.clean_data('SYNTHETIC_CANDIDATE_SKILLS');
commit;
recruitment_cleaning_pkg.clean_data('SYNTHETIC_APPLICATIONS');
commit;
exception
when others then
rollback;
raise;
end;
/
-- Verify package compilation
select object_name,object_type,status from user_objects where object_name='RECRUITMENT_CLEANING_PKG';
-- Verify recruitment table counts
select 'USERS' as table_name,count(*) as total from users union all select 'CANDIDATE_PROFILES',count(*) from candidate_profiles union all select 'CANDIDATE_SKILLS',count(*) from candidate_skills union all select 'APPLICATIONS',count(*) from applications;
-- Verify users by role
select role_code,status,count(*) as total from users group by role_code,status order by role_code,status;
-- Verify applications
select status,count(*) as total from applications group by status;
-- Recruitment cleaning results
select source_name,rows_read,rows_loaded,rows_corrected,rows_rejected,status from import_logs where source_name in ('SYNTHETIC_USERS','SYNTHETIC_PROFILES','SYNTHETIC_CANDIDATE_SKILLS','SYNTHETIC_APPLICATIONS') order by import_id;
-- Recruitment rejection reasons
select substr(r.reason,1,80) as rejection_reason,count(*) as total from rejected_records r join import_logs l on r.import_id=l.import_id where l.source_name in ('SYNTHETIC_USERS','SYNTHETIC_PROFILES','SYNTHETIC_CANDIDATE_SKILLS','SYNTHETIC_APPLICATIONS') group by r.reason order by total desc;
-- Section 3: Consolidated data cleaning report
select source_name,rows_read,rows_loaded,rows_corrected,rows_rejected,rows_excluded,case when rows_read=rows_loaded+rows_rejected+rows_excluded then 'PASS' else 'FAIL' end as verification from import_logs order by import_id;
-- Overall totals without double-counting historical jobs
select sum(rows_read) as raw_records,sum(rows_loaded) as accepted,sum(rows_corrected) as corrected,sum(rows_rejected) as rejected,sum(rows_excluded) as excluded,case when sum(rows_read)=sum(rows_loaded+rows_rejected+rows_excluded) then 'PASS' else 'FAIL' end as verification from import_logs where status='COMPLETED' and source_name<>'HISTORICAL_JOB_SKILLS';
-- All remaining rejection reasons
select substr(reason,1,80) as rejection_reason,count(*) as total from rejected_records group by reason order by total desc;
-- Verify staging records against cleaning report
declare
v_count number;
v_raw number := 0;
v_processed number;
begin
for r in (select table_name from user_tables where table_name like 'STG\_%' escape '\') loop
execute immediate 'select count(*) from '||r.table_name into v_count;
v_raw := v_raw+v_count;
end loop;
select sum(rows_read) into v_processed from import_logs where status='COMPLETED' and source_name<>'HISTORICAL_JOB_SKILLS';
dbms_output.put_line('========================================');
dbms_output.put_line('RWANDAHIRE FINAL CLEANING VERIFICATION');
dbms_output.put_line('TOTAL RAW RECORDS: '||v_raw);
dbms_output.put_line('TOTAL PROCESSED RECORDS: '||v_processed);
if v_raw=v_processed then
dbms_output.put_line('OVERALL VERIFICATION: PASS');
else
dbms_output.put_line('OVERALL VERIFICATION: FAIL');
end if;
dbms_output.put_line('========================================');
end;
/