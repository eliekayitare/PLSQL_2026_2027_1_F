-- 17_invoice_and_alert_actions.sql

create or replace package pkg_invoice_actions as
    procedure add_invoice(p_username     in varchar2,
                          p_invoice_no   in varchar2,
                          p_invoice_date in varchar2,
                          p_country_name in varchar2);
end pkg_invoice_actions;
/

create or replace package body pkg_invoice_actions as

    procedure add_invoice(p_username     in varchar2,
                          p_invoice_no   in varchar2,
                          p_invoice_date in varchar2,
                          p_country_name in varchar2) is
        v_date       date;
        v_country_id number;
        v_count      number;
        v_cancelled  char(1);
    begin
        pkg_security.check_access(p_username, 'record_sale');

        -- rule 1: an invoice needs an invoice number
        if p_invoice_no is null then
            raise_application_error(-20050, 'rule 1: an invoice needs an invoice number.');
        end if;

        -- rule 4: the invoice date must be a real date
        begin
            v_date := to_date(p_invoice_date, 'yyyy-mm-dd');
        exception
            when others then
                v_date := null;
        end;
        if v_date is null then
            raise_application_error(-20051,
                'rule 4: "' || p_invoice_date || '" is not a valid invoice date. ' ||
                'use the format yyyy-mm-dd, for example 2011-12-09.');
        end if;

        -- rule 4: and it cannot be in the future
        if v_date > sysdate then
            raise_application_error(-20052,
                'rule 4: the invoice date cannot be in the future.');
        end if;

        -- the invoice number must be new
        select count(*) into v_count from invoices where invoice_no = p_invoice_no;
        if v_count > 0 then
            raise_application_error(-20053,
                'invoice ' || p_invoice_no || ' already exists.');
        end if;

        -- the country must exist
        begin
            select country_id into v_country_id
            from countries
            where country_name = p_country_name;
        exception
            when no_data_found then
                raise_application_error(-20054,
                    'country "' || p_country_name || '" does not exist.');
        end;

        -- the trigger marks the invoice as cancelled if the number starts with c
        insert into invoices (invoice_no, invoice_date, country_id, is_cancelled)
        values (p_invoice_no, v_date, v_country_id, 'N')
        returning is_cancelled into v_cancelled;

        commit;
        dbms_output.put_line('invoice ' || p_invoice_no || ' saved (date ' ||
                             to_char(v_date, 'yyyy-mm-dd') || ', ' || p_country_name ||
                             ', cancelled: ' || v_cancelled || ').');
    end add_invoice;

end pkg_invoice_actions;
/

create or replace package pkg_alert_actions as
    procedure show_alerts(p_username in varchar2);
    procedure close_alert(p_username in varchar2, p_alert_id in number);
end pkg_alert_actions;
/

create or replace package body pkg_alert_actions as

    procedure show_alerts(p_username in varchar2) is
        v_count number := 0;
    begin
        pkg_security.check_access(p_username, 'view_forecasts');

        dbms_output.put_line('alerts');
        dbms_output.put_line(rpad('-', 90, '-'));
        dbms_output.put_line(lpad('id', 4) || '  ' || rpad('type', 14) ||
                             rpad('status', 8) || 'message');
        for x in (select alert_id, alert_type, status, message
                  from alerts
                  order by alert_id) loop
            v_count := v_count + 1;
            dbms_output.put_line(lpad(x.alert_id, 4) || '  ' || rpad(x.alert_type, 14) ||
                                 rpad(x.status, 8) || substr(x.message, 1, 64));
        end loop;
        if v_count = 0 then
            dbms_output.put_line('there are no alerts.');
        end if;
    end show_alerts;

    -- closing an alert is a decision: the history trigger saves who did it
    procedure close_alert(p_username in varchar2, p_alert_id in number) is
        v_status varchar2(10);
    begin
        pkg_security.check_access(p_username, 'view_forecasts');

        begin
            select status into v_status from alerts where alert_id = p_alert_id;
        exception
            when no_data_found then
                raise_application_error(-20060,
                    'alert ' || p_alert_id || ' does not exist.');
        end;

        if v_status = 'closed' then
            raise_application_error(-20061,
                'alert ' || p_alert_id || ' is already closed.');
        end if;

        update alerts set status = 'closed' where alert_id = p_alert_id;
        commit;
        dbms_output.put_line('alert ' || p_alert_id || ' closed by ' || p_username || '.');
    end close_alert;

end pkg_alert_actions;
/

-- ---------------------------------------------------------------
-- tests
-- ---------------------------------------------------------------
set serveroutput on

-- test 1: the analyst creates a new invoice
begin
    pkg_invoice_actions.add_invoice('analyst_grace', 'TEST001', '2011-12-05', 'United Kingdom');
exception
    when others then dbms_output.put_line('test 1 error: ' || sqlerrm);
end;
/

-- test 2: a date that is not a date (rule 4)
begin
    pkg_invoice_actions.add_invoice('analyst_grace', 'TEST002', 'not a date', 'United Kingdom');
exception
    when others then dbms_output.put_line('test 2 blocked: ' || sqlerrm);
end;
/

-- test 3: a date in the future (rule 4)
begin
    pkg_invoice_actions.add_invoice('analyst_grace', 'TEST002', '2031-01-01', 'United Kingdom');
exception
    when others then dbms_output.put_line('test 3 blocked: ' || sqlerrm);
end;
/

-- test 4: the same invoice number again
begin
    pkg_invoice_actions.add_invoice('analyst_grace', 'TEST001', '2011-12-05', 'United Kingdom');
exception
    when others then dbms_output.put_line('test 4 blocked: ' || sqlerrm);
end;
/

-- test 5: a sale line on the new invoice, then clean up the test data
declare
    v_stock varchar2(30);
begin
    select min(stock_code) into v_stock from products where product_type = 'product';
    pkg_sales_actions.add_sale_line('analyst_grace', 'TEST001', v_stock, 2, 3);

    delete from sales_lines
    where invoice_id = (select invoice_id from invoices where invoice_no = 'TEST001');
    delete from invoices where invoice_no = 'TEST001';
    commit;
    dbms_output.put_line('test data removed.');
exception
    when others then dbms_output.put_line('test 5 error: ' || sqlerrm);
end;
/

-- test 6: the manager looks at the alerts
begin
    pkg_alert_actions.show_alerts('manager_david');
exception
    when others then dbms_output.put_line('test 6 error: ' || sqlerrm);
end;
/

-- test 7: the manager closes the demand_drop alert
declare
    v_id number;
begin
    select min(alert_id) into v_id from alerts where alert_type = 'demand_drop';
    pkg_alert_actions.close_alert('manager_david', v_id);
exception
    when others then dbms_output.put_line('test 7 error: ' || sqlerrm);
end;
/

-- test 8: closing it again is blocked
declare
    v_id number;
begin
    select min(alert_id) into v_id from alerts where alert_type = 'demand_drop';
    pkg_alert_actions.close_alert('manager_david', v_id);
exception
    when others then dbms_output.put_line('test 8 blocked: ' || sqlerrm);
end;
/

-- test 9: the administrator is not allowed to close alerts
declare
    v_id number;
begin
    select min(alert_id) into v_id from alerts where alert_type = 'demand_rise';
    pkg_alert_actions.close_alert('admin_laure', v_id);
exception
    when others then dbms_output.put_line('test 9 blocked: ' || sqlerrm);
end;
/

-- the history: who closed the alert, and what changed
select username, details, old_value, new_value
from audit_log
order by audit_id desc
fetch first 1 rows only;

-- check: the test invoice is gone, so this must still be 24562 invoices and 535301 lines
select (select count(*) from invoices)    as invoices,
       (select count(*) from sales_lines) as sales_lines
from dual;