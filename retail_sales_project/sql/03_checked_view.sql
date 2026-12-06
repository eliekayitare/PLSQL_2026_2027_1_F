-- 03_checked_view.sql


create or replace view v_staging_checked as
select row_num,
       invoice_no,
       stock_code,
       description,
       quantity,
       invoice_date,
       unit_price,
       customer_id,
       country,
       case
           when basic_rule is not null then basic_rule
           when copy_no > 1 then 'duplicate_row'
       end as reject_rule
from (
    select row_num,
           trim(invoice_no)   as invoice_no,
           trim(stock_code)   as stock_code,
           trim(description)  as description,
           trim(quantity)     as quantity,
           trim(invoice_date) as invoice_date,
           trim(unit_price)   as unit_price,
           trim(customer_id)  as customer_id,
           trim(country)      as country,
           case
               
               when trim(invoice_no) is null or trim(stock_code) is null
                   then 'r1_missing_key'
               
               when to_number(trim(quantity) default null on conversion error) is null
                   then 'r2_bad_quantity'
               when to_number(trim(quantity) default null on conversion error) = 0
                   then 'r2_zero_quantity'
               
               when to_number(trim(quantity) default null on conversion error) < 0
                    and trim(invoice_no) not like 'C%'
                   then 'r2_negative_not_cancelled'
               
               when to_number(trim(unit_price) default null on conversion error) is null
                   then 'r3_bad_price'
               when to_number(trim(unit_price) default null on conversion error) < 0
                   then 'r3_negative_price'
               
               when to_date(trim(invoice_date) default null on conversion error,
                            'mm/dd/yyyy hh24:mi') is null
                   then 'r4_bad_date'
              
               when trim(country) is null
                   then 'no_country'
           end as basic_rule,
           
           row_number() over (
               partition by trim(invoice_no), trim(stock_code), trim(quantity),
                            trim(invoice_date), trim(unit_price),
                            trim(customer_id), trim(country)
               order by row_num
           ) as copy_no
    from staging_retail
);


select nvl(reject_rule, 'good row') as result, count(*) as total_rows
from v_staging_checked
group by reject_rule
order by total_rows desc;