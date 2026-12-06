-- base view: normal sales only
create or replace view v_normal_sales as
select l.sales_line_id,
       i.invoice_no,
       i.invoice_date,
       trunc(i.invoice_date, 'mm') as sales_month,
       c.country_name,
       p.product_id,
       p.stock_code,
       p.description,
       l.quantity,
       l.unit_price,
       l.line_total
from sales_lines l
join invoices  i on i.invoice_id = l.invoice_id
join products  p on p.product_id = l.product_id
join countries c on c.country_id = i.country_id
where i.is_cancelled = 'N'
  and p.product_type = 'product';

-- question 1: which products have the highest sales quantities?
create or replace view v_top_products_qty as
select stock_code, description, sum(quantity) as total_quantity
from v_normal_sales
group by stock_code, description
order by total_quantity desc;

-- question 2: what is the total sales value for each month?
create or replace view v_monthly_sales as
select sales_month,
       count(distinct invoice_no) as invoices,
       sum(line_total)            as total_sales
from v_normal_sales
group by sales_month
order by sales_month;

-- question 3: which countries generate the highest sales?
create or replace view v_sales_by_country as
select country_name,
       count(distinct invoice_no) as invoices,
       sum(line_total)            as total_sales
from v_normal_sales
group by country_name
order by total_sales desc;

-- question 4: which products generate the highest sales value?
create or replace view v_top_products_value as
select stock_code, description, sum(line_total) as total_value
from v_normal_sales
group by stock_code, description
order by total_value desc;

-- question 5: how does demand change over time? (used for the forecast later)
create or replace view v_monthly_product_demand as
select stock_code, description, sales_month, sum(quantity) as total_quantity
from v_normal_sales
group by stock_code, description, sales_month;

-- ---------------------------------------------------------------
-- the five answers
-- ---------------------------------------------------------------
select * from v_top_products_qty fetch first 5 rows only;

select * from v_monthly_sales;

select * from v_sales_by_country fetch first 5 rows only;

select * from v_top_products_value fetch first 5 rows only;

select sales_month, sum(total_quantity) as all_products_quantity
from v_monthly_product_demand
group by sales_month
order by sales_month;