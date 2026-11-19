-- phase 3 part 1: the real data tables

-- drop old versions so the script can be run again
begin
for t in (select table_name from user_tables where table_name in ('LOAD_REJECTS', 'LOAD_REPORT', 'COVERAGE', 'COUNTRY_STATS', 'VACCINES', 'COUNTRIES')) loop
execute immediate 'drop table ' || t.table_name || ' cascade constraints';
end loop;
end;
/

-- the countries
create table countries (
country_id number generated always as identity,
iso3 varchar2(3) not null,
name varchar2(100) not null,
constraint pk_countries primary key (country_id),
constraint uq_countries_iso3 unique (iso3)
);

-- the vaccines
create table vaccines (
vaccine_id number generated always as identity,
code varchar2(10) not null,
name varchar2(100) not null,
constraint pk_vaccines primary key (vaccine_id),
constraint uq_vaccines_code unique (code)
);

-- the coverage of each vaccine, for each country and year
create table coverage (
coverage_id number generated always as identity,
country_id number not null,
vaccine_id number not null,
year number(4) not null,
coverage_pct number(5,2) not null,
constraint pk_coverage primary key (coverage_id),
constraint fk_coverage_country foreign key (country_id) references countries (country_id),
constraint fk_coverage_vaccine foreign key (vaccine_id) references vaccines (vaccine_id),
constraint uq_coverage unique (country_id, vaccine_id, year),
constraint ck_coverage_year check (year between 1980 and 2100),
constraint ck_coverage_pct check (coverage_pct between 0 and 100)
);

-- population and birth rate of each country and year (world bank)
create table country_stats (
country_id number not null,
year number(4) not null,
population number(12),
birth_rate number(7,3),
constraint pk_country_stats primary key (country_id, year),
constraint fk_stats_country foreign key (country_id) references countries (country_id),
constraint ck_stats_population check (population >= 0),
constraint ck_stats_birth_rate check (birth_rate >= 0)
);

-- one row for each load, with the counts
create table load_report (
run_id number generated always as identity,
source_name varchar2(50) not null,
rows_read number,
rows_loaded number,
rows_rejected number,
run_by varchar2(30) default user,
run_at timestamp default systimestamp,
constraint pk_load_report primary key (run_id)
);

-- every rejected row, kept with the reason
create table load_rejects (
reject_id number generated always as identity,
run_id number not null,
source_name varchar2(50) not null,
source_row varchar2(4000),
reason varchar2(200) not null,
rejected_at timestamp default systimestamp,
constraint pk_load_rejects primary key (reject_id),
constraint fk_rejects_run foreign key (run_id) references load_report (run_id)
);

-- check: the 6 tables
select table_name from user_tables
where table_name in ('COUNTRIES', 'VACCINES', 'COVERAGE', 'COUNTRY_STATS', 'LOAD_REPORT', 'LOAD_REJECTS')
order by table_name;

-- check: the named constraints (P = primary key, R = foreign key, U = unique, C = check)
select table_name, constraint_type, constraint_name from user_constraints
where table_name in ('COUNTRIES', 'VACCINES', 'COVERAGE', 'COUNTRY_STATS', 'LOAD_REPORT', 'LOAD_REJECTS')
and constraint_name not like 'SYS%'
order by table_name, constraint_type;