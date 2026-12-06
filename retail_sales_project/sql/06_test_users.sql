-- 06_test_users.sql

insert into app_users (full_name, username, password_hash, email, is_active, created_at)
values ('Laure Admin', 'admin_laure',
        rawtohex(standard_hash('demo123', 'SHA256')), 'admin.laure@retail.test', 'Y', sysdate);

insert into app_users (full_name, username, password_hash, email, is_active, created_at)
values ('David Manager', 'manager_david',
        rawtohex(standard_hash('demo123', 'SHA256')), 'manager.david@retail.test', 'Y', sysdate);

insert into app_users (full_name, username, password_hash, email, is_active, created_at)
values ('Grace Analyst', 'analyst_grace',
        rawtohex(standard_hash('demo123', 'SHA256')), 'analyst.grace@retail.test', 'Y', sysdate);

insert into app_users (full_name, username, password_hash, email, is_active, created_at)
values ('Old Analyst', 'old_analyst',
        rawtohex(standard_hash('demo123', 'SHA256')), 'old.analyst@retail.test', 'N', sysdate);

-- give each user a role
insert into user_roles (user_id, role_id, assigned_at)
select u.user_id, r.role_id, sysdate
from app_users u, app_roles r
where u.username = 'admin_laure' and r.role_name = 'ADMINISTRATOR';

insert into user_roles (user_id, role_id, assigned_at)
select u.user_id, r.role_id, sysdate
from app_users u, app_roles r
where u.username = 'manager_david' and r.role_name = 'SALES_MANAGER';

insert into user_roles (user_id, role_id, assigned_at)
select u.user_id, r.role_id, sysdate
from app_users u, app_roles r
where u.username = 'analyst_grace' and r.role_name = 'SALES_ANALYST';

insert into user_roles (user_id, role_id, assigned_at)
select u.user_id, r.role_id, sysdate
from app_users u, app_roles r
where u.username = 'old_analyst' and r.role_name = 'SALES_ANALYST';

commit;

-- check: should list 4 users, each with one role
select u.username, u.is_active, r.role_name
from app_users u
join user_roles ur on ur.user_id = u.user_id
join app_roles r on r.role_id = ur.role_id
order by u.user_id;