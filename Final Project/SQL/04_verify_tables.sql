set verify off
set linesize 200
set pagesize 100
set feedback on

define core = "'ROLES','APP_USERS','USER_ROLES','DISTRICTS','HEALTH_CENTRES','PATIENTS','SCREENINGS','RISK_ASSESSMENTS','DIAGNOSES','CARE_PLANS','FOLLOW_UPS','REFERRALS','ALERTS','IMPORT_BATCHES','STG_BRFSS_2015','BRFSS_RESPONDENTS','REJECTED_ROWS','AUDIT_LOG','SYSTEM_CONFIG','NOTIFICATIONS'"

begin
  if user <> 'NCD_CARE' then
    raise_application_error(-20001, 'connected as ' || user || ' - run this script as ncd_care');
  end if;
end;
/

column table_name format a22
column status     format a10
column result     format a6
column cols       format 999
column pk         format 99
column fk         format 99
column uq         format 99
column ck         format 99
column fk_idx     format 99

with core as (
  select column_value as table_name
    from table(sys.odcivarchar2list(&core))
),
per_table as (
  select c.table_name,
         case when t.table_name is not null then 'EXISTS' else 'MISSING' end as status,
         (select count(*) from user_tab_columns x where x.table_name = c.table_name) as cols,
         (select count(*) from user_constraints x where x.table_name = c.table_name and x.constraint_type = 'P') as pk,
         (select count(*) from user_constraints x where x.table_name = c.table_name and x.constraint_type = 'R') as fk,
         (select count(*) from user_constraints x where x.table_name = c.table_name and x.constraint_type = 'U') as uq,
         (select count(*) from user_constraints x where x.table_name = c.table_name and x.constraint_type = 'C'
                 and x.constraint_name like 'CK\_%' escape '\') as ck,
         (select count(*) from user_indexes x where x.table_name = c.table_name
                 and x.index_name like 'IX\_%' escape '\') as fk_idx
    from core c
    left join user_tables t on t.table_name = c.table_name
),
disabled as (
  select count(*) as n
    from user_constraints
   where table_name in (&core)
     and status <> 'ENABLED'
),
grid as (
  select 1 as sort_key, table_name, status, cols, pk, fk, uq, ck, fk_idx,
         cast(null as varchar2(6)) as result
    from per_table
  union all
  select 2, 'TOTAL',
         to_char(sum(case when status = 'EXISTS' then 1 else 0 end)) || ' of 20',
         sum(cols), sum(pk), sum(fk), sum(uq), sum(ck), sum(fk_idx),
         case when sum(case when status = 'EXISTS' then 1 else 0 end) = 20
                   and sum(cols) = 167 and sum(pk) = 19 and sum(fk) = 29
                   and sum(uq) = 7 and sum(ck) = 45 and sum(fk_idx) = 25
                   and max(n) = 0
              then 'PASS' else 'FAIL' end
    from per_table
   cross join disabled
)
select table_name, status, cols, pk, fk, uq, ck, fk_idx, result
  from grid
 order by sort_key, table_name;
