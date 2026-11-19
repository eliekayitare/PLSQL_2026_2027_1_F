-- phase 4: loading package, definition only (run it as vaxgap, it does not load anything)
-- parts so far: vaccines, countries, coverage, country statistics

-- the vaccination staging table with one row for each country, year and vaccine
-- the empty values drop out here, so every row is a real coverage record
create or replace view vaccination_records_v as
select entity, code, year, vaccine, value_text
from ext_vaccination
unpivot (value_text for vaccine in (hepb3 as 'HEPB3', hib3 as 'HIB3', ipv1 as 'IPV1', mcv1 as 'MCV1', pcv3 as 'PCV3', pol3 as 'POL3', rcv1 as 'RCV1', rotac as 'ROTAC', dtp3 as 'DTP3'));

-- world bank population with one row for each country and year, the empty values drop out
create or replace view population_records_v as
select country_code as code, yr, value_text
from ext_population
unpivot (value_text for yr in (y1960 as 1960, y1961 as 1961, y1962 as 1962, y1963 as 1963, y1964 as 1964, y1965 as 1965, y1966 as 1966, y1967 as 1967, y1968 as 1968, y1969 as 1969, y1970 as 1970, y1971 as 1971, y1972 as 1972, y1973 as 1973, y1974 as 1974, y1975 as 1975, y1976 as 1976, y1977 as 1977, y1978 as 1978, y1979 as 1979, y1980 as 1980, y1981 as 1981, y1982 as 1982, y1983 as 1983, y1984 as 1984, y1985 as 1985, y1986 as 1986, y1987 as 1987, y1988 as 1988, y1989 as 1989, y1990 as 1990, y1991 as 1991, y1992 as 1992, y1993 as 1993, y1994 as 1994, y1995 as 1995, y1996 as 1996, y1997 as 1997, y1998 as 1998, y1999 as 1999, y2000 as 2000, y2001 as 2001, y2002 as 2002, y2003 as 2003, y2004 as 2004, y2005 as 2005, y2006 as 2006, y2007 as 2007, y2008 as 2008, y2009 as 2009, y2010 as 2010, y2011 as 2011, y2012 as 2012, y2013 as 2013, y2014 as 2014, y2015 as 2015, y2016 as 2016, y2017 as 2017, y2018 as 2018, y2019 as 2019, y2020 as 2020, y2021 as 2021, y2022 as 2022, y2023 as 2023, y2024 as 2024, y2025 as 2025));

-- world bank birth rate with one row for each country and year, the empty values drop out
create or replace view birthrate_records_v as
select country_code as code, yr, value_text
from ext_birthrate
unpivot (value_text for yr in (y1960 as 1960, y1961 as 1961, y1962 as 1962, y1963 as 1963, y1964 as 1964, y1965 as 1965, y1966 as 1966, y1967 as 1967, y1968 as 1968, y1969 as 1969, y1970 as 1970, y1971 as 1971, y1972 as 1972, y1973 as 1973, y1974 as 1974, y1975 as 1975, y1976 as 1976, y1977 as 1977, y1978 as 1978, y1979 as 1979, y1980 as 1980, y1981 as 1981, y1982 as 1982, y1983 as 1983, y1984 as 1984, y1985 as 1985, y1986 as 1986, y1987 as 1987, y1988 as 1988, y1989 as 1989, y1990 as 1990, y1991 as 1991, y1992 as 1992, y1993 as 1993, y1994 as 1994, y1995 as 1995, y1996 as 1996, y1997 as 1997, y1998 as 1998, y1999 as 1999, y2000 as 2000, y2001 as 2001, y2002 as 2002, y2003 as 2003, y2004 as 2004, y2005 as 2005, y2006 as 2006, y2007 as 2007, y2008 as 2008, y2009 as 2009, y2010 as 2010, y2011 as 2011, y2012 as 2012, y2013 as 2013, y2014 as 2014, y2015 as 2015, y2016 as 2016, y2017 as 2017, y2018 as 2018, y2019 as 2019, y2020 as 2020, y2021 as 2021, y2022 as 2022, y2023 as 2023, y2024 as 2024, y2025 as 2025));

create or replace package load_pkg as
-- the 9 vaccines, taken from the 9 vaccine columns of the vaccination file
procedure load_vaccines;
-- the countries, regions are rejected with the reason
procedure load_countries;
-- the coverage records, one for each country, year and vaccine
procedure load_coverage;
-- population and birth rate of each country and year (world bank)
procedure load_stats;
end load_pkg;
/

create or replace package body load_pkg as

-- raised when the staging table has no rows
e_staging_empty exception;

-- private: open a row in the load report and give back its id
function start_run (p_source varchar2) return number is
v_run number;
begin
insert into load_report (source_name) values (p_source) returning run_id into v_run;
return v_run;
end start_run;

-- private: write the counts of the load
procedure finish_run (p_run number, p_read number, p_loaded number, p_rejected number) is
begin
update load_report
set rows_read = p_read, rows_loaded = p_loaded, rows_rejected = p_rejected
where run_id = p_run;
end finish_run;

-- private: keep a rejected row with its reason
procedure reject_row (p_run number, p_source varchar2, p_row varchar2, p_reason varchar2) is
begin
insert into load_rejects (run_id, source_name, source_row, reason)
values (p_run, p_source, p_row, p_reason);
end reject_row;

procedure load_vaccines is
type t_text is table of varchar2(100);
v_all_codes t_text := t_text('DTP3', 'MCV1', 'POL3', 'HEPB3', 'HIB3', 'RCV1', 'PCV3', 'ROTAC', 'IPV1');
v_all_names t_text := t_text('Diphtheria, tetanus and pertussis (3rd dose)', 'Measles (1st dose)', 'Polio (3rd dose, historical)', 'Hepatitis B (3rd dose)', 'Haemophilus influenzae type b (3rd dose)', 'Rubella (1st dose)', 'Pneumococcal (3rd dose)', 'Rotavirus (last dose)', 'Inactivated polio (1st dose)');
v_codes t_text := t_text();
v_names t_text := t_text();
v_run number;
v_count number;
begin
v_run := start_run('VACCINES');
-- keep only the vaccines that are not loaded yet
for i in 1 .. v_all_codes.count loop
select count(*) into v_count from vaccines where code = v_all_codes(i);
if v_count = 0 then
v_codes.extend;
v_names.extend;
v_codes(v_codes.count) := v_all_codes(i);
v_names(v_names.count) := v_all_names(i);
end if;
end loop;
-- insert them all in one go
if v_codes.count > 0 then
forall i in 1 .. v_codes.count
insert into vaccines (code, name) values (v_codes(i), v_names(i));
end if;
finish_run(v_run, v_all_codes.count, v_codes.count, 0);
dbms_output.put_line('vaccines loaded: ' || v_codes.count);
end load_vaccines;

procedure load_countries is
type t_iso is table of varchar2(3);
type t_name is table of varchar2(100);
v_iso t_iso;
v_name t_name;
v_run number;
v_read number;
v_regions number := 0;
begin
select count(*) into v_read from (select distinct entity, code from ext_vaccination);
if v_read = 0 then
raise e_staging_empty;
end if;
v_run := start_run('COUNTRIES');
-- the real countries that are not loaded yet
select distinct code, entity
bulk collect into v_iso, v_name
from ext_vaccination
where code is not null and code not like 'OWID%' and code not like 'WHO%'
and code not in (select iso3 from countries);
if v_iso.count > 0 then
forall i in 1 .. v_iso.count
insert into countries (iso3, name) values (v_iso(i), v_name(i));
end if;
-- the regions and income groups are rejected and kept
for r in (select distinct entity, code from ext_vaccination
where code is null or code like 'OWID%' or code like 'WHO%') loop
reject_row(v_run, 'EXT_VACCINATION', r.entity || ',' || r.code, 'region or income group, not a country');
v_regions := v_regions + 1;
end loop;
finish_run(v_run, v_read, v_iso.count, v_regions);
dbms_output.put_line('countries loaded: ' || v_iso.count || ', regions rejected: ' || v_regions);
exception
when e_staging_empty then
raise_application_error(-20201, 'the staging table EXT_VACCINATION is empty');
end load_countries;

procedure load_coverage is
type t_num is table of number;
v_cid t_num;
v_vid t_num;
v_year t_num;
v_pct t_num;
v_run number;
v_read number;
v_loaded number := 0;
v_rejected number := 0;
-- the clean records: a real country, a number from 0 to 100, not loaded yet
cursor c_clean is
select c.country_id, vc.vaccine_id, s.yr, s.pct
from (select code, vaccine,
to_number(year default null on conversion error) as yr,
to_number(value_text default null on conversion error) as pct
from vaccination_records_v) s
join countries c on c.iso3 = s.code
join vaccines vc on vc.code = s.vaccine
where s.pct between 0 and 100
and s.yr between 1980 and 2100
and not exists (select 1 from coverage x
where x.country_id = c.country_id and x.vaccine_id = vc.vaccine_id and x.year = s.yr);
begin
select count(*) into v_read from vaccination_records_v;
if v_read = 0 then
raise e_staging_empty;
end if;
v_run := start_run('COVERAGE');
-- rejected: the records of regions and income groups
insert into load_rejects (run_id, source_name, source_row, reason)
select v_run, 'EXT_VACCINATION', entity || ',' || code || ',' || year || ',' || vaccine || ',' || value_text,
'region or income group, not a country'
from vaccination_records_v
where code is null or code like 'OWID%' or code like 'WHO%';
v_rejected := sql%rowcount;
-- rejected: country records with a value that is not a number or not from 0 to 100
insert into load_rejects (run_id, source_name, source_row, reason)
select v_run, 'EXT_VACCINATION', entity || ',' || code || ',' || year || ',' || vaccine || ',' || value_text,
case when to_number(value_text default null on conversion error) is null
then 'value is not a number' else 'value outside 0 to 100' end
from vaccination_records_v
where code is not null and code not like 'OWID%' and code not like 'WHO%'
and (to_number(value_text default null on conversion error) is null
or to_number(value_text default null on conversion error) not between 0 and 100);
v_rejected := v_rejected + sql%rowcount;
-- load the clean records, 5000 at a time
open c_clean;
loop
fetch c_clean bulk collect into v_cid, v_vid, v_year, v_pct limit 5000;
exit when v_cid.count = 0;
forall i in 1 .. v_cid.count
insert into coverage (country_id, vaccine_id, year, coverage_pct)
values (v_cid(i), v_vid(i), v_year(i), v_pct(i));
v_loaded := v_loaded + v_cid.count;
end loop;
close c_clean;
finish_run(v_run, v_read, v_loaded, v_rejected);
dbms_output.put_line('coverage records loaded: ' || v_loaded || ', rejected: ' || v_rejected);
exception
when e_staging_empty then
raise_application_error(-20201, 'the staging table EXT_VACCINATION is empty');
end load_coverage;

procedure load_stats is
type t_num is table of number;
v_cid t_num;
v_year t_num;
v_population t_num;
v_birth t_num;
v_run number;
v_read number;
v_loaded number := 0;
v_rejected number := 0;
-- the clean rows: a country of my database, a number that is not negative, not loaded yet
cursor c_stats is
with p as (select code, yr, to_number(value_text default null on conversion error) as val from population_records_v),
b as (select code, yr, to_number(value_text default null on conversion error) as val from birthrate_records_v),
pv as (select code, yr, val from p where val >= 0),
bv as (select code, yr, val from b where val >= 0),
k as (select code, yr from pv union select code, yr from bv)
select c.country_id, k.yr, pv.val as population_value, bv.val as birth_value
from k
join countries c on c.iso3 = k.code
left join pv on pv.code = k.code and pv.yr = k.yr
left join bv on bv.code = k.code and bv.yr = k.yr
where not exists (select 1 from country_stats x where x.country_id = c.country_id and x.year = k.yr);
begin
select (select count(*) from population_records_v) + (select count(*) from birthrate_records_v)
into v_read from dual;
if v_read = 0 then
raise e_staging_empty;
end if;
v_run := start_run('COUNTRY_STATS');
-- rejected: rows of regions and of countries that are not in my database
insert into load_rejects (run_id, source_name, source_row, reason)
select v_run, 'EXT_POPULATION', code || ',' || yr || ',' || value_text, 'country not in the vaccination data (region or other)'
from population_records_v
where code not in (select iso3 from countries);
v_rejected := sql%rowcount;
insert into load_rejects (run_id, source_name, source_row, reason)
select v_run, 'EXT_BIRTHRATE', code || ',' || yr || ',' || value_text, 'country not in the vaccination data (region or other)'
from birthrate_records_v
where code not in (select iso3 from countries);
v_rejected := v_rejected + sql%rowcount;
-- rejected: values that are not numbers or are negative
insert into load_rejects (run_id, source_name, source_row, reason)
select v_run, 'EXT_POPULATION', code || ',' || yr || ',' || value_text,
case when to_number(value_text default null on conversion error) is null
then 'value is not a number' else 'negative value' end
from population_records_v
where code in (select iso3 from countries)
and (to_number(value_text default null on conversion error) is null
or to_number(value_text default null on conversion error) < 0);
v_rejected := v_rejected + sql%rowcount;
insert into load_rejects (run_id, source_name, source_row, reason)
select v_run, 'EXT_BIRTHRATE', code || ',' || yr || ',' || value_text,
case when to_number(value_text default null on conversion error) is null
then 'value is not a number' else 'negative value' end
from birthrate_records_v
where code in (select iso3 from countries)
and (to_number(value_text default null on conversion error) is null
or to_number(value_text default null on conversion error) < 0);
v_rejected := v_rejected + sql%rowcount;
-- load the clean rows, 5000 at a time
open c_stats;
loop
fetch c_stats bulk collect into v_cid, v_year, v_population, v_birth limit 5000;
exit when v_cid.count = 0;
forall i in 1 .. v_cid.count
insert into country_stats (country_id, year, population, birth_rate)
values (v_cid(i), v_year(i), v_population(i), v_birth(i));
-- count the values that were loaded
for i in 1 .. v_cid.count loop
if v_population(i) is not null then
v_loaded := v_loaded + 1;
end if;
if v_birth(i) is not null then
v_loaded := v_loaded + 1;
end if;
end loop;
end loop;
close c_stats;
finish_run(v_run, v_read, v_loaded, v_rejected);
dbms_output.put_line('statistics values loaded: ' || v_loaded || ', rejected: ' || v_rejected);
exception
when e_staging_empty then
raise_application_error(-20201, 'the staging tables EXT_POPULATION and EXT_BIRTHRATE are empty');
end load_stats;

end load_pkg;
/
show errors
