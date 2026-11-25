-- phase 15: one more view for the ask your system part, the predictions of the best method, run as vaxgap

create or replace view v_predictions as
select c.name as country, v.code as vaccine, p.target_year, p.method, p.predicted_pct
from predictions p
join countries c on c.country_id = p.country_id
join vaccines v on v.vaccine_id = p.vaccine_id
where p.is_best = 'Y';

-- check: the predictions of the best method
select count(*) as total from v_predictions;
