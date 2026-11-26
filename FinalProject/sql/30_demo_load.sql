-- demo of the data load: run each part one at a time and explain it

-- part 1: the raw file as it came, before any cleaning (external table, read straight from the csv)
select count(*) as raw_rows from ext_vaccination;

-- part 2: the problems inside the raw data
-- empty values (nulls)
select count(*) as rows_with_empty_dtp3 from ext_vaccination where dtp3 is null;
-- regions and income groups that are not countries
select entity, code from ext_vaccination where code is null or code like 'OWID%' group by entity, code order by entity fetch first 8 rows only;
-- a few raw rows as they are
select entity, code, year, dtp3, mcv1, rotac from ext_vaccination where entity in ('Rwanda', 'World') and year in ('2024', '2025') order by entity, year;

-- part 3: remove the coverage of rwanda so there is something to load, then run the load
delete from coverage where country_id = (select country_id from countries where iso3 = 'RWA');

set serveroutput on
begin
load_pkg.load_coverage;
end;
/

-- part 4: the load report (read = loaded + rejected)
select run_id, source_name, rows_read, rows_loaded, rows_rejected from load_report order by run_id;

-- part 5: the rejected rows kept with the reason
select reason, count(*) as rejected from load_rejects where run_id = (select max(run_id) from load_report) group by reason;
select source_row, reason from load_rejects where run_id = (select max(run_id) from load_report) fetch first 5 rows only;

-- part 6: rwanda is back, and the trigger raised alerts for the vaccines under the 95 target
select v.code, cv.coverage_pct from coverage cv join vaccines v on v.vaccine_id = cv.vaccine_id where cv.country_id = (select country_id from countries where iso3 = 'RWA') and cv.year = 2025 order by v.code;
select alert_type, vaccine_id, message from alerts where country_id = (select country_id from countries where iso3 = 'RWA') order by alert_id desc fetch first 5 rows only;

-- part 7: undo the demo, so the database stays as it was
rollback;
select count(*) as coverage_records from coverage;