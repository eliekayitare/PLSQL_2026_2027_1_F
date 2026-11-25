-- phase 17: the alert for a big drop of coverage, run as vaxgap

create or replace package coverage_pkg as
-- an alert for each country whose coverage fell by the BIG_DROP threshold or more compared with the year before
-- returns the number of new alerts, only an officer or the admin can run it
function check_drops (p_year number, p_vaccine_code varchar2 default 'DTP3') return number;
end coverage_pkg;
/

create or replace package body coverage_pkg as

c_err_bad_year constant number := -20417;

function check_drops (p_year number, p_vaccine_code varchar2 default 'DTP3') return number is
v_drop number;
v_created number;
begin
security_pkg.require_role('OFFICER,ADMIN');
if p_year is null or p_year < 1982 or p_year > 2100 then
raise_application_error(c_err_bad_year, 'the year must be between 1982 and 2100');
end if;
-- the size of the fall that is called big, the admin can change it
select value into v_drop from thresholds where code = 'BIG_DROP';
insert into alerts (alert_type, country_id, vaccine_id, message)
select 'COVERAGE_DROP', cur.country_id, cur.vaccine_id,
'coverage drop: ' || v.code || ' in ' || c.name || ' fell from ' || prev.coverage_pct || '% in ' || prev.year
|| ' to ' || cur.coverage_pct || '% in ' || cur.year || ' (' || (prev.coverage_pct - cur.coverage_pct) || ' points)'
from coverage cur
join coverage prev on prev.country_id = cur.country_id and prev.vaccine_id = cur.vaccine_id and prev.year = cur.year - 1
join vaccines v on v.vaccine_id = cur.vaccine_id and v.code = upper(p_vaccine_code)
join countries c on c.country_id = cur.country_id
where cur.year = p_year and prev.coverage_pct - cur.coverage_pct >= v_drop
and not exists (select 1 from alerts a
where a.alert_type = 'COVERAGE_DROP' and a.country_id = cur.country_id and a.vaccine_id = cur.vaccine_id
and a.message like '% in ' || cur.year || ' (%');
v_created := sql%rowcount;
return v_created;
end check_drops;

end coverage_pkg;
/
show errors
