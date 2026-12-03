-- Project: RwandaHire
-- Script: 03_import_raw_data.sql
-- Purpose: Verify raw data imported using SQL*Loader
-- Real and synthetic data remain unchanged in staging.
-- author: Muyango Hirwa Herve | id: 29276

set serveroutput on size unlimited

declare
    v_count number;
    v_total number := 0;
    v_tables number := 0;
begin
    dbms_output.put_line('RWANDAHIRE RAW DATA IMPORT REPORT');
    dbms_output.put_line('========================================');

    for r in (
        select table_name
        from user_tables
        where table_name like 'STG\_%' escape '\'
        order by table_name
    ) loop

        execute immediate
            'select count(*) from ' || r.table_name
        into v_count;

        dbms_output.put_line(
            rpad(r.table_name, 32) || v_count
        );

        v_total := v_total + v_count;
        v_tables := v_tables + 1;

    end loop;

    dbms_output.put_line('========================================');
    dbms_output.put_line('STAGING TABLES: ' || v_tables);
    dbms_output.put_line('TOTAL RAW RECORDS: ' || v_total);
    dbms_output.put_line('RAW DATA IMPORT VERIFICATION COMPLETED');
end;
/

-- Verify NISR records by year

select lfs_year, count(*) as total_records
from stg_labour_force
group by lfs_year
order by lfs_year;

-- Verify synthetic data source

select data_source, count(*) as total_records
from stg_syn_jobs
group by data_source;

-- Demonstrate raw data requiring cleaning

select count(*) as missing_company_ids
from stg_li_jobs
where trim(company_id) is null;

select count(*) as missing_salary
from stg_li_jobs
where min_salary is null
and max_salary is null
and med_salary is null;

select count(*) as missing_historical_skills
from stg_historical_jobs
where job_skills is null
or dbms_lob.getlength(job_skills) = 0
or regexp_like(job_skills, '^[[:space:]]*(\[[[:space:]]*\])?[[:space:]]*$');