set verify off

define csv_file = 'diabetes_binary_health_indicators_BRFSS2015.csv'

begin
  if user <> 'NCD_CARE' then
    raise_application_error(-20001, 'connected as ' || user || ' - run this script as ncd_care');
  end if;
end;
/

declare
  type t_list is table of varchar2(30);
  l_tables t_list := t_list('ext_brfss_2015', 'stg_brfss_2015', 'import_batches');
begin
  for i in 1 .. l_tables.count loop
    begin
      execute immediate 'drop table ' || l_tables(i) || ' purge';
    exception
      when others then
        if sqlcode != -942 then raise; end if;  
    end;
  end loop;
end;
/

create table import_batches (
  batch_id       number generated always as identity primary key,
  file_name      varchar2(200) not null,
  started_at     timestamp     default systimestamp not null,
  finished_at    timestamp,
  rows_read      number        default 0 not null,
  rows_loaded    number        default 0 not null,
  rows_rejected  number        default 0 not null,
  status         varchar2(10)  default 'Running' not null,
  constraint ck_batch_status check (status in ('Running', 'Success', 'Failed')),
  constraint ck_batch_rows   check (rows_loaded + rows_rejected <= rows_read)
);

comment on table import_batches is 'one row per csv load: file, time, row counts and status';

create table stg_brfss_2015 (
  batch_id               number not null,
  row_num                number,
  diabetes_binary        varchar2(20),
  highbp                 varchar2(20),
  highchol               varchar2(20),
  cholcheck              varchar2(20),
  bmi                    varchar2(20),
  smoker                 varchar2(20),
  stroke                 varchar2(20),
  heartdiseaseorattack   varchar2(20),
  physactivity           varchar2(20),
  fruits                 varchar2(20),
  veggies                varchar2(20),
  hvyalcoholconsump      varchar2(20),
  anyhealthcare          varchar2(20),
  nodocbccost            varchar2(20),
  genhlth                varchar2(20),
  menthlth               varchar2(20),
  physhlth               varchar2(20),
  diffwalk               varchar2(20),
  sex                    varchar2(20),
  age                    varchar2(20),
  education              varchar2(20),
  income                 varchar2(20),
  constraint fk_stg_batch foreign key (batch_id) references import_batches (batch_id)
);

comment on table stg_brfss_2015 is 'raw brfss 2015 rows loaded as text, before any cleaning';

create table ext_brfss_2015 (
  diabetes_binary        varchar2(20),
  highbp                 varchar2(20),
  highchol               varchar2(20),
  cholcheck              varchar2(20),
  bmi                    varchar2(20),
  smoker                 varchar2(20),
  stroke                 varchar2(20),
  heartdiseaseorattack   varchar2(20),
  physactivity           varchar2(20),
  fruits                 varchar2(20),
  veggies                varchar2(20),
  hvyalcoholconsump      varchar2(20),
  anyhealthcare          varchar2(20),
  nodocbccost            varchar2(20),
  genhlth                varchar2(20),
  menthlth               varchar2(20),
  physhlth               varchar2(20),
  diffwalk               varchar2(20),
  sex                    varchar2(20),
  age                    varchar2(20),
  education              varchar2(20),
  income                 varchar2(20)
)
organization external (
  type oracle_loader
  default directory ncd_csv_dir
  access parameters (
    records delimited by detected newline
    skip 1
    nobadfile nologfile nodiscardfile
    fields terminated by ','
    missing field values are null
  )
  location ('&csv_file')
)
reject limit unlimited;

select table_name from user_tables order by table_name;

select count(*) as stg_columns from user_tab_columns where table_name = 'STG_BRFSS_2015';

select count(*) as csv_rows from ext_brfss_2015;
