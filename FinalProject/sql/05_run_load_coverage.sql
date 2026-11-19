-- phase 4 part 2: run the coverage load and check it
set serveroutput on

begin
load_pkg.load_coverage;
commit;
end;
/

-- check: expected 43904 records and 195 countries
select count(*) as coverage_records, count(distinct country_id) as countries from coverage;

-- check: the load report, expected read 51232 = loaded 43904 + rejected 7328
select run_id, source_name, rows_read, rows_loaded, rows_rejected from load_report order by run_id;

-- check: the rejected rows by load and reason, expected 24 and 7328
select run_id, reason, count(*) as rejected from load_rejects group by run_id, reason order by run_id;

-- check: rwanda in 2025, expected 8 vaccines (dtp3 95, hepb3 95, hib3 95, ipv1 95, mcv1 93, pcv3 96, rcv1 93, rotac 98)
select v.code, cv.coverage_pct
from coverage cv
join countries c on c.country_id = cv.country_id
join vaccines v on v.vaccine_id = cv.vaccine_id
where c.iso3 = 'RWA' and cv.year = 2025
order by v.code;
