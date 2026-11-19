-- phase 1: staging tables, run as vaxgap
-- the three raw csv files are read as they are, nothing is cleaned here
-- files in C:\vaxgap_data: vaccination.csv, population.csv, birthrate.csv

-- drop the old versions so the script can be run again
begin
for t in (select table_name from user_tables where table_name in ('EXT_VACCINATION', 'EXT_POPULATION', 'EXT_BIRTHRATE')) loop
execute immediate 'drop table ' || t.table_name;
end loop;
end;
/

-- staging table 1: vaccination coverage (who and unicef, from our world in data)
-- every column is text on purpose, and 30 characters because the region rows have long decimals
create table ext_vaccination (
entity varchar2(100),
code varchar2(20),
year varchar2(10),
hepb3 varchar2(30),
hib3 varchar2(30),
ipv1 varchar2(30),
mcv1 varchar2(30),
pcv3 varchar2(30),
pol3 varchar2(30),
rcv1 varchar2(30),
rotac varchar2(30),
dtp3 varchar2(30)
)
organization external (
type oracle_loader
default directory vax_dir
access parameters (
records delimited by 0x'0A' skip 1
badfile vax_dir:'ext_vaccination.bad'
logfile vax_dir:'ext_vaccination.log'
fields terminated by ',' optionally enclosed by '"'
missing field values are null
)
location ('vaccination.csv')
)
reject limit unlimited;

-- staging tables 2 and 3: world bank population and birth rate, one column for each year
declare
procedure make_table (p_table varchar2, p_file varchar2) is
v_cols varchar2(4000);
begin
-- the 66 year columns, 1960 to 2025
for y in 1960 .. 2025 loop
v_cols := v_cols || ', y' || y || ' varchar2(30)';
end loop;
execute immediate 'create table ' || p_table || ' (country_name varchar2(100), country_code varchar2(20), indicator_name varchar2(100), indicator_code varchar2(30)' || v_cols || ') organization external (type oracle_loader default directory vax_dir access parameters (records delimited by 0x''0D0A'' skip 5 badfile vax_dir:''' || p_table || '.bad'' logfile vax_dir:''' || p_table || '.log'' fields terminated by '','' optionally enclosed by ''"'' missing field values are null) location (''' || p_file || ''')) reject limit unlimited';
end;
begin
make_table('ext_population', 'population.csv');
make_table('ext_birthrate', 'birthrate.csv');
end;
/

-- check: expected 9473, 266, 266
select count(*) as vaccination_rows from ext_vaccination;
select count(*) as population_rows from ext_population;
select count(*) as birthrate_rows from ext_birthrate;

-- check: rwanda in all three
select entity, year, dtp3, mcv1 from ext_vaccination where entity = 'Rwanda' and year = '2025';
select country_name, y2000, y2024 from ext_population where country_code = 'RWA';
select country_name, y2000, y2024 from ext_birthrate where country_code = 'RWA';
