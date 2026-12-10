set verify off
set serveroutput on size unlimited
set linesize 200
set timing on

begin
  if user <> 'NCD_CARE' then
    raise_application_error(-20001, 'connected as ' || user || ' - run this script as ncd_care');
  end if;
end;
/

create or replace package ncd_import_pkg as

  procedure load_staging (p_batch_id out import_batches.batch_id%type);

  function staged_rows (p_batch_id in import_batches.batch_id%type) return number;

  function latest_batch_id return number;
end ncd_import_pkg;
/

show errors

create or replace package body ncd_import_pkg as

  c_ext_table constant varchar2(30) := 'EXT_BRFSS_2015';

  procedure close_batch (
    p_batch_id in import_batches.batch_id%type,
    p_read     in number,
    p_loaded   in number,
    p_status   in varchar2
  ) is
    pragma autonomous_transaction;
  begin
    if p_batch_id is not null then
      update import_batches
         set rows_read     = p_read,
             rows_loaded   = p_loaded,
             rows_rejected = 0,
             finished_at   = systimestamp,
             status        = p_status
       where batch_id = p_batch_id;
    end if;
    commit;
  end close_batch;

  procedure load_staging (p_batch_id out import_batches.batch_id%type) is
    l_file    varchar2(200);
    l_read    number := 0;
    l_loaded  number := 0;
  begin
    select location
      into l_file
      from user_external_locations
     where table_name = c_ext_table;

    execute immediate 'truncate table stg_brfss_2015';

    insert into import_batches (file_name, status)
    values (l_file, 'Running')
    returning batch_id into p_batch_id;
    commit;

    select count(*) into l_read from ext_brfss_2015;

    insert into stg_brfss_2015 (
      batch_id, row_num,
      diabetes_binary, highbp, highchol, cholcheck, bmi, smoker, stroke, heartdiseaseorattack,
      physactivity, fruits, veggies, hvyalcoholconsump, anyhealthcare, nodocbccost, genhlth,
      menthlth, physhlth, diffwalk, sex, age, education, income)
    select p_batch_id, rownum,
           diabetes_binary, highbp, highchol, cholcheck, bmi, smoker, stroke, heartdiseaseorattack,
           physactivity, fruits, veggies, hvyalcoholconsump, anyhealthcare, nodocbccost, genhlth,
           menthlth, physhlth, diffwalk, sex, age, education, income
      from ext_brfss_2015;
    l_loaded := sql%rowcount;
    commit;

    close_batch(p_batch_id, l_read, l_loaded, 'Success');
    dbms_output.put_line('batch ' || p_batch_id || ' loaded: ' || l_loaded || ' of ' || l_read || ' rows from ' || l_file);
  exception
    when others then
      rollback;
      close_batch(p_batch_id, l_read, 0, 'Failed');
      raise;
  end load_staging;

  function staged_rows (p_batch_id in import_batches.batch_id%type) return number is
    l_rows number;
  begin
    select count(*) into l_rows from stg_brfss_2015 where batch_id = p_batch_id;
    return l_rows;
  end staged_rows;

  function latest_batch_id return number is
    l_batch_id number;
  begin
    select max(batch_id) into l_batch_id from import_batches;
    return l_batch_id;
  end latest_batch_id;

end ncd_import_pkg;
/

show errors

column object_name format a20
column object_type format a14
column status      format a8
select object_name, object_type, status
  from user_objects
 where object_name = 'NCD_IMPORT_PKG'
 order by object_type;

declare
  l_batch_id import_batches.batch_id%type;
begin
  ncd_import_pkg.load_staging(l_batch_id);
  dbms_output.put_line('staged rows in batch ' || l_batch_id || ': ' || ncd_import_pkg.staged_rows(l_batch_id));
end;
/

column file_name format a52
select batch_id, file_name, rows_read, rows_loaded, rows_rejected, status,
       to_char(started_at, 'yyyy-mm-dd hh24:mi:ss')  as started_at,
       to_char(finished_at, 'yyyy-mm-dd hh24:mi:ss') as finished_at
  from import_batches

column result format a6
select (select count(*) from ext_brfss_2015)                              as csv_rows,
       ncd_import_pkg.staged_rows(ncd_import_pkg.latest_batch_id)         as stg_rows,
       (select count(distinct row_num) from stg_brfss_2015)               as distinct_row_nums,
       (select rows_loaded from import_batches
         where batch_id = ncd_import_pkg.latest_batch_id)                 as batch_rows_loaded,
       case when ncd_import_pkg.staged_rows(ncd_import_pkg.latest_batch_id) = (select count(*) from ext_brfss_2015)
             and ncd_import_pkg.staged_rows(ncd_import_pkg.latest_batch_id) = (select count(distinct row_num) from stg_brfss_2015)
             and ncd_import_pkg.staged_rows(ncd_import_pkg.latest_batch_id) = (select rows_loaded from import_batches
                                                                                where batch_id = ncd_import_pkg.latest_batch_id)
            then 'PASS' else 'FAIL' end                                   as result
  from dual;

select batch_id, row_num, diabetes_binary, highbp, highchol, bmi, genhlth, age, education, income
  from stg_brfss_2015
 where row_num <= 5
 order by row_num;
