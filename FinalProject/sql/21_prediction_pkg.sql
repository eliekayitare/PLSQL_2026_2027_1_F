-- phase 13: saving the predictions and the alerts, only an officer or the admin can do it, run as vaxgap

create or replace package prediction_pkg as
-- save or replace one prediction of one country for one method
procedure save_prediction (p_country_id number, p_vaccine_id number, p_year number, p_method varchar2, p_pct number, p_mae number, p_best char);
-- an alert for each country where the best prediction is under the target and lower than the last real value
function create_predicted_alerts (p_year number, p_vaccine_code varchar2 default 'DTP3') return number;
end prediction_pkg;
/

create or replace package body prediction_pkg as

c_err_bad_value constant number := -20415;

procedure save_prediction (p_country_id number, p_vaccine_id number, p_year number, p_method varchar2, p_pct number, p_mae number, p_best char) is
begin
security_pkg.require_role('OFFICER,ADMIN');
if p_pct is null or p_pct < 0 or p_pct > 100 then
raise_application_error(c_err_bad_value, 'a predicted coverage must be between 0 and 100');
end if;
-- a new prediction replaces the old one of the same country, vaccine, year and method
merge into predictions p
using (select p_country_id as country_id, p_vaccine_id as vaccine_id, p_year as target_year, p_method as method from dual) s
on (p.country_id = s.country_id and p.vaccine_id = s.vaccine_id and p.target_year = s.target_year and p.method = s.method)
when matched then update set p.predicted_pct = p_pct, p.error_mae = p_mae, p.is_best = p_best, p.created_at = systimestamp
when not matched then insert (country_id, vaccine_id, target_year, method, predicted_pct, error_mae, is_best)
values (p_country_id, p_vaccine_id, p_year, p_method, p_pct, p_mae, p_best);
end save_prediction;

function create_predicted_alerts (p_year number, p_vaccine_code varchar2 default 'DTP3') return number is
v_target number;
v_created number;
begin
security_pkg.require_role('OFFICER,ADMIN');
select value into v_target from thresholds where code = 'TARGET_COVERAGE';
insert into alerts (alert_type, country_id, vaccine_id, message)
select 'PREDICTED_LOW', p.country_id, p.vaccine_id,
'predicted low: ' || v.code || ' in ' || c.name || ' will be ' || p.predicted_pct || '% in ' || p.target_year || ', last real value ' || cv.coverage_pct || '%, target is ' || v_target || '%'
from predictions p
join countries c on c.country_id = p.country_id
join vaccines v on v.vaccine_id = p.vaccine_id and v.code = p_vaccine_code
join coverage cv on cv.country_id = p.country_id and cv.vaccine_id = p.vaccine_id and cv.year = p.target_year - 1
where p.target_year = p_year and p.is_best = 'Y'
and p.predicted_pct < v_target and p.predicted_pct < cv.coverage_pct
and not exists (select 1 from alerts a
where a.alert_type = 'PREDICTED_LOW' and a.country_id = p.country_id and a.vaccine_id = p.vaccine_id and a.status = 'OPEN');
v_created := sql%rowcount;
return v_created;
end create_predicted_alerts;

end prediction_pkg;
/
show errors
