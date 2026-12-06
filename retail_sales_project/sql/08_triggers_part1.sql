-- trigger 1 (rule 7): the line total is always quantity x price
create or replace trigger trg_sales_lines_total
before insert or update of quantity, unit_price on sales_lines
for each row
begin
    :new.line_total := round(:new.quantity * :new.unit_price, 2);
end;
/

-- trigger 2 (rule 5): an invoice number that starts with c is a cancelled invoice
create or replace trigger trg_invoices_cancelled
before insert or update of invoice_no on invoices
for each row
begin
    if :new.invoice_no like 'C%' then
        :new.is_cancelled := 'Y';
    end if;
end;
/

-- ---------------------------------------------------------------
-- tests
-- ---------------------------------------------------------------
set serveroutput on

-- test 1: we send no line total, the trigger must fill it (3 x 2.50 = 7.5)
declare
    v_total number;
begin
    insert into sales_lines (invoice_id, product_id, quantity, unit_price)
    values ((select min(invoice_id) from invoices),
            (select min(product_id) from products),
            3, 2.50)
    returning line_total into v_total;

    dbms_output.put_line('test 1: line total for 3 x 2.50 = ' || v_total);
    rollback;
end;
/

-- test 2: we say 'N' but the number starts with c, the trigger must change it to 'Y'
declare
    v_flag char(1);
begin
    insert into invoices (invoice_no, invoice_date, country_id, is_cancelled)
    values ('C999999', sysdate, (select min(country_id) from countries), 'N')
    returning is_cancelled into v_flag;

    dbms_output.put_line('test 2: invoice C999999 saved with is_cancelled = ' || v_flag);
    rollback;
end;
/

-- check: the tests were undone, so this must still be 535301
select count(*) as sales_lines_after_tests from sales_lines;