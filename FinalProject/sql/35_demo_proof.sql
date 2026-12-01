-- demo proof: run each part one at a time as vaxgap and explain it
column table_name format a20
column source_name format a18
column reason format a42
column trigger_name format a26
column triggering_event format a20
column message format a75
column name format a12
column method format a10

-- part 1 (design): every table with its primary keys, foreign keys, check constraints and unique keys
select table_name,
count(case when constraint_type = 'P' then 1 end) as pk,
count(case when constraint_type = 'R' then 1 end) as fk,
count(case when constraint_type = 'C' then 1 end) as ck,
count(case when constraint_type = 'U' then 1 end) as uq
from user_constraints
where generated = 'USER NAME'
group by table_name
order by table_name;

-- part 2 (load): all the reasons for which rows were rejected, with how many
select source_name, reason, count(*) as rejected
from load_rejects
group by source_name, reason
order by source_name, reason;

-- part 3 (triggers): the list of all the triggers
select trigger_name, triggering_event, table_name from user_triggers order by trigger_name;

-- part 4 (prediction): both methods for Rwanda DTP3, the best one is marked
select c.name, p.target_year, p.method, p.predicted_pct, p.error_mae, p.is_best
from predictions p
join countries c on c.country_id = p.country_id
join vaccines v on v.vaccine_id = p.vaccine_id
where c.iso3 = 'RWA' and v.code = 'DTP3'
order by p.method;

-- part 5 (prediction used): the system turns a low prediction into an alert for the officer
select alert_type, count(*) as alerts from alerts group by alert_type order by alert_type;
select message from alerts where alert_type = 'PREDICTED_LOW' fetch first 3 rows only;