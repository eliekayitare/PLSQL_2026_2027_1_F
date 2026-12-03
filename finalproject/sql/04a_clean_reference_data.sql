-- ==========================================
-- Project: RwandaHire
-- Author: Muyango Hirwa Herve
-- Student ID: 29276
-- Script: 04a_clean_reference_data.sql
-- Purpose: Clean and finalize reference data
-- ==========================================

set serveroutput on size unlimited
whenever sqlerror exit sql.sqlcode rollback
begin
if user <> 'RWANDAHIRE' then
raise_application_error(-20090, 'Use the RwandaHire connection.');
end if;
end;
/
create or replace package cleaning_pkg as
function normalize_id(p_value varchar2) return varchar2;
procedure load_references;
end cleaning_pkg;
/
create or replace package body cleaning_pkg as
function normalize_id(p_value varchar2) return varchar2 is
begin
if regexp_like(trim(p_value), '^[0-9]+(\.0+)?$') then
return regexp_replace(trim(p_value), '\.0+$', '');
end if;
return null;
end normalize_id;
procedure load_references is
v_import_id number;
v_read number;
v_loaded number;
v_rejected number;
v_corrected number;
v_existing number;
v_id varchar2(200);
v_name varchar2(4000);
v_source varchar2(100);
procedure start_batch(p_source varchar2) is
begin
v_read := 0;
v_loaded := 0;
v_rejected := 0;
v_corrected := 0;
v_source := p_source;
insert into import_logs(source_name) values (p_source) returning import_id into v_import_id;
end;
procedure reject_row(p_row number, p_key varchar2, p_reason varchar2) is
begin
insert into rejected_records(import_id, source_row_no, raw_key, reason) values (v_import_id, p_row, p_key, p_reason);
v_rejected := v_rejected + 1;
end;
procedure finish_batch is
begin
update import_logs set finished_at = systimestamp, rows_read = v_read, rows_loaded = v_loaded, rows_rejected = v_rejected, rows_corrected = v_corrected, status = 'COMPLETED' where import_id = v_import_id;
dbms_output.put_line(v_source);
dbms_output.put_line('Read: ' || v_read || ' | Loaded: ' || v_loaded || ' | Corrected: ' || v_corrected || ' | Rejected: ' || v_rejected);
dbms_output.put_line('----------------------------------------');
end;
procedure clean_company(p_row number, p_id varchar2, p_name varchar2, p_location varchar2, p_country varchar2, p_source varchar2) is
l_id varchar2(200);
l_key varchar2(200);
l_name varchar2(4000);
begin
v_read := v_read + 1;
l_name := trim(p_name);
if p_source = 'LINKEDIN' then
l_id := normalize_id(p_id);
l_key := 'LI:' || l_id;
else
l_id := upper(trim(p_id));
l_key := 'SYN:' || l_id;
end if;
if l_id is null then
reject_row(p_row, p_id, 'Missing or invalid company ID');
elsif l_name is null then
reject_row(p_row, p_id, 'Missing company name');
elsif lengthb(l_key) > 80 or lengthb(l_name) > 400 or lengthb(trim(p_location)) > 400 or lengthb(trim(p_country)) > 100 then
reject_row(p_row, p_id, 'Company field exceeds allowed length');
else
insert into companies(company_id, company_name, location, country, data_source, source_company_id) values (l_key, l_name, trim(p_location), trim(p_country), p_source, l_id);
v_loaded := v_loaded + 1;
if l_id <> p_id or l_name <> p_name then
v_corrected := v_corrected + 1;
end if;
end if;
exception
when dup_val_on_index then
reject_row(p_row, p_id, 'Duplicate company ID');
end;
begin
select (select count(*) from companies) + (select count(*) from industries) + (select count(*) from skills) + (select count(*) from occupations) into v_existing from dual;
if v_existing > 0 then
raise_application_error(-20091, 'Reference tables already contain data.');
end if;
-- 1. Clean LinkedIn companies
start_batch('LINKEDIN_COMPANIES');
for r in (select * from stg_li_companies order by source_row_no) loop
clean_company(r.source_row_no, r.company_id, r.name, trim(r.city) || case when trim(r.city) is not null and trim(r.state) is not null then ', ' end || trim(r.state), r.country, 'LINKEDIN');
end loop;
finish_batch;
-- 2. Clean synthetic companies
start_batch('SYNTHETIC_COMPANIES');
for r in (select * from stg_syn_companies order by source_row_no) loop
if nvl(upper(trim(r.data_source)), '?') <> 'SYNTHETIC' then
v_read := v_read + 1;
reject_row(r.source_row_no, r.company_id, 'Invalid synthetic source label');
else
clean_company(r.source_row_no, r.company_id, r.company_name, r.location, null, 'SYNTHETIC');
end if;
end loop;
finish_batch;
-- 3. Clean industries
start_batch('LINKEDIN_INDUSTRIES');
for r in (select * from stg_li_industries order by source_row_no) loop
v_read := v_read + 1;
v_id := normalize_id(r.industry_id);
v_name := trim(r.industry_name);
if v_id is null or v_name is null then
reject_row(r.source_row_no, r.industry_id, 'Missing or invalid industry information');
elsif lengthb(v_id) > 80 or lengthb(v_name) > 250 then
reject_row(r.source_row_no, r.industry_id, 'Industry field exceeds allowed length');
else
begin
insert into industries(industry_id, industry_name) values (v_id, v_name);
v_loaded := v_loaded + 1;
if v_id <> r.industry_id or v_name <> r.industry_name then
v_corrected := v_corrected + 1;
end if;
exception
when dup_val_on_index then
reject_row(r.source_row_no, r.industry_id, 'Duplicate industry ID');
end;
end if;
end loop;
finish_batch;
-- 4. Clean LinkedIn skills
start_batch('LINKEDIN_SKILLS');
for r in (select * from stg_li_skills order by source_row_no) loop
v_read := v_read + 1;
v_name := lower(trim(r.skill_name));
if trim(r.skill_abr) is null or v_name is null then
reject_row(r.source_row_no, r.skill_abr, 'Missing skill information');
elsif lengthb(v_name) > 250 then
reject_row(r.source_row_no, r.skill_abr, 'Skill name exceeds allowed length');
else
begin
insert into skills(skill_name, skill_kind) values (v_name, 'JOB_FUNCTION');
v_loaded := v_loaded + 1;
if v_name <> r.skill_name then
v_corrected := v_corrected + 1;
end if;
exception
when dup_val_on_index then
reject_row(r.source_row_no, r.skill_abr, 'Duplicate skill definition');
end;
end if;
end loop;
finish_batch;
-- 5. Clean O*NET occupations
start_batch('ONET_OCCUPATIONS');
for r in (select * from stg_occupations order by source_row_no) loop
v_read := v_read + 1;
v_id := upper(trim(r.occupation_code));
v_name := trim(r.title);
if v_id is null or v_name is null then
reject_row(r.source_row_no, r.occupation_code, 'Missing occupation code or title');
elsif lengthb(v_id) > 20 or lengthb(v_name) > 400 then
reject_row(r.source_row_no, r.occupation_code, 'Occupation field exceeds allowed length');
else
begin
insert into occupations(occupation_code, occupation_title, description) values (v_id, v_name, r.description);
v_loaded := v_loaded + 1;
if v_id <> r.occupation_code or v_name <> r.title then
v_corrected := v_corrected + 1;
end if;
exception
when dup_val_on_index then
reject_row(r.source_row_no, r.occupation_code, 'Duplicate occupation code');
end;
end if;
end loop;
finish_batch;
dbms_output.put_line('REFERENCE CLEANING COMPLETED');
end load_references;
end cleaning_pkg;
/
show errors package cleaning_pkg
show errors package body cleaning_pkg
-- Execute cleaning
begin
cleaning_pkg.load_references;
commit;
exception
when others then
rollback;
raise;
end;
/
-- Verify package compilation
select object_name, object_type, status from user_objects where object_name = 'CLEANING_PKG';
-- Verify cleaned records
select 'COMPANIES' as table_name, count(*) as total from companies union all select 'INDUSTRIES', count(*) from industries union all select 'SKILLS', count(*) from skills union all select 'OCCUPATIONS', count(*) from occupations;
-- Display cleaning report
select source_name, rows_read, rows_loaded, rows_corrected, rows_rejected, status from import_logs order by import_id;
-- Display rejection reasons
select reason, count(*) as total from rejected_records group by reason order by total desc;
-- Verify that all processed records are accounted for
select source_name, rows_read, rows_loaded + rows_rejected + rows_excluded as accounted_records, 
case 
when rows_read = rows_loaded + rows_rejected + rows_excluded then 'PASS' 
else 'FAIL' 
end as verification from import_logs 
order by import_id;