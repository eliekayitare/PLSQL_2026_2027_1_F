set verify off
set serveroutput on size unlimited
set linesize 200
set timing on

declare
  l_count number;
begin
  if user <> 'NCD_CARE' then
    raise_application_error(-20001, 'connected as ' || user || ' - run this script as ncd_care');
  end if;
  select count(*) into l_count from user_objects
   where object_name = 'NCD_IMPORT_PKG' and object_type = 'PACKAGE BODY' and status = 'VALID';
  if l_count = 0 then
    raise_application_error(-20002, 'ncd_import_pkg not found or invalid - run 05_import_package.sql first');
  end if;
end;
/


create or replace package ncd_clean_pkg as

  procedure clean_batch (p_batch_id in import_batches.batch_id%type);

  procedure run_full_import;
end ncd_clean_pkg;
/

show errors

create or replace package body ncd_clean_pkg as
                                        false = keep every copy
  c_reject_duplicates constant boolean := true;

  procedure clean_batch (p_batch_id in import_batches.batch_id%type) is
    l_staged    number;
    l_loaded    number;
    l_rejected  number;
    l_sql       varchar2(4000);

    cursor c_rules is
      select 'DIABETES_BINARY' as col_name, 0 as lo, 1 as hi from dual
      union all select 'HIGHBP', 0, 1 from dual
      union all select 'HIGHCHOL', 0, 1 from dual
      union all select 'CHOLCHECK', 0, 1 from dual
      union all select 'BMI', 12, 70 from dual
      union all select 'SMOKER', 0, 1 from dual
      union all select 'STROKE', 0, 1 from dual
      union all select 'HEARTDISEASEORATTACK', 0, 1 from dual
      union all select 'PHYSACTIVITY', 0, 1 from dual
      union all select 'FRUITS', 0, 1 from dual
      union all select 'VEGGIES', 0, 1 from dual
      union all select 'HVYALCOHOLCONSUMP', 0, 1 from dual
      union all select 'ANYHEALTHCARE', 0, 1 from dual
      union all select 'NODOCBCCOST', 0, 1 from dual
      union all select 'GENHLTH', 1, 5 from dual
      union all select 'MENTHLTH', 0, 30 from dual
      union all select 'PHYSHLTH', 0, 30 from dual
      union all select 'DIFFWALK', 0, 1 from dual
      union all select 'SEX', 0, 1 from dual
      union all select 'AGE', 1, 13 from dual
      union all select 'EDUCATION', 1, 6 from dual
      union all select 'INCOME', 1, 8 from dual;
  begin
    select count(*) into l_staged from stg_brfss_2015 where batch_id = p_batch_id;
    if l_staged = 0 then
      raise_application_error(-20010, 'batch ' || p_batch_id || ' has no staged rows - load it first');
    end if;

    execute immediate 'truncate table brfss_respondents';
    delete from rejected_rows where batch_id = p_batch_id;

    for r in c_rules loop
      l_sql := 'insert into rejected_rows (batch_id, row_num, column_name, raw_value, reject_reason) '
            || 'select batch_id, row_num, :1, ' || r.col_name || ', '
            || 'case when ' || r.col_name || ' is null then ''missing value'' '
            || 'when validate_conversion(' || r.col_name || ' as number) = 0 then ''not a number'' '
            || 'else ''outside the range ' || r.lo || ' to ' || r.hi || ''' end '
            || 'from stg_brfss_2015 where batch_id = :2 and ('
            || r.col_name || ' is null '
            || 'or validate_conversion(' || r.col_name || ' as number) = 0 '
            || 'or to_number(' || r.col_name || ' default null on conversion error) not between :3 and :4)';
      execute immediate l_sql using lower(r.col_name), p_batch_id, r.lo, r.hi;
    end loop;

    if c_reject_duplicates then
      insert into rejected_rows (batch_id, row_num, column_name, raw_value, reject_reason)
      select batch_id, row_num, 'all columns', null, 'duplicate row'
        from (select s.batch_id, s.row_num,
                     row_number() over (partition by s.diabetes_binary, s.highbp, s.highchol, s.cholcheck, s.bmi,
                                                     s.smoker, s.stroke, s.heartdiseaseorattack, s.physactivity,
                                                     s.fruits, s.veggies, s.hvyalcoholconsump, s.anyhealthcare,
                                                     s.nodocbccost, s.genhlth, s.menthlth, s.physhlth, s.diffwalk,
                                                     s.sex, s.age, s.education, s.income
                                        order by s.row_num) as rn
                from stg_brfss_2015 s
               where s.batch_id = p_batch_id
                 and not exists (select 1 from rejected_rows x
                                  where x.batch_id = s.batch_id and x.row_num = s.row_num))
       where rn > 1;
    end if;

    insert into brfss_respondents (
      batch_id, diabetes_binary, highbp, highchol, cholcheck, bmi, smoker, stroke, heartdiseaseorattack,
      physactivity, fruits, veggies, hvyalcoholconsump, anyhealthcare, nodocbccost, genhlth,
      menthlth, physhlth, diffwalk, sex, age, education, income)
    select s.batch_id,
           to_number(s.diabetes_binary), to_number(s.highbp), to_number(s.highchol), to_number(s.cholcheck),
           to_number(s.bmi), to_number(s.smoker), to_number(s.stroke), to_number(s.heartdiseaseorattack),
           to_number(s.physactivity), to_number(s.fruits), to_number(s.veggies), to_number(s.hvyalcoholconsump),
           to_number(s.anyhealthcare), to_number(s.nodocbccost), to_number(s.genhlth), to_number(s.menthlth),
           to_number(s.physhlth), to_number(s.diffwalk), to_number(s.sex), to_number(s.age),
           to_number(s.education), to_number(s.income)
      from stg_brfss_2015 s
     where s.batch_id = p_batch_id
       and not exists (select 1 from rejected_rows x
                        where x.batch_id = s.batch_id and x.row_num = s.row_num);
    l_loaded := sql%rowcount;

    select count(distinct row_num) into l_rejected from rejected_rows where batch_id = p_batch_id;

    update import_batches
       set rows_loaded   = l_loaded,
           rows_rejected = l_rejected
     where batch_id = p_batch_id;
    commit;

    dbms_output.put_line('batch ' || p_batch_id || ' cleaned: ' || l_loaded || ' rows accepted, '
                         || l_rejected || ' rows rejected, ' || l_staged || ' rows staged');
  exception
    when others then
      rollback;
      raise;
  end clean_batch;

  procedure run_full_import is
    l_batch_id import_batches.batch_id%type;
  begin
    ncd_import_pkg.load_staging(l_batch_id);
    clean_batch(l_batch_id);
  end run_full_import;

end ncd_clean_pkg;
/

show errors

column object_name format a20
column object_type format a14
column status      format a8
select object_name, object_type, status
  from user_objects
 where object_name = 'NCD_CLEAN_PKG'
 order by object_type;

begin
  ncd_clean_pkg.clean_batch(ncd_import_pkg.latest_batch_id);
end;
/

select batch_id, rows_read, rows_loaded, rows_rejected,
       rows_loaded + rows_rejected as accounted_for, status
  from import_batches
 where batch_id = ncd_import_pkg.latest_batch_id;

column result format a6
select (select count(*) from stg_brfss_2015 where batch_id = ncd_import_pkg.latest_batch_id)  as staged_rows,
       (select count(*) from brfss_respondents)                                                as clean_rows,
       (select count(distinct row_num) from rejected_rows
         where batch_id = ncd_import_pkg.latest_batch_id)                                      as rejected_rows_distinct,
       case when (select count(*) from brfss_respondents)
               + (select count(distinct row_num) from rejected_rows where batch_id = ncd_import_pkg.latest_batch_id)
               = (select count(*) from stg_brfss_2015 where batch_id = ncd_import_pkg.latest_batch_id)
            then 'PASS' else 'FAIL' end                                                        as result
  from dual;

column column_name   format a22
column reject_reason format a32
select column_name, reject_reason, count(*) as rows_rejected
  from rejected_rows
 where batch_id = ncd_import_pkg.latest_batch_id
 group by column_name, reject_reason
 order by rows_rejected desc;

select count(*) as clean_rows, min(bmi) as bmi_min, max(bmi) as bmi_max, min(age) as age_min, max(age) as age_max
  from brfss_respondents;

select (select count(*) from brfss_respondents)
     - (select count(*)
          from (select distinct diabetes_binary, highbp, highchol, cholcheck, bmi, smoker, stroke,
                                heartdiseaseorattack, physactivity, fruits, veggies, hvyalcoholconsump,
                                anyhealthcare, nodocbccost, genhlth, menthlth, physhlth, diffwalk,
                                sex, age, education, income
                  from brfss_respondents)) as duplicates_left
  from dual;
