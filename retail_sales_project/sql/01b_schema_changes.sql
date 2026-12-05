-- 01b_schema_changes.sql


-- 1. staging table
drop table staging_retail purge;

create table staging_retail (
    row_num      number generated always as identity primary key,
    invoice_no   varchar2(50),
    stock_code   varchar2(50),
    description  varchar2(500),
    quantity     varchar2(50),
    invoice_date varchar2(50),
    unit_price   varchar2(50),
    customer_id  varchar2(50),
    country      varchar2(100)
);

-- 2. load history 
create table load_runs (
    load_run_id   number generated always as identity primary key,
    source_file   varchar2(200),
    started_at    timestamp default systimestamp not null,
    finished_at   timestamp,
    rows_read     number default 0,
    rows_loaded   number default 0,
    rows_rejected number default 0,
    status        varchar2(20) default 'running',
    constraint ck_load_status check (status in ('running', 'done', 'failed'))
);

-- 3. rejected_rows
alter table rejected_rows add (
    load_run_id    number,
    source_row_num number,
    raw_data       varchar2(2000),
    rule_code      varchar2(30)
);
alter table rejected_rows add constraint fk_rej_run
    foreign key (load_run_id) references load_runs (load_run_id);

-- 4. invoices
alter table invoices add (
    country_id  number,
    load_run_id number
);
alter table invoices add constraint fk_inv_country
    foreign key (country_id) references countries (country_id);
alter table invoices add constraint fk_inv_run
    foreign key (load_run_id) references load_runs (load_run_id);

-- 5. sales_lines
alter table sales_lines add (
    line_total  number(16,2),
    price_flag  varchar2(20),
    load_run_id number
);
alter table sales_lines add constraint ck_line_price_flag
    check (price_flag in ('free', 'outlier'));
alter table sales_lines add constraint fk_line_run
    foreign key (load_run_id) references load_runs (load_run_id);

-- 6. products
alter table products add (
    product_type varchar2(15) default 'product' not null
);
alter table products add constraint ck_product_type
    check (product_type in ('product', 'non_product'));

-- 7. forecast_results
alter table forecast_results add (
    actual_quantity number(14,2),
    created_by      number
);

-- 8. audit_log
alter table audit_log add (
    key_value varchar2(100),
    old_value varchar2(4000),
    new_value varchar2(4000)
);

-- 9. alerts (filled by triggers later)
create table alerts (
    alert_id   number generated always as identity primary key,
    alert_type varchar2(30) not null,
    product_id number,
    message    varchar2(500) not null,
    status     varchar2(10) default 'open' not null,
    created_at timestamp default systimestamp not null,
    constraint fk_alert_product foreign key (product_id) references products (product_id),
    constraint ck_alert_status check (status in ('open', 'read', 'closed'))
);

-- 10. permissions: which role can do which action
create table permissions (
    permission_code varchar2(40) primary key,
    description     varchar2(200)
);

create table role_permissions (
    role_id         number not null,
    permission_code varchar2(40) not null,
    constraint pk_role_permissions primary key (role_id, permission_code),
    constraint fk_rp_role foreign key (role_id) references app_roles (role_id),
    constraint fk_rp_perm foreign key (permission_code) references permissions (permission_code)
);

insert into permissions values ('manage_users', 'create, change and deactivate users');
insert into permissions values ('run_data_load', 'run the data load and cleaning');
insert into permissions values ('view_sales_reports', 'view sales, top products and countries');
insert into permissions values ('view_forecasts', 'view demand forecasts and alerts');
insert into permissions values ('run_analysis', 'build monthly summaries and reports');
insert into permissions values ('run_forecast', 'create demand predictions');


insert into role_permissions
    select r.role_id, p.permission_code
    from app_roles r, permissions p
    where r.role_name = 'Administrator'
      and p.permission_code in ('manage_users', 'run_data_load');

insert into role_permissions
    select r.role_id, p.permission_code
    from app_roles r, permissions p
    where r.role_name = 'Sales Manager'
      and p.permission_code in ('view_sales_reports', 'view_forecasts');

insert into role_permissions
    select r.role_id, p.permission_code
    from app_roles r, permissions p
    where r.role_name = 'Sales Analyst'
      and p.permission_code in ('view_sales_reports', 'view_forecasts', 'run_analysis', 'run_forecast');

commit;


alter table invoices modify (invoice_date not null);
alter table invoices modify (customer_id null);
alter table sales_lines modify (invoice_id not null);
alter table sales_lines modify (product_id not null);
alter table sales_lines modify (quantity not null);
alter table sales_lines modify (unit_price not null);
alter table rejected_rows modify (invoice_no null);
alter table rejected_rows modify (stock_code null);


select count(*) as total_tables from user_tables;