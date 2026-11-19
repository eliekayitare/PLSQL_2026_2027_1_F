-- phase 4 part 1: loading package, vaccines and countries
set serveroutput on

create or replace package load_pkg as
-- the 9 vaccines, taken from the 9 vaccine columns of the vaccination file
procedure load_vaccines;
-- the countries, regions are rejected with the reason
procedure load_countries;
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

end load_pkg;
/
show errors

-- run it, the caller decides to commit
begin
load_pkg.load_vaccines;
load_pkg.load_countries;
commit;
end;
/

-- check
select count(*) as vaccines from vaccines;
select count(*) as countries from countries;
select run_id, source_name, rows_read, rows_loaded, rows_rejected from load_report order by run_id;
select reason, count(*) as rejected from load_rejects group by reason;
select iso3, name from countries where iso3 = 'RWA';