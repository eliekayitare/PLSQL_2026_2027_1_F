-- ==========================================
-- Project: RwandaHire
-- Author: Muyango Hirwa Herve
-- Student ID: 29276
-- Script: 04b_clean_jobs.sql
-- Purpose: Clean real and synthetic job vacancies using bulk processing
-- ==========================================

set serveroutput on size unlimited
whenever sqlerror exit sql.sqlcode rollback
alter session set nls_numeric_characters = '.,';
create or replace package job_cleaning_pkg as
procedure load_jobs(p_source varchar2);
end job_cleaning_pkg;
/
create or replace package body job_cleaning_pkg as
-- Convert raw numeric values safely
function safe_number(p_value varchar2) return number is
begin
return to_number(trim(p_value) default null on conversion error);
end;
-- Convert normal dates
function safe_date(p_value varchar2) return date is
begin
return to_date(substr(trim(p_value),1,10) default null on conversion error,'FXYYYY-MM-DD');
end;
-- Convert LinkedIn timestamps from milliseconds
function epoch_date(p_value varchar2) return date is
v_number number;
begin
v_number := safe_number(p_value);
if v_number is null or v_number < 0 or v_number > 253402214400000 then
return null;
end if;
return date '1970-01-01' + v_number/86400000;
end;
-- Validate numeric fields
function invalid_number(p_raw varchar2,p_value number,p_limit number) return boolean is
begin
if trim(p_raw) is null then
return false;
end if;
return p_value is null or p_value < 0 or round(p_value,2) >= p_limit;
end;
procedure load_jobs(p_source varchar2) is
type raw_record is record(
row_no number,
raw_id varchar2(100),
raw_company varchar2(100),
company_key varchar2(80),
title varchar2(4000),
description clob,
location varchar2(4000),
country varchar2(1000),
min_sal varchar2(100),
max_sal varchar2(100),
med_sal varchar2(100),
currency varchar2(100),
pay_period varchar2(100),
education varchar2(1000),
experience varchar2(100),
posted varchar2(100),
fallback_date varchar2(100),
closing varchar2(100),
raw_status varchar2(100),
source_label varchar2(100)
);
type raw_table is table of raw_record index by pls_integer;
type job_table is table of jobs%rowtype index by pls_integer;
type number_table is table of number index by pls_integer;
v_raw raw_table;
v_ready job_table;
v_map number_table;
v_fixes number_table;
v_errors number_table;
v_job jobs%rowtype;
v_empty jobs%rowtype;
r raw_record;
c sys_refcursor;
v_import_id number;
v_read number := 0;
v_loaded number := 0;
v_corrected number := 0;
v_rejected number := 0;
v_existing number;
v_index number;
v_fixed number;
v_min number;
v_max number;
v_med number;
v_exp number;
v_id varchar2(200);
v_key varchar2(200);
v_status varchar2(100);
v_reason varchar2(2000);
v_batch varchar2(100);
v_posted date;
v_closing date;
e_bulk_errors exception;
pragma exception_init(e_bulk_errors,-24381);
procedure reject_row(p_row number,p_key varchar2,p_reason varchar2) is
begin
insert into rejected_records(import_id,source_row_no,raw_key,reason) values(v_import_id,p_row,p_key,p_reason);
v_rejected := v_rejected + 1;
end;
begin
if p_source is null or p_source not in ('LINKEDIN','DATA_JOBS','SYNTHETIC') then
raise_application_error(-20092,'Invalid job data source.');
end if;
select count(*) into v_existing from jobs where data_source = p_source;
if v_existing > 0 then
raise_application_error(-20091,'Jobs from this source have already been loaded.');
end if;
-- Select LinkedIn raw jobs
if p_source = 'LINKEDIN' then
v_batch := 'LINKEDIN_JOBS';
open c for select s.source_row_no,s.job_id,s.company_id,b.company_id,s.title,s.description,s.location,null,s.min_salary,s.max_salary,s.med_salary,s.currency,s.pay_period,null,null,s.listed_time,s.original_listed_time,coalesce(s.closed_time,s.expiry),'HISTORICAL','LINKEDIN' from stg_li_jobs s left join companies b on b.company_id = 'LI:' || cleaning_pkg.normalize_id(s.company_id) order by s.source_row_no;
-- Select historical Data Jobs
elsif p_source = 'DATA_JOBS' then
v_batch := 'HISTORICAL_JOBS';
open c for select s.source_row_no,to_char(s.source_row_no),null,null,s.job_title,to_clob(null),s.job_location,s.job_country,null,null,coalesce(trim(s.salary_year_avg),trim(s.salary_hour_avg)),null,case when trim(s.salary_year_avg) is not null then 'YEAR' when trim(s.salary_hour_avg) is not null then 'HOUR' else s.salary_rate end,null,null,s.job_posted_date,null,null,'HISTORICAL','DATA_JOBS' from stg_historical_jobs s order by s.source_row_no;
-- Select AI-generated jobs
else
v_batch := 'SYNTHETIC_JOBS';
open c for select s.source_row_no,s.job_id,s.company_id,b.company_id,s.title,to_clob(null),s.location,'Rwanda',s.min_salary,s.max_salary,null,s.currency,null,s.required_education,s.required_experience,s.posted_date,null,null,s.status,s.data_source from stg_syn_jobs s left join companies b on b.company_id = 'SYN:' || upper(trim(s.company_id)) order by s.source_row_no;
end if;
insert into import_logs(source_name) values(v_batch) returning import_id into v_import_id;
-- Process 1000 records per batch
loop
fetch c bulk collect into v_raw limit 1000;
exit when v_raw.count = 0;
v_ready.delete;
v_map.delete;
v_fixes.delete;
v_errors.delete;
for i in 1..v_raw.count loop
r := v_raw(i);
v_read := v_read + 1;
v_job := v_empty;
v_reason := null;
v_fixed := 0;
v_closing := null;
-- Standardize identifiers and dates
if p_source = 'LINKEDIN' then
v_id := cleaning_pkg.normalize_id(r.raw_id);
v_key := 'LI:' || v_id;
v_posted := epoch_date(r.posted);
if v_posted is null then
v_posted := epoch_date(r.fallback_date);
if v_posted is not null then
v_fixed := 1;
end if;
end if;
v_closing := epoch_date(r.closing);
if trim(r.closing) is not null and (v_closing is null or v_closing < v_posted) then
v_closing := null;
v_fixed := 1;
end if;
if cleaning_pkg.normalize_id(r.raw_company) <> r.raw_company then
v_fixed := 1;
end if;
if r.raw_company is not null and r.company_key is null then
v_fixed := 1;
end if;
v_status := 'HISTORICAL';
elsif p_source = 'DATA_JOBS' then
v_id := trim(r.raw_id);
v_key := 'DJ:' || v_id;
v_posted := safe_date(r.posted);
v_status := 'HISTORICAL';
else
v_id := upper(trim(r.raw_id));
v_key := 'SYN:' || v_id;
v_posted := safe_date(r.posted);
v_status := upper(trim(r.raw_status));
if v_status <> r.raw_status or upper(trim(r.raw_company)) <> r.raw_company then
v_fixed := 1;
end if;
end if;
-- Convert salaries and experience
v_min := safe_number(r.min_sal);
v_max := safe_number(r.max_sal);
v_med := safe_number(r.med_sal);
v_exp := safe_number(r.experience);
-- Validate mandatory fields
if v_id is null then
v_reason := 'Missing or invalid job ID';
elsif trim(r.title) is null then
v_reason := 'Missing job title';
elsif lengthb(v_key) > 80 or lengthb(trim(r.title)) > 500 or lengthb(trim(r.location)) > 500 or lengthb(trim(r.country)) > 100 or lengthb(trim(r.education)) > 100 or lengthb(trim(r.currency)) > 10 or lengthb(trim(r.pay_period)) > 30 then
v_reason := 'Job field exceeds allowed length';
elsif v_posted is null then
v_reason := 'Missing or invalid posting date';
elsif invalid_number(r.min_sal,v_min,10000000000000000) or invalid_number(r.max_sal,v_max,10000000000000000) or invalid_number(r.med_sal,v_med,10000000000000000) then
v_reason := 'Invalid or negative salary';
elsif v_min > v_max then
v_reason := 'Minimum salary exceeds maximum salary';
elsif invalid_number(r.experience,v_exp,1000) then
v_reason := 'Invalid required experience';
elsif p_source = 'SYNTHETIC' and nvl(upper(trim(r.source_label)),'?') <> 'SYNTHETIC' then
v_reason := 'Invalid synthetic source label';
elsif p_source = 'SYNTHETIC' and r.company_key is null then
v_reason := 'Missing or invalid company reference';
elsif p_source = 'SYNTHETIC' and nvl(v_status,'?') not in ('DRAFT','OPEN','CLOSED','HISTORICAL') then
v_reason := 'Invalid vacancy status';
end if;
-- Reject invalid records
if v_reason is not null then
reject_row(r.row_no,r.raw_id,v_reason);
else
-- Prepare valid records
v_job.job_id := v_key;
v_job.source_job_id := v_id;
v_job.company_id := r.company_key;
v_job.title := trim(r.title);
v_job.description := r.description;
v_job.location := trim(r.location);
v_job.country := trim(r.country);
v_job.min_salary := v_min;
v_job.max_salary := v_max;
v_job.median_salary := v_med;
v_job.currency := upper(trim(r.currency));
v_job.pay_period := upper(trim(r.pay_period));
v_job.required_education := trim(r.education);
v_job.required_experience := v_exp;
v_job.posted_date := v_posted;
v_job.closing_date := v_closing;
v_job.status := v_status;
v_job.data_source := p_source;
if v_id <> r.raw_id or trim(r.title) <> r.title or trim(r.location) <> r.location or upper(trim(r.currency)) <> r.currency or upper(trim(r.pay_period)) <> r.pay_period or trim(r.education) <> r.education then
v_fixed := 1;
end if;
v_index := v_ready.count + 1;
v_ready(v_index) := v_job;
v_map(v_index) := i;
v_fixes(v_index) := v_fixed;
end if;
end loop;
-- Bulk insert valid records
if v_ready.count > 0 then
begin
forall i in 1..v_ready.count save exceptions
insert into jobs values v_ready(i);
exception
when e_bulk_errors then
for j in 1..sql%bulk_exceptions.count loop
v_errors(sql%bulk_exceptions(j).error_index) := sql%bulk_exceptions(j).error_code;
end loop;
end;
-- Account for successful and rejected inserts
for i in 1..v_ready.count loop
if v_errors.exists(i) then
if v_errors(i) = 1 then
reject_row(v_raw(v_map(i)).row_no,v_raw(v_map(i)).raw_id,'Duplicate job ID');
elsif v_errors(i) in (1400,1438,12899,2290,2291) then
reject_row(v_raw(v_map(i)).row_no,v_raw(v_map(i)).raw_id,'Database validation failed: ' || sqlerrm(-v_errors(i)));
else
raise_application_error(-20093,'Unexpected bulk insert error: ' || v_errors(i));
end if;
else
v_loaded := v_loaded + 1;
v_corrected := v_corrected + v_fixes(i);
end if;
end loop;
end if;
end loop;
close c;
-- Verify reconciliation
if v_read <> v_loaded + v_rejected then
raise_application_error(-20094,'Job cleaning reconciliation failed.');
end if;
-- Save cleaning statistics
update import_logs set finished_at = systimestamp,rows_read = v_read,rows_loaded = v_loaded,rows_corrected = v_corrected,rows_rejected = v_rejected,status = 'COMPLETED' where import_id = v_import_id;
dbms_output.put_line('SOURCE: ' || v_batch);
dbms_output.put_line('RAW RECORDS: ' || v_read);
dbms_output.put_line('LOADED: ' || v_loaded);
dbms_output.put_line('CORRECTED: ' || v_corrected);
dbms_output.put_line('REJECTED: ' || v_rejected);
dbms_output.put_line('VERIFICATION: PASS');
dbms_output.put_line('----------------------------------------');
end load_jobs;
end job_cleaning_pkg;
/
show errors package job_cleaning_pkg
show errors package body job_cleaning_pkg
-- Clean LinkedIn jobs
begin
job_cleaning_pkg.load_jobs('LINKEDIN');
commit;
exception
when others then
rollback;
raise;
end;
/
-- Clean historical jobs
begin
job_cleaning_pkg.load_jobs('DATA_JOBS');
commit;
exception
when others then
rollback;
raise;
end;
/
-- Clean synthetic jobs
begin
job_cleaning_pkg.load_jobs('SYNTHETIC');
commit;
exception
when others then
rollback;
raise;
end;
/
-- Verify package status
select object_name,object_type,status from user_objects where object_name = 'JOB_CLEANING_PKG';
-- Verify loaded vacancies
select data_source,status,count(*) as total_jobs from jobs group by data_source,status order by data_source,status;
-- Display job cleaning report
select source_name,rows_read,rows_loaded,rows_corrected,rows_rejected,status from import_logs where source_name in ('LINKEDIN_JOBS','HISTORICAL_JOBS','SYNTHETIC_JOBS') order by import_id;
-- Display job rejection reasons
select substr(r.reason,1,80) as rejection_reason,count(*) as total from rejected_records r join import_logs l on r.import_id = l.import_id where l.source_name in ('LINKEDIN_JOBS','HISTORICAL_JOBS','SYNTHETIC_JOBS') group by r.reason order by total desc;
-- Verify reconciliation
select source_name,rows_read,rows_loaded+rows_rejected+rows_excluded as accounted_records,case when rows_read=rows_loaded+rows_rejected+rows_excluded then 'PASS' else 'FAIL' end as verification from import_logs where source_name in ('LINKEDIN_JOBS','HISTORICAL_JOBS','SYNTHETIC_JOBS') order by import_id;