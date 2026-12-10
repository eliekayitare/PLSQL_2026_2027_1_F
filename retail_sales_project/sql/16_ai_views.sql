-- 16_ai_views.sql

-- 1. sales for each month
create or replace view v_ai_monthly_sales as
select to_char(sales_month, 'yyyy-mm') as month,
       invoices,
       total_sales,
       case
           when sales_month = (select trunc(max(invoice_date), 'mm') from invoices)
               then 'incomplete month (data ends on ' ||
                    to_char((select max(invoice_date) from invoices), 'yyyy-mm-dd') || ')'
       end as note
from v_monthly_sales;

-- 2. sales for each country
create or replace view v_ai_sales_by_country as
select country_name, invoices, total_sales
from v_sales_by_country;

-- 3. the 30 products with the highest sales value
create or replace view v_ai_top_products as
select v.stock_code, v.description, q.total_quantity, v.total_value
from v_top_products_value v
join v_top_products_qty q on q.stock_code = v.stock_code
order by v.total_value desc
fetch first 30 rows only;

-- 4. the demand forecast for the next month (two methods)
create or replace view v_ai_forecast as
select p.stock_code,
       p.description,
       to_char(f.forecast_period, 'yyyy-mm') as forecast_month,
       f.method_used,
       f.predicted_quantity
from forecast_results f
join products p on p.product_id = f.product_id
where f.actual_quantity is null;

-- 5. alerts (demand warnings and large quantities)
create or replace view v_ai_alerts as
select alert_type, message, status, to_char(created_at, 'yyyy-mm-dd') as created_on
from alerts;

-- ai_reader can read these five views and nothing else
grant select on v_ai_monthly_sales    to ai_reader;
grant select on v_ai_sales_by_country to ai_reader;
grant select on v_ai_top_products     to ai_reader;
grant select on v_ai_forecast         to ai_reader;
grant select on v_ai_alerts           to ai_reader;

-- check: how many rows does each view show?
select 'v_ai_monthly_sales' as view_name, count(*) as total_rows from v_ai_monthly_sales
union all
select 'v_ai_sales_by_country', count(*) from v_ai_sales_by_country
union all
select 'v_ai_top_products', count(*) from v_ai_top_products
union all
select 'v_ai_forecast', count(*) from v_ai_forecast
union all
select 'v_ai_alerts', count(*) from v_ai_alerts;