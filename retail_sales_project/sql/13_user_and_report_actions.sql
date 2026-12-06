create or replace package pkg_user_actions as
    procedure add_user(p_admin     in varchar2,
                       p_username  in varchar2,
                       p_full_name in varchar2,
                       p_email     in varchar2,
                       p_role_name in varchar2);
    procedure deactivate_user(p_admin    in varchar2,
                              p_username in varchar2);
end pkg_user_actions;
/

create or replace package body pkg_user_actions as

    procedure add_user(p_admin     in varchar2,
                       p_username  in varchar2,
                       p_full_name in varchar2,
                       p_email     in varchar2,
                       p_role_name in varchar2) is
        v_count   number;
        v_role_id number;
        v_user_id number;
    begin
        pkg_security.check_access(p_admin, 'manage_users');

        if p_username is null or p_full_name is null then
            raise_application_error(-20030,
                'a new user needs a username and a full name.');
        end if;

        select count(*) into v_count from app_users where username = p_username;
        if v_count > 0 then
            raise_application_error(-20031,
                'username "' || p_username || '" already exists.');
        end if;

        begin
            select role_id into v_role_id
            from app_roles
            where role_name = upper(p_role_name);
        exception
            when no_data_found then
                raise_application_error(-20032,
                    'role "' || p_role_name || '" does not exist.');
        end;

        insert into app_users (full_name, username, password_hash, email, is_active, created_at)
        values (p_full_name, p_username,
                rawtohex(standard_hash('changeme123', 'SHA256')),
                p_email, 'Y', sysdate)
        returning user_id into v_user_id;

        insert into user_roles (user_id, role_id, assigned_at)
        values (v_user_id, v_role_id, sysdate);

        commit;
        dbms_output.put_line('user "' || p_username || '" created with role ' ||
                             upper(p_role_name) || '.');
    end add_user;

    procedure deactivate_user(p_admin    in varchar2,
                              p_username in varchar2) is
        v_active char(1);
    begin
        pkg_security.check_access(p_admin, 'manage_users');

        if p_username = p_admin then
            raise_application_error(-20033,
                'you cannot deactivate your own account.');
        end if;

        begin
            select is_active into v_active
            from app_users
            where username = p_username;
        exception
            when no_data_found then
                raise_application_error(-20034,
                    'user "' || p_username || '" does not exist.');
        end;

        if v_active = 'N' then
            raise_application_error(-20035,
                'user "' || p_username || '" is already inactive.');
        end if;

        update app_users set is_active = 'N' where username = p_username;
        commit;
        dbms_output.put_line('user "' || p_username || '" is now inactive.');
    end deactivate_user;

end pkg_user_actions;
/

create or replace package pkg_report_actions as
    procedure show_top_products(p_username in varchar2, p_how_many in number default 5);
    procedure show_monthly_sales(p_username in varchar2);
    procedure show_sales_by_country(p_username in varchar2, p_how_many in number default 5);
end pkg_report_actions;
/

create or replace package body pkg_report_actions as

    -- question 1: products with the highest quantities
    procedure show_top_products(p_username in varchar2, p_how_many in number default 5) is
        v_rank number := 0;
    begin
        pkg_security.check_access(p_username, 'view_sales_reports');

        dbms_output.put_line('top ' || p_how_many || ' products by quantity sold (normal sales only)');
        dbms_output.put_line(rpad('-', 60, '-'));
        dbms_output.put_line(lpad('#', 2) || '  ' || rpad('code', 8) ||
                             rpad('product', 34) || lpad('quantity', 14));
        for x in (select stock_code, description, total_quantity
                  from v_top_products_qty
                  order by total_quantity desc
                  fetch first p_how_many rows only) loop
            v_rank := v_rank + 1;
            dbms_output.put_line(lpad(v_rank, 2) || '  ' || rpad(x.stock_code, 8) ||
                                 rpad(substr(x.description, 1, 32), 34) ||
                                 lpad(to_char(x.total_quantity, 'fm999,999,990'), 14));
        end loop;
    end show_top_products;

    -- question 2: total sales value for each month
    procedure show_monthly_sales(p_username in varchar2) is
        v_last date;
    begin
        pkg_security.check_access(p_username, 'view_sales_reports');

        dbms_output.put_line('total sales for each month (normal sales only)');
        dbms_output.put_line(rpad('-', 40, '-'));
        dbms_output.put_line(rpad('month', 10) || lpad('invoices', 10) || lpad('sales', 18));
        for x in (select sales_month, invoices, total_sales
                  from v_monthly_sales
                  order by sales_month) loop
            dbms_output.put_line(rpad(to_char(x.sales_month, 'yyyy-mm'), 10) ||
                                 lpad(to_char(x.invoices, 'fm999,990'), 10) ||
                                 lpad(to_char(x.total_sales, 'fm999,999,990.00'), 18));
        end loop;

        select max(invoice_date) into v_last from invoices;
        dbms_output.put_line('note: the data ends on ' || to_char(v_last, 'dd-mon-yyyy') ||
                             ', so the last month is incomplete.');
    end show_monthly_sales;

    -- question 3: countries with the highest sales
    procedure show_sales_by_country(p_username in varchar2, p_how_many in number default 5) is
        v_rank number := 0;
    begin
        pkg_security.check_access(p_username, 'view_sales_reports');

        dbms_output.put_line('top ' || p_how_many || ' countries by sales (normal sales only)');
        dbms_output.put_line(rpad('-', 54, '-'));
        dbms_output.put_line(lpad('#', 2) || '  ' || rpad('country', 22) ||
                             lpad('invoices', 10) || lpad('sales', 18));
        for x in (select country_name, invoices, total_sales
                  from v_sales_by_country
                  order by total_sales desc
                  fetch first p_how_many rows only) loop
            v_rank := v_rank + 1;
            dbms_output.put_line(lpad(v_rank, 2) || '  ' || rpad(x.country_name, 22) ||
                                 lpad(to_char(x.invoices, 'fm999,990'), 10) ||
                                 lpad(to_char(x.total_sales, 'fm999,999,990.00'), 18));
        end loop;
    end show_sales_by_country;

end pkg_report_actions;
/

-- ---------------------------------------------------------------
-- tests
-- ---------------------------------------------------------------
set serveroutput on

-- test 1: the administrator adds a user
begin
    pkg_user_actions.add_user('admin_laure', 'temp_user', 'Temporary User',
                              'temp.user@retail.test', 'SALES_ANALYST');
exception
    when others then dbms_output.put_line('test 1 error: ' || sqlerrm);
end;
/

-- test 2: the same username again is blocked
begin
    pkg_user_actions.add_user('admin_laure', 'temp_user', 'Temporary User',
                              'temp2.user@retail.test', 'SALES_ANALYST');
exception
    when others then dbms_output.put_line('test 2 blocked: ' || sqlerrm);
end;
/

-- test 3: a sales manager cannot add users
begin
    pkg_user_actions.add_user('manager_david', 'another_user', 'Another User',
                              'another@retail.test', 'SALES_ANALYST');
exception
    when others then dbms_output.put_line('test 3 blocked: ' || sqlerrm);
end;
/

-- test 4: an administrator cannot deactivate their own account
begin
    pkg_user_actions.deactivate_user('admin_laure', 'admin_laure');
exception
    when others then dbms_output.put_line('test 4 blocked: ' || sqlerrm);
end;
/

-- test 5: the administrator deactivates temp_user
begin
    pkg_user_actions.deactivate_user('admin_laure', 'temp_user');
exception
    when others then dbms_output.put_line('test 5 error: ' || sqlerrm);
end;
/

-- test 6: the deactivated user cannot do anything
begin
    pkg_report_actions.show_top_products('temp_user', 5);
exception
    when others then dbms_output.put_line('test 6 blocked: ' || sqlerrm);
end;
/

-- test 7: the sales manager sees the top products
begin
    pkg_report_actions.show_top_products('manager_david', 5);
exception
    when others then dbms_output.put_line('test 7 error: ' || sqlerrm);
end;
/

-- test 8: the sales manager sees the monthly sales
begin
    pkg_report_actions.show_monthly_sales('manager_david');
exception
    when others then dbms_output.put_line('test 8 error: ' || sqlerrm);
end;
/

-- test 9: the sales analyst sees the sales by country
begin
    pkg_report_actions.show_sales_by_country('analyst_grace', 5);
exception
    when others then dbms_output.put_line('test 9 error: ' || sqlerrm);
end;
/

-- test 10: the administrator is not allowed to view sales reports
begin
    pkg_report_actions.show_monthly_sales('admin_laure');
exception
    when others then dbms_output.put_line('test 10 blocked: ' || sqlerrm);
end;
/

-- the history of what the administrator did (who, what, when)
select username, action_performed, table_affected, details, new_value
from audit_log
order by audit_id desc
fetch first 3 rows only;