-- 01b_role_permissions.sql


insert into role_permissions
    select r.role_id, p.permission_code
    from app_roles r, permissions p
    where r.role_name = 'ADMINISTRATOR'
      and p.permission_code in ('manage_users', 'run_data_load');

insert into role_permissions
    select r.role_id, p.permission_code
    from app_roles r, permissions p
    where r.role_name = 'SALES_MANAGER'
      and p.permission_code in ('view_sales_reports', 'view_forecasts');

insert into role_permissions
    select r.role_id, p.permission_code
    from app_roles r, permissions p
    where r.role_name = 'SALES_ANALYST'
      and p.permission_code in ('view_sales_reports', 'view_forecasts', 'run_analysis', 'run_forecast');

commit;


select r.role_name, p.permission_code
from role_permissions rp
join app_roles r on r.role_id = rp.role_id
join permissions p on p.permission_code = rp.permission_code
order by r.role_name, p.permission_code;