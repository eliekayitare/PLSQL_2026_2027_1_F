-- 04_good_rows_view.sql


create or replace view v_good_rows as
select row_num,
       invoice_no,
       upper(stock_code)  as stock_code,
       upper(description) as description,
       to_number(quantity)   as quantity,
       to_number(unit_price) as unit_price,
       to_number(customer_id default null on conversion error) as customer_id,
       to_date(invoice_date, 'mm/dd/yyyy hh24:mi') as invoice_date,
       case upper(country)
           when 'EIRE' then 'Ireland'
           when 'RSA'  then 'South Africa'
           else country
       end as country
from v_staging_checked
where reject_rule is null;


select count(*)                     as good_rows,
       count(distinct invoice_no)   as invoices,
       count(distinct stock_code)   as products,
       count(distinct country)      as countries,
       min(invoice_date)            as first_date,
       max(invoice_date)            as last_date
from v_good_rows;