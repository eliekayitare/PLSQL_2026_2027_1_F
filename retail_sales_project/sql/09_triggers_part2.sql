-- trigger 3 (rule 5): a line of a cancelled invoice cannot be changed
create or replace trigger trg_block_cancelled_edit
before update of quantity, unit_price, product_id on sales_lines
for each row
declare
    v_invoice_no varchar2(20);
    v_cancelled  char(1);
begin
    select invoice_no, is_cancelled
    into v_invoice_no, v_cancelled
    from invoices
    where invoice_id = :old.invoice_id;

    if v_cancelled = 'Y' then
        raise_application_error(-20010,
            'invoice ' || v_invoice_no || ' is cancelled and cannot be changed.');
    end if;
end;
/

-- trigger 4: a very large quantity (above the limit in pkg_rules, up or down)
-- automatically creates an alert
create or replace trigger trg_large_quantity_alert
after insert on sales_lines
for each row
begin
    if abs(:new.quantity) > pkg_rules.c_large_quantity then
        insert into alerts (alert_type, product_id, message)
        values ('large_quantity', :new.product_id,
                'quantity ' || :new.quantity || ' is above the limit of '
                || pkg_rules.c_large_quantity || ' units.');
    end if;
end;
/

-- ---------------------------------------------------------------
-- tests
-- ---------------------------------------------------------------
set serveroutput on

-- test 3: try to change a line of a cancelled invoice, it must be blocked
begin
    update sales_lines
    set quantity = quantity + 1
    where sales_line_id = (select min(sales_line_id)
                           from sales_lines
                           where invoice_id in (select invoice_id
                                                from invoices
                                                where is_cancelled = 'Y'));
    dbms_output.put_line('test 3 problem: the change was NOT blocked');
    rollback;
exception
    when others then
        dbms_output.put_line('test 3 blocked: ' || sqlerrm);
        rollback;
end;
/

-- test 4: save a line with 6000 units, an alert must appear
declare
    v_count   number;
    v_message varchar2(500);
begin
    insert into sales_lines (invoice_id, product_id, quantity, unit_price)
    values ((select min(invoice_id) from invoices),
            (select min(product_id) from products),
            6000, 1.00);

    select count(*), max(message)
    into v_count, v_message
    from alerts
    where alert_type = 'large_quantity';

    dbms_output.put_line('test 4: alerts created = ' || v_count || ' (' || v_message || ')');
    rollback;
end;
/

-- check: the tests were undone, so these must be 535301 lines and 0 alerts
select (select count(*) from sales_lines) as sales_lines_after_tests,
       (select count(*) from alerts)      as alerts_after_tests
from dual;