-- ==========================================
-- Project: RwandaHire
-- Author: Muyango Hirwa Herve
-- Student ID: 29276
-- Script: 04c_clean_relationships.sql
-- Purpose: Clean relationships, technical skills and employment data
-- ==========================================

set serveroutput on size unlimited
whenever sqlerror exit sql.sqlcode rollback
alter session set nls_numeric_characters = '.,';
create or replace package relationship_cleaning_pkg as
procedure clean_data(p_source varchar2);
end relationship_cleaning_pkg;
/
create or replace package body relationship_cleaning_pkg as
function safe_number(p_value varchar2) return number is
begin
return to_number(trim(p_value) default null on conversion error);
end;
procedure clean_data(p_source varchar2) is
v_import_id number;
v_read number := 0;
v_loaded number := 0;
v_corrected number := 0;
v_rejected number := 0;
v_excluded number := 0;
v_existing number;
v_skill_id number;
v_age number;
v_weight number;
v_score number;
v_year number;
v_name varchar2(32767);
v_status varchar2(500);
v_text varchar2(32767);
v_token varchar2(32767);
v_reason varchar2(2000);
v_fixed boolean;
v_pos number;
v_count pls_integer := 0;
c_token constant varchar2(200) := q'~('([^'\\]|\\.)*'|"([^"\\]|\\.)*")~';
c_list constant varchar2(500) := '^[[:space:]]*\[[[:space:]]*(' || c_token || '([[:space:]]*,[[:space:]]*' || c_token || ')*)?[[:space:]]*\][[:space:]]*$';
type skill_cache_type is table of number index by varchar2(1000);
type seen_type is table of boolean index by varchar2(1000);
type names_type is table of varchar2(250) index by pls_integer;
type job_ids_type is table of varchar2(80) index by pls_integer;
type skill_ids_type is table of number index by pls_integer;
v_cache skill_cache_type;
v_seen seen_type;
v_names names_type;
v_job_ids job_ids_type;
v_skill_ids skill_ids_type;
-- Record rejected raw records
procedure reject_row(p_row number,p_key varchar2,p_reason varchar2) is
begin
insert into rejected_records(import_id,source_row_no,raw_key,reason) values(v_import_id,p_row,substr(p_key,1,50),p_reason);
v_rejected := v_rejected + 1;
end;
-- Count successfully loaded raw records
procedure loaded_row(p_fixed boolean default false) is
begin
v_loaded := v_loaded + 1;
if p_fixed then
v_corrected := v_corrected + 1;
end if;
end;
-- Find or create a standardized skill
function get_skill(p_name varchar2,p_kind varchar2) return number is
l_id number;
l_key varchar2(1000);
begin
l_key := p_kind || ':' || p_name;
if v_cache.exists(l_key) then
return v_cache(l_key);
end if;
begin
insert into skills(skill_name,skill_kind) values(p_name,p_kind) returning skill_id into l_id;
exception
when dup_val_on_index then
select skill_id into l_id from skills where skill_name=p_name and skill_kind=p_kind;
end;
v_cache(l_key) := l_id;
return l_id;
end;
-- Insert a job-skill relationship
procedure add_job_skill(p_row number,p_raw_key varchar2,p_job varchar2,p_skill number,p_fixed boolean) is
begin
insert into job_skills(job_id,skill_id) values(p_job,p_skill);
loaded_row(p_fixed);
exception
when dup_val_on_index then
reject_row(p_row,p_raw_key,'Duplicate job-skill relationship');
end;
-- Bulk insertion of historical skill relationships
procedure flush_skills is
begin
if v_count > 0 then
forall i in 1..v_count
insert into job_skills(job_id,skill_id) values(v_job_ids(i),v_skill_ids(i));
v_job_ids.delete;
v_skill_ids.delete;
v_count := 0;
end if;
end;
begin
-- Validate source
if p_source is null or p_source not in ('LINKEDIN_JOB_INDUSTRIES','LINKEDIN_JOB_SKILLS','HISTORICAL_JOB_SKILLS','ONET_ESSENTIAL_SKILLS','ONET_SOFTWARE_SKILLS','SYNTHETIC_JOB_SKILLS','NISR_2023','NISR_2025') then
raise_application_error(-20095,'Invalid cleaning source.');
end if;
-- Prevent duplicate batch execution
select count(*) into v_existing from import_logs where source_name=p_source and status='COMPLETED';
if v_existing > 0 then
dbms_output.put_line(p_source || ': Already completed. Skipping.');
return;
end if;
insert into import_logs(source_name) values(p_source) returning import_id into v_import_id;
-- Cache existing skills
for r in (select skill_id,skill_name,skill_kind from skills) loop
v_cache(r.skill_kind || ':' || r.skill_name) := r.skill_id;
end loop;
-- SECTION 1: LinkedIn job-industry relationships
if p_source = 'LINKEDIN_JOB_INDUSTRIES' then
for r in (select s.source_row_no,s.job_id as raw_job,s.industry_id as raw_industry,j.job_id,i.industry_id from stg_li_job_industries s left join jobs j on j.job_id='LI:' || cleaning_pkg.normalize_id(s.job_id) left join industries i on i.industry_id=cleaning_pkg.normalize_id(s.industry_id)) loop
v_read := v_read + 1;
if r.job_id is null then
reject_row(r.source_row_no,r.raw_job,'Missing or invalid job reference');
elsif r.industry_id is null then
reject_row(r.source_row_no,r.raw_industry,'Missing or invalid industry reference');
else
begin
insert into job_industries(job_id,industry_id) values(r.job_id,r.industry_id);
loaded_row(cleaning_pkg.normalize_id(r.raw_job)<>r.raw_job or cleaning_pkg.normalize_id(r.raw_industry)<>r.raw_industry);
exception
when dup_val_on_index then
reject_row(r.source_row_no,r.raw_job,'Duplicate job-industry relationship');
end;
end if;
end loop;
-- SECTION 2: LinkedIn job-skill relationships
elsif p_source = 'LINKEDIN_JOB_SKILLS' then
for r in (select s.source_row_no,s.job_id as raw_job,s.skill_abr,j.job_id,k.skill_id from stg_li_job_skills s left join jobs j on j.job_id='LI:' || cleaning_pkg.normalize_id(s.job_id) left join (select upper(trim(skill_abr)) as skill_abr,min(lower(trim(skill_name))) as skill_name from stg_li_skills group by upper(trim(skill_abr)) having count(distinct lower(trim(skill_name)))=1) m on m.skill_abr=upper(trim(s.skill_abr)) left join skills k on k.skill_name=m.skill_name and k.skill_kind='JOB_FUNCTION') loop
v_read := v_read + 1;
if r.job_id is null then
reject_row(r.source_row_no,r.raw_job,'Missing or invalid job reference');
elsif r.skill_id is null then
reject_row(r.source_row_no,r.skill_abr,'Missing or invalid skill reference');
else
add_job_skill(r.source_row_no,r.raw_job,r.job_id,r.skill_id,cleaning_pkg.normalize_id(r.raw_job)<>r.raw_job or upper(trim(r.skill_abr))<>r.skill_abr);
end if;
end loop;
-- SECTION 3: Extract historical technical skills
elsif p_source = 'HISTORICAL_JOB_SKILLS' then
for r in (select s.source_row_no,s.job_skills,j.job_id from stg_historical_jobs s left join jobs j on j.job_id='DJ:' || to_char(s.source_row_no)) loop
v_read := v_read + 1;
v_fixed := false;
v_reason := null;
v_seen.delete;
v_names.delete;
if r.job_id is null then
reject_row(r.source_row_no,to_char(r.source_row_no),'Historical job was not accepted');
elsif r.job_skills is null or dbms_lob.getlength(r.job_skills)=0 then
v_excluded := v_excluded + 1;
elsif dbms_lob.getlength(r.job_skills)>8000 then
reject_row(r.source_row_no,to_char(r.source_row_no),'Skill list exceeds processing length');
else
v_text := dbms_lob.substr(r.job_skills,8000,1);
if regexp_like(v_text,'^[[:space:]]*(\[[[:space:]]*\])?[[:space:]]*$') then
v_excluded := v_excluded + 1;
elsif not regexp_like(v_text,c_list) then
reject_row(r.source_row_no,to_char(r.source_row_no),'Invalid skill list format');
else
v_pos := 1;
loop
v_token := regexp_substr(v_text,c_token,1,v_pos);
exit when v_token is null;
v_token := substr(v_token,2,length(v_token)-2);
if regexp_like(v_token,q'~\\[^\\'"]~') then
v_reason := 'Unsupported escape sequence in skill name';
exit;
end if;
v_token := replace(v_token,chr(92)||chr(39),chr(39));
v_token := replace(v_token,chr(92)||chr(34),chr(34));
v_token := replace(v_token,chr(92)||chr(92),chr(92));
v_name := lower(trim(v_token));
if v_name is null or lengthb(v_name)>250 then
v_reason := 'Missing or oversized technical skill';
exit;
end if;
if v_name<>v_token then
v_fixed := true;
end if;
if v_seen.exists(v_name) then
v_fixed := true;
else
v_seen(v_name) := true;
v_names(v_names.count+1) := v_name;
end if;
v_pos := v_pos + 1;
end loop;
if v_reason is not null then
reject_row(r.source_row_no,to_char(r.source_row_no),v_reason);
elsif v_names.count=0 then
v_excluded := v_excluded + 1;
else
for i in 1..v_names.count loop
v_skill_id := get_skill(v_names(i),'TECHNICAL');
v_count := v_count + 1;
v_job_ids(v_count) := r.job_id;
v_skill_ids(v_count) := v_skill_id;
end loop;
loaded_row(v_fixed);
if v_count>=5000 then
flush_skills;
end if;
end if;
end if;
end if;
end loop;
flush_skills;
-- SECTION 4: O*NET essential and software skills
elsif p_source in ('ONET_ESSENTIAL_SKILLS','ONET_SOFTWARE_SKILLS') then
for r in (select s.source_row_no,s.occupation_code as raw_code,o.occupation_code,s.element_name as skill_name,s.data_value as raw_score,s.scale_id,s.scale_name,s.recommend_suppress,s.not_relevant,'ESSENTIAL_SKILLS' as source_file,'GENERAL' as skill_kind from stg_essential_skills s left join occupations o on o.occupation_code=upper(trim(s.occupation_code)) where p_source='ONET_ESSENTIAL_SKILLS' union all select s.source_row_no,s.occupation_code,o.occupation_code,s.workplace_example,null,null,null,null,null,'SOFTWARE_SKILLS','TECHNICAL' from stg_software_skills s left join occupations o on o.occupation_code=upper(trim(s.occupation_code)) where p_source='ONET_SOFTWARE_SKILLS') loop
v_read := v_read + 1;
v_name := lower(trim(r.skill_name));
v_score := safe_number(r.raw_score);
if r.source_file='ESSENTIAL_SKILLS' and (nvl(upper(trim(r.scale_id)),'?')<>'IM' and nvl(upper(trim(r.scale_name)),'?')<>'IMPORTANCE') then
v_excluded := v_excluded + 1;
elsif upper(trim(r.recommend_suppress)) in ('Y','YES','TRUE','1') or upper(trim(r.not_relevant)) in ('Y','YES','TRUE','1') then
v_excluded := v_excluded + 1;
elsif r.occupation_code is null then
reject_row(r.source_row_no,r.raw_code,'Invalid occupation reference');
elsif v_name is null or lengthb(v_name)>250 then
reject_row(r.source_row_no,r.raw_code,'Missing or oversized occupation skill');
elsif r.source_file='ESSENTIAL_SKILLS' and (v_score is null or v_score<1 or v_score>5) then
reject_row(r.source_row_no,r.raw_code,'Invalid importance score');
else
v_skill_id := get_skill(v_name,r.skill_kind);
begin
insert into occupation_skills(occupation_code,skill_id,source_file,importance_score) values(r.occupation_code,v_skill_id,r.source_file,v_score);
loaded_row(v_name<>r.skill_name or r.occupation_code<>r.raw_code);
exception
when dup_val_on_index then
reject_row(r.source_row_no,r.raw_code,'Duplicate occupation-skill relationship');
end;
end if;
end loop;
-- SECTION 5: Synthetic vacancy skills
elsif p_source='SYNTHETIC_JOB_SKILLS' then
for r in (select s.source_row_no,s.job_id as raw_job,s.skill_name,s.data_source,j.job_id from stg_syn_job_skills s left join jobs j on j.job_id='SYN:' || upper(trim(s.job_id))) loop
v_read := v_read + 1;
v_name := lower(trim(r.skill_name));
if nvl(upper(trim(r.data_source)),'?')<>'SYNTHETIC' then
reject_row(r.source_row_no,r.raw_job,'Invalid synthetic source label');
elsif r.job_id is null then
reject_row(r.source_row_no,r.raw_job,'Missing or invalid job reference');
elsif v_name is null or lengthb(v_name)>250 then
reject_row(r.source_row_no,r.raw_job,'Missing or oversized skill name');
else
v_skill_id := get_skill(v_name,'TECHNICAL');
add_job_skill(r.source_row_no,r.raw_job,r.job_id,v_skill_id,v_name<>r.skill_name or upper(trim(r.raw_job))<>r.raw_job);
end if;
end loop;
-- SECTION 6: NISR employment records
elsif p_source in ('NISR_2023','NISR_2025') then
v_year := to_number(substr(p_source,6));
for r in (select * from stg_labour_force where trim(lfs_year)=to_char(v_year)) loop
v_read := v_read + 1;
v_age := safe_number(r.a04);
v_weight := safe_number(r.weight2);
v_status := upper(trim(r.status1));
v_reason := null;
if v_age is null or v_age<0 or v_age>999 or v_age<>trunc(v_age) then
v_reason := 'Missing or invalid age';
elsif v_age<16 and v_status is null then
v_excluded := v_excluded + 1;
continue;
elsif v_age<16 then
v_reason := 'Employment status supplied below working age';
elsif v_status is null or v_status not in ('EMPLOYED','UNEMPLOYED','OUT OF LABOUR FORCE') then
v_reason := 'Missing or invalid labour status';
elsif v_weight is null or v_weight<=0 then
v_reason := 'Missing or invalid survey weight';
elsif lengthb(trim(r.province))>80 or lengthb(trim(r.code_dis))>80 or lengthb(trim(r.code_ur))>40 or lengthb(trim(r.attained))>200 or lengthb(trim(r.isco2digit))>120 or lengthb(trim(r.isic2digitdigit))>120 then
v_reason := 'Employment field exceeds allowed length';
end if;
if v_reason is not null then
reject_row(r.source_row_no,to_char(r.source_row_no),v_reason);
else
begin
insert into labour_force(survey_year,source_row_no,province,district,area_type,age,survey_weight,labour_status,education_level,occupation_code,industry_code) values(v_year,r.source_row_no,trim(r.province),trim(r.code_dis),trim(r.code_ur),v_age,v_weight,v_status,trim(r.attained),trim(r.isco2digit),trim(r.isic2digitdigit));
loaded_row(v_status<>r.status1 or trim(r.province)<>r.province or trim(r.code_dis)<>r.code_dis);
exception
when dup_val_on_index then
reject_row(r.source_row_no,to_char(r.source_row_no),'Duplicate employment survey record');
end;
end if;
end loop;
end if;
-- Reconcile every processed raw record
if v_read<>v_loaded+v_rejected+v_excluded then
raise_application_error(-20096,'Cleaning reconciliation failed.');
end if;
update import_logs set finished_at=systimestamp,rows_read=v_read,rows_loaded=v_loaded,rows_corrected=v_corrected,rows_rejected=v_rejected,rows_excluded=v_excluded,status='COMPLETED' where import_id=v_import_id;
dbms_output.put_line('SOURCE: ' || p_source);
dbms_output.put_line('RAW RECORDS: ' || v_read);
dbms_output.put_line('LOADED: ' || v_loaded);
dbms_output.put_line('CORRECTED: ' || v_corrected);
dbms_output.put_line('REJECTED: ' || v_rejected);
dbms_output.put_line('EXCLUDED: ' || v_excluded);
dbms_output.put_line('VERIFICATION: PASS');
dbms_output.put_line('----------------------------------------');
end clean_data;
end relationship_cleaning_pkg;
/
show errors package relationship_cleaning_pkg
show errors package body relationship_cleaning_pkg
-- Execute all cleaning batches
begin
relationship_cleaning_pkg.clean_data('LINKEDIN_JOB_INDUSTRIES');
commit;
relationship_cleaning_pkg.clean_data('LINKEDIN_JOB_SKILLS');
commit;
relationship_cleaning_pkg.clean_data('HISTORICAL_JOB_SKILLS');
commit;
relationship_cleaning_pkg.clean_data('ONET_ESSENTIAL_SKILLS');
commit;
relationship_cleaning_pkg.clean_data('ONET_SOFTWARE_SKILLS');
commit;
relationship_cleaning_pkg.clean_data('SYNTHETIC_JOB_SKILLS');
commit;
relationship_cleaning_pkg.clean_data('NISR_2023');
commit;
relationship_cleaning_pkg.clean_data('NISR_2025');
commit;
exception
when others then
rollback;
raise;
end;
/
-- Verify package compilation
select object_name,object_type,status from user_objects where object_name='RELATIONSHIP_CLEANING_PKG';
-- Verify final table counts
select 'SKILLS' as table_name,count(*) as total from skills union all select 'JOB_SKILLS',count(*) from job_skills union all select 'JOB_INDUSTRIES',count(*) from job_industries union all select 'OCCUPATION_SKILLS',count(*) from occupation_skills union all select 'LABOUR_FORCE',count(*) from labour_force;
-- Verify skill categories
select skill_kind,count(*) as total from skills group by skill_kind order by skill_kind;
-- Verify job skills by source
select j.data_source,count(*) as total_relationships from job_skills s join jobs j on j.job_id=s.job_id group by j.data_source order by j.data_source;
-- Verify NISR employment data
select survey_year,labour_status,count(*) as total from labour_force group by survey_year,labour_status order by survey_year,labour_status;
-- Cleaning report
select source_name,rows_read,rows_loaded,rows_corrected,rows_rejected,rows_excluded,status from import_logs where source_name in ('LINKEDIN_JOB_INDUSTRIES','LINKEDIN_JOB_SKILLS','HISTORICAL_JOB_SKILLS','ONET_ESSENTIAL_SKILLS','ONET_SOFTWARE_SKILLS','SYNTHETIC_JOB_SKILLS','NISR_2023','NISR_2025') order by import_id;
-- Rejection reasons
select substr(r.reason,1,80) as rejection_reason,count(*) as total from rejected_records r join import_logs l on r.import_id=l.import_id where l.source_name in ('LINKEDIN_JOB_INDUSTRIES','LINKEDIN_JOB_SKILLS','HISTORICAL_JOB_SKILLS','ONET_ESSENTIAL_SKILLS','ONET_SOFTWARE_SKILLS','SYNTHETIC_JOB_SKILLS','NISR_2023','NISR_2025') group by r.reason order by total desc;
-- Reconciliation
select source_name,rows_read,rows_loaded+rows_rejected+rows_excluded as accounted_records,case when rows_read=rows_loaded+rows_rejected+rows_excluded then 'PASS' else 'FAIL' end as verification from import_logs where source_name in ('LINKEDIN_JOB_INDUSTRIES','LINKEDIN_JOB_SKILLS','HISTORICAL_JOB_SKILLS','ONET_ESSENTIAL_SKILLS','ONET_SOFTWARE_SKILLS','SYNTHETIC_JOB_SKILLS','NISR_2023','NISR_2025') order by import_id;