-- 03_seed_reference.sql
-- run as owner. loads the small fixed reference data the system needs before anything else:
-- the three roles and the three rule values (thresholds) the logic reads.

-- the three roles a user can have.
insert into app_role (role_id, role_name) values (1, 'RESIDENT');
insert into app_role (role_id, role_name) values (2, 'OFFICER');
insert into app_role (role_id, role_name) values (3, 'ADMIN');

-- the tunable rule values. an admin can change these later from the website.
insert into threshold (threshold_code, threshold_value, description)
values ('PM25_DAILY_LIMIT', 60, 'India national 24 hour PM2.5 limit in ug/m3');
insert into threshold (threshold_code, threshold_value, description)
values ('MAX_SUBSCRIPTIONS', 5, 'Maximum stations a resident can follow');
insert into threshold (threshold_code, threshold_value, description)
values ('OFFLINE_DAYS', 7, 'Days without a reading before a station is marked offline');

commit;


-- select count(*) from THRESHOLD;