create or replace package pkg_data_load as
    procedure clear_core(p_username in varchar2);
    procedure run_load(p_username in varchar2);
    procedure print_load_report(p_username in varchar2);
end pkg_data_load;
/

create or replace package body pkg_data_load as

    -- lists of values, used by bulk collect and forall
    type t_numbers is table of number index by pls_integer;
    type t_texts   is table of varchar2(2000) index by pls_integer;

    -- number of the load run that is running now
    g_run_id number;

    -- empty the core tables so the load can be run again
    procedure clear_core(p_username in varchar2) is
    begin
        pkg_security.check_access(p_username, 'run_data_load');

        delete from forecast_results;
        delete from alerts;
        delete from sales_lines;
        delete from invoices;
        delete from customers;
        delete from products;
        delete from countries;
        commit;
        dbms_output.put_line('core tables cleared');
    end clear_core;

    procedure load_countries is
    begin
        insert into countries (country_name)
        select distinct country from v_good_rows;
        dbms_output.put_line('countries loaded:  ' || sql%rowcount);
    end load_countries;

    -- fee codes (post, bank charges...) are saved as non_product
    -- a product with no description in any row gets 'no description'
    procedure load_products is
    begin
        insert into products (stock_code, description, product_type)
        select stock_code,
               nvl(max(description), 'no description'),
               case
                   when stock_code in ('POST', 'D', 'DOT', 'M', 'BANK CHARGES', 'CRUK',
                                       'S', 'AMAZONFEE', 'B', 'C2', 'PADS')
                        or stock_code like 'GIFT%'
                       then 'non_product'
                   else 'product'
               end
        from v_good_rows
        group by stock_code;
        dbms_output.put_line('products loaded:   ' || sql%rowcount);
    end load_products;

    -- rows without a customer id are skipped here (the invoice keeps them)
    procedure load_customers is
    begin
        insert into customers (customer_id, country_id, created_at)
        select g.customer_id, min(c.country_id), sysdate
        from v_good_rows g
        join countries c on c.country_name = g.country
        where g.customer_id is not null
        group by g.customer_id;
        dbms_output.put_line('customers loaded:  ' || sql%rowcount);
    end load_customers;

    -- invoices starting with c are cancelled (is_cancelled = 'Y')
    procedure load_invoices is
    begin
        insert into invoices (invoice_no, customer_id, invoice_date,
                              is_cancelled, country_id, load_run_id)
        select g.invoice_no,
               min(g.customer_id),
               min(g.invoice_date),
               case when g.invoice_no like 'C%' then 'Y' else 'N' end,
               min(c.country_id),
               g_run_id
        from v_good_rows g
        join countries c on c.country_name = g.country
        group by g.invoice_no;
        dbms_output.put_line('invoices loaded:   ' || sql%rowcount);
    end load_invoices;

    -- bulk collect reads 10000 rows at a time into lists,
    -- forall saves a whole list in one go
    procedure load_lines is
        cursor c_lines is
            select i.invoice_id, p.product_id, g.quantity, g.unit_price
            from v_good_rows g
            join invoices i on i.invoice_no = g.invoice_no
            join products p on p.stock_code = g.stock_code;

        v_invoice_ids t_numbers;
        v_product_ids t_numbers;
        v_quantities  t_numbers;
        v_prices      t_numbers;
        v_total       number := 0;
    begin
        open c_lines;
        loop
            fetch c_lines bulk collect
                into v_invoice_ids, v_product_ids, v_quantities, v_prices
                limit 10000;
            exit when v_invoice_ids.count = 0;

            forall i in 1 .. v_invoice_ids.count
                insert into sales_lines (invoice_id, product_id, quantity, unit_price,
                                         line_total, price_flag, load_run_id)
                values (v_invoice_ids(i), v_product_ids(i), v_quantities(i), v_prices(i),
                        round(v_quantities(i) * v_prices(i), 2),      -- rule 7
                        case when v_prices(i) = 0 then 'free' end,
                        g_run_id);

            v_total := v_total + v_invoice_ids.count;
        end loop;
        close c_lines;
        dbms_output.put_line('sales lines loaded:' || v_total);
    end load_lines;

    -- every rejected row is kept with its raw data and the reason
    procedure load_rejects is
        cursor c_rej is
            select row_num,
                   substr(invoice_no, 1, 20),
                   substr(stock_code, 1, 20),
                   substr(invoice_no || '|' || stock_code || '|' || description || '|' ||
                          quantity || '|' || invoice_date || '|' || unit_price || '|' ||
                          customer_id || '|' || country, 1, 2000),
                   reject_rule,
                   case reject_rule
                       when 'r1_missing_key'           then 'invoice number or stock code is missing'
                       when 'r2_bad_quantity'          then 'quantity is not a number'
                       when 'r2_zero_quantity'         then 'quantity must not be zero'
                       when 'r2_negative_not_cancelled' then 'negative quantity on an invoice that is not cancelled'
                       when 'r3_bad_price'             then 'unit price is not a number'
                       when 'r3_negative_price'        then 'unit price cannot be negative'
                       when 'r4_bad_date'              then 'invoice date is not a valid date'
                       when 'no_country'               then 'country is missing'
                       when 'duplicate_row'            then 'exact copy of an earlier row'
                   end
            from v_staging_checked
            where reject_rule is not null;

        v_row_nums  t_numbers;
        v_invoices  t_texts;
        v_stocks    t_texts;
        v_raw       t_texts;
        v_rules     t_texts;
        v_reasons   t_texts;
        v_total     number := 0;
    begin
        open c_rej;
        loop
            fetch c_rej bulk collect
                into v_row_nums, v_invoices, v_stocks, v_raw, v_rules, v_reasons
                limit 10000;
            exit when v_row_nums.count = 0;

            forall i in 1 .. v_row_nums.count
                insert into rejected_rows (load_run_id, source_row_num, invoice_no, stock_code,
                                           raw_data, rule_code, rejection_reason, rejected_at)
                values (g_run_id, v_row_nums(i), v_invoices(i), v_stocks(i),
                        v_raw(i), v_rules(i), v_reasons(i), sysdate);

            v_total := v_total + v_row_nums.count;
        end loop;
        close c_rej;
        dbms_output.put_line('rows rejected:     ' || v_total);
    end load_rejects;

    -- runs everything in order
    procedure run_load(p_username in varchar2) is
        v_count number;
        v_read  number;
    begin
        pkg_security.check_access(p_username, 'run_data_load');

        g_run_id := null;

        select count(*) into v_count from sales_lines;
        if v_count > 0 then
            raise_application_error(-20010,
                'core tables already have data. run pkg_data_load.clear_core first.');
        end if;

        select count(*) into v_read from staging_retail;
        if v_read = 0 then
            raise_application_error(-20011,
                'staging_retail is empty. import the file first.');
        end if;

        insert into load_runs (source_file, rows_read)
        values ('Online Retail.csv', v_read)
        returning load_run_id into g_run_id;
        commit;

        load_countries;
        load_products;
        load_customers;
        load_invoices;
        load_lines;
        load_rejects;

        update load_runs
        set finished_at   = systimestamp,
            rows_loaded   = (select count(*) from sales_lines where load_run_id = g_run_id),
            rows_rejected = (select count(*) from rejected_rows where load_run_id = g_run_id),
            status        = 'done'
        where load_run_id = g_run_id;
        commit;

        dbms_output.put_line('load finished. run print_load_report to see the report.');
    exception
        when others then
            rollback;
            if g_run_id is not null then
                update load_runs
                set status = 'failed', finished_at = systimestamp
                where load_run_id = g_run_id;
                commit;
            end if;
            raise;
    end run_load;

    -- prints the report of the last load run
    procedure print_load_report(p_username in varchar2) is
        r load_runs%rowtype;
    begin
        pkg_security.check_access(p_username, 'run_data_load');

        select * into r
        from load_runs
        where load_run_id = (select max(load_run_id) from load_runs);

        dbms_output.put_line('==============================================');
        dbms_output.put_line('load report - run ' || r.load_run_id || ' (' || r.status || ')');
        dbms_output.put_line('==============================================');
        dbms_output.put_line('rows read:      ' || r.rows_read);
        dbms_output.put_line('rows loaded:    ' || r.rows_loaded);
        dbms_output.put_line('rows rejected:  ' || r.rows_rejected);
        dbms_output.put_line('----------------------------------------------');
        dbms_output.put_line('rejected rows by reason:');
        for x in (select rule_code, count(*) as n
                  from rejected_rows
                  where load_run_id = r.load_run_id
                  group by rule_code
                  order by n desc) loop
            dbms_output.put_line('  ' || rpad(x.rule_code, 28) || x.n);
        end loop;
        dbms_output.put_line('----------------------------------------------');
        for x in (select case is_cancelled when 'Y' then 'cancelled' else 'normal' end as kind,
                         count(*) as n
                  from invoices
                  group by is_cancelled) loop
            dbms_output.put_line('invoices ' || rpad(x.kind, 18) || x.n);
        end loop;
        for x in (select count(*) as n from sales_lines where price_flag = 'free') loop
            dbms_output.put_line('lines with price 0 (free): ' || x.n);
        end loop;
    exception
        when no_data_found then
            dbms_output.put_line('no load run found. run pkg_data_load.run_load first.');
    end print_load_report;

end pkg_data_load;
/

-- ---------------------------------------------------------------
-- tests (safe: none of them loads or deletes any data)
-- ---------------------------------------------------------------
set serveroutput on

-- test 1: a sales manager is not allowed to run the load
begin
    pkg_data_load.run_load('manager_david');
exception
    when others then dbms_output.put_line('test 1 blocked: ' || sqlerrm);
end;
/

-- test 2: a sales analyst is not allowed to clear the data
begin
    pkg_data_load.clear_core('analyst_grace');
exception
    when others then dbms_output.put_line('test 2 blocked: ' || sqlerrm);
end;
/

-- test 3: the administrator may print the load report
begin
    pkg_data_load.print_load_report('admin_laure');
exception
    when others then dbms_output.put_line('test 3 error: ' || sqlerrm);
end;
/