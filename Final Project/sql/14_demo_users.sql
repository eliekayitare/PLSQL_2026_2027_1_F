-- 14_demo_users.sql
-- run as owner. creates the six demo logins (one admin, two officers, three residents).
-- passwords are hashed through pkg_auth, never stored in plain text. all share AUCA2026.
insert into app_user (full_name, email, password_hash, role_id)
values ('Demo Admin', 'admin@aq.demo',
        pkg_auth.hash_password('admin@aq.demo', 'AUCA2026'),
        (select role_id from app_role where role_name = 'ADMIN'));

insert into app_user (full_name, email, password_hash, role_id)
values ('Officer One', 'officer1@aq.demo',
        pkg_auth.hash_password('officer1@aq.demo', 'AUCA2026'),
        (select role_id from app_role where role_name = 'OFFICER'));

insert into app_user (full_name, email, password_hash, role_id)
values ('Officer Two', 'officer2@aq.demo',
        pkg_auth.hash_password('officer2@aq.demo', 'AUCA2026'),
        (select role_id from app_role where role_name = 'OFFICER'));

insert into app_user (full_name, email, password_hash, role_id)
values ('Resident One', 'resident1@aq.demo',
        pkg_auth.hash_password('resident1@aq.demo', 'AUCA2026'),
        (select role_id from app_role where role_name = 'RESIDENT'));

insert into app_user (full_name, email, password_hash, role_id)
values ('Resident Two', 'resident2@aq.demo',
        pkg_auth.hash_password('resident2@aq.demo', 'AUCA2026'),
        (select role_id from app_role where role_name = 'RESIDENT'));

insert into app_user (full_name, email, password_hash, role_id)
values ('Resident Three', 'resident3@aq.demo',
        pkg_auth.hash_password('resident3@aq.demo', 'AUCA2026'),
        (select role_id from app_role where role_name = 'RESIDENT'));

commit;