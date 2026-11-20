-- phase 5 part 2: the starting data, run as vaxgap
-- everything here is simulated for the system, the schedule is simplified from the standard who schedule

-- the vaccine schedule: age in days (42 = 6 weeks, 70 = 10 weeks, 98 = 14 weeks, 270 = 9 months)
-- a dose is due at the age, it cannot be given before the age, and it is overdue after the age plus 14 days
insert into vaccine_schedule (vaccine_id, dose_number, min_age_days, due_age_days, grace_days, min_interval_days)
select v.vaccine_id, d.dose_number, d.age_days, d.age_days, 14, d.min_interval
from vaccines v
join (
select 'DTP3' as code, 1 as dose_number, 42 as age_days, 0 as min_interval from dual union all
select 'DTP3' as code, 2 as dose_number, 70 as age_days, 28 as min_interval from dual union all
select 'DTP3' as code, 3 as dose_number, 98 as age_days, 28 as min_interval from dual union all
select 'HEPB3' as code, 1 as dose_number, 42 as age_days, 0 as min_interval from dual union all
select 'HEPB3' as code, 2 as dose_number, 70 as age_days, 28 as min_interval from dual union all
select 'HEPB3' as code, 3 as dose_number, 98 as age_days, 28 as min_interval from dual union all
select 'HIB3' as code, 1 as dose_number, 42 as age_days, 0 as min_interval from dual union all
select 'HIB3' as code, 2 as dose_number, 70 as age_days, 28 as min_interval from dual union all
select 'HIB3' as code, 3 as dose_number, 98 as age_days, 28 as min_interval from dual union all
select 'PCV3' as code, 1 as dose_number, 42 as age_days, 0 as min_interval from dual union all
select 'PCV3' as code, 2 as dose_number, 70 as age_days, 28 as min_interval from dual union all
select 'PCV3' as code, 3 as dose_number, 98 as age_days, 28 as min_interval from dual union all
select 'POL3' as code, 1 as dose_number, 42 as age_days, 0 as min_interval from dual union all
select 'POL3' as code, 2 as dose_number, 70 as age_days, 28 as min_interval from dual union all
select 'POL3' as code, 3 as dose_number, 98 as age_days, 28 as min_interval from dual union all
select 'IPV1' as code, 1 as dose_number, 98 as age_days, 0 as min_interval from dual union all
select 'ROTAC' as code, 1 as dose_number, 42 as age_days, 0 as min_interval from dual union all
select 'ROTAC' as code, 2 as dose_number, 70 as age_days, 28 as min_interval from dual union all
select 'MCV1' as code, 1 as dose_number, 270 as age_days, 0 as min_interval from dual union all
select 'RCV1' as code, 1 as dose_number, 270 as age_days, 0 as min_interval from dual
) d on d.code = v.code
where not exists (select 1 from vaccine_schedule s where s.vaccine_id = v.vaccine_id and s.dose_number = d.dose_number);

-- the limits of the system
insert into thresholds (code, value, description)
select t.code, t.value, t.description
from (
select 'TARGET_COVERAGE' as code, 95 as value, 'target coverage in percent, below it an alert is created' as description from dual union all
select 'BIG_DROP', 5, 'drop of coverage from one year to the next, in points, that creates an alert' from dual union all
select 'REMINDER_DAYS', 3, 'days before the due date when the parent gets a reminder' from dual
) t
where not exists (select 1 from thresholds x where x.code = t.code);

-- 5 simulated health centres in rwanda
insert into health_centres (name, district, country_id)
select h.name, h.district, c.country_id
from (
select 'Gasabo Health Centre' as name, 'Gasabo' as district from dual union all
select 'Kicukiro Health Centre', 'Kicukiro' from dual union all
select 'Nyarugenge Health Centre', 'Nyarugenge' from dual union all
select 'Musanze Health Centre', 'Musanze' from dual union all
select 'Huye Health Centre', 'Huye' from dual
) h
join countries c on c.iso3 = 'RWA'
where not exists (select 1 from health_centres x where x.name = h.name);

-- the accounts, all with the password Pass2026 saved as a sha256 hash
-- nurse_old is an inactive account, to show that an inactive account can do nothing
insert into app_users (username, full_name, password_hash, role, is_active, centre_id)
select u.username, u.full_name, lower(rawtohex(standard_hash('Pass2026', 'SHA256'))), u.role, u.is_active,
(select centre_id from health_centres where name = u.centre_name)
from (
select 'admin1' as username, 'Aline Uwase' as full_name, 'ADMIN' as role, 'Y' as is_active, null as centre_name from dual union all
select 'officer1', 'Eric Mugabo', 'OFFICER', 'Y', null from dual union all
select 'nurse1', 'Claudine Mukamana', 'NURSE', 'Y', 'Gasabo Health Centre' from dual union all
select 'nurse2', 'Jean Bosco Habimana', 'NURSE', 'Y', 'Kicukiro Health Centre' from dual union all
select 'nurse_old', 'Pacifique Niyonzima', 'NURSE', 'N', 'Gasabo Health Centre' from dual union all
select 'parent1', 'Immaculee Uwimana', 'PARENT', 'Y', null from dual union all
select 'parent2', 'Emmanuel Nsengiyumva', 'PARENT', 'Y', null from dual
) u
where not exists (select 1 from app_users x where x.username = u.username);

-- the two parents get a guardian profile
insert into guardians (user_id, phone)
select u.user_id, case u.username when 'parent1' then '0788000001' else '0788000002' end
from app_users u
where u.role = 'PARENT'
and not exists (select 1 from guardians g where g.user_id = u.user_id);

commit;

-- check: expected 20 schedule rows, 3 thresholds, 5 centres, 7 users, 2 guardians
select (select count(*) from vaccine_schedule) as schedule_rows,
(select count(*) from thresholds) as thresholds,
(select count(*) from health_centres) as centres,
(select count(*) from app_users) as users,
(select count(*) from guardians) as guardians
from dual;

-- check: the doses of each vaccine, expected dtp3 3, hepb3 3, hib3 3, ipv1 1, mcv1 1, pcv3 3, pol3 3, rcv1 1, rotac 2
select v.code, count(*) as doses
from vaccine_schedule s join vaccines v on v.vaccine_id = s.vaccine_id
group by v.code order by v.code;

-- check: the accounts by role, expected admin 1, nurse 2 active and 1 inactive, officer 1, parent 2
select role, is_active, count(*) as total from app_users group by role, is_active order by role, is_active;
