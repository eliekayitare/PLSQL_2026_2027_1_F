-- 12_sales_actions.sql


-- a new permission, given to the sales analyst role
insert into permissions (permission_code, description)
values ('record_sale', 'add a sales line to an invoice');

insert into role_permissions (role_id, permission_code)
select role_id, 'record_sale' from app_roles where role_name = 'SALES_ANALYST';

commit;

create or replace package pkg_sales_actions as
    procedure add_sale_line(p_username   in varchar2,
                            p_invoice_no in varchar2,
                            p_stock_code in varchar2,
                            p_quantity   in number,
                            p_unit_price in number);
end pkg_sales_actions;
/

create or replace package body pkg_sales_actions as

    procedure add_sale_line(p_username   in varchar2,
                            p_invoice_no in varchar2,
                            p_stock_code in varchar2,
                            p_quantity   in number,
                            p_unit_price in number) is
        v_invoice_id number;
        v_cancelled  char(1);
        v_product_id number;
        v_line_total number;
    begin
        -- who is doing this, and are they allowed? (stops with ora-20001/2/3)
        pkg_security.check_access(p_username, 'record_sale');

        -- rule 1: every line needs an invoice number and a product code
        if p_invoice_no is null or p_stock_code is null then
            raise_application_error(-20020,
                'rule 1: every line needs an invoice number and a product code.');
        end if;

        -- rule 2: the quantity must not be zero
        if p_quantity is null or p_quantity = 0 then
            raise_application_error(-20021, 'rule 2: the quantity must not be zero.');
        end if;

        -- a new sale needs a positive quantity (returns use a cancelled invoice)
        if p_quantity < 0 then
            raise_application_error(-20022,
                'rule 2: a new sale needs a quantity above zero. returns use a cancelled invoice.');
        end if;

        -- rule 3: the unit price cannot be negative
        if p_unit_price is null or p_unit_price < 0 then
            raise_application_error(-20023, 'rule 3: the unit price cannot be negative.');
        end if;

        -- the invoice must exist
        begin
            select invoice_id, is_cancelled
            into v_invoice_id, v_cancelled
            from invoices
            where invoice_no = p_invoice_no;
        exception
            when no_data_found then
                raise_application_error(-20024,
                    'invoice ' || p_invoice_no || ' does not exist.');
        end;

        -- rule 5: nothing can be added to a cancelled invoice
        if v_cancelled = 'Y' then
            raise_application_error(-20025,
                'rule 5: invoice ' || p_invoice_no || ' is cancelled. nothing can be added to it.');
        end if;

        -- the product must exist
        begin
            select product_id
            into v_product_id
            from products
            where stock_code = upper(trim(p_stock_code));
        exception
            when no_data_found then
                raise_application_error(-20026,
                    'product code ' || p_stock_code || ' does not exist.');
        end;

        -- rule 7: the trigger calculates the line total (quantity x price)
        insert into sales_lines (invoice_id, product_id, quantity, unit_price)
        values (v_invoice_id, v_product_id, p_quantity, p_unit_price)
        returning line_total into v_line_total;

        commit;

        dbms_output.put_line('sale line saved on invoice ' || p_invoice_no || ': ' ||
                             p_quantity || ' x ' || p_unit_price || ' = ' || v_line_total);
    end add_sale_line;

end pkg_sales_actions;
/

-- ---------------------------------------------------------------
-- tests: one correct action, then four broken rules
-- ---------------------------------------------------------------
set serveroutput on

-- test 1: a correct sale line (the test line is removed again at the end)
declare
    v_invoice varchar2(20);
    v_stock   varchar2(30);
begin
    select min(invoice_no) into v_invoice from invoices where is_cancelled = 'N';
    select min(stock_code) into v_stock from products where product_type = 'product';

    pkg_sales_actions.add_sale_line('analyst_grace', v_invoice, v_stock, 3, 2.5);

    delete from sales_lines
    where quantity = 3 and unit_price = 2.5 and load_run_id is null;
    commit;
exception
    when others then dbms_output.put_line('test 1 error: ' || sqlerrm);
end;
/

-- test 2: quantity zero (rule 2)
declare
    v_invoice varchar2(20);
    v_stock   varchar2(30);
begin
    select min(invoice_no) into v_invoice from invoices where is_cancelled = 'N';
    select min(stock_code) into v_stock from products where product_type = 'product';
    pkg_sales_actions.add_sale_line('analyst_grace', v_invoice, v_stock, 0, 2.5);
exception
    when others then dbms_output.put_line('test 2 blocked: ' || sqlerrm);
end;
/

-- test 3: negative price (rule 3)
declare
    v_invoice varchar2(20);
    v_stock   varchar2(30);
begin
    select min(invoice_no) into v_invoice from invoices where is_cancelled = 'N';
    select min(stock_code) into v_stock from products where product_type = 'product';
    pkg_sales_actions.add_sale_line('analyst_grace', v_invoice, v_stock, 3, -5);
exception
    when others then dbms_output.put_line('test 3 blocked: ' || sqlerrm);
end;
/

-- test 4: adding to a cancelled invoice (rule 5)
declare
    v_invoice varchar2(20);
    v_stock   varchar2(30);
begin
    select min(invoice_no) into v_invoice from invoices where is_cancelled = 'Y';
    select min(stock_code) into v_stock from products where product_type = 'product';
    pkg_sales_actions.add_sale_line('analyst_grace', v_invoice, v_stock, 3, 2.5);
exception
    when others then dbms_output.put_line('test 4 blocked: ' || sqlerrm);
end;
/

-- test 5: a sales manager is not allowed to record sales
declare
    v_invoice varchar2(20);
    v_stock   varchar2(30);
begin
    select min(invoice_no) into v_invoice from invoices where is_cancelled = 'N';
    select min(stock_code) into v_stock from products where product_type = 'product';
    pkg_sales_actions.add_sale_line('manager_david', v_invoice, v_stock, 3, 2.5);
exception
    when others then dbms_output.put_line('test 5 blocked: ' || sqlerrm);
end;
/

-- check: the test line was removed, so this must still be 535301
select count(*) as sales_lines_after_tests from sales_lines;