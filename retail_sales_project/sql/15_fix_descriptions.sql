-- 15_fix_descriptions.sql


set serveroutput on

-- before: the descriptions in the products table
select stock_code, description as description_before
from products
where stock_code in ('23084', '23203');

-- all the descriptions found in the raw data for these two products
select stock_code, description, count(*) as rows_found
from v_good_rows
where stock_code in ('23084', '23203')
group by stock_code, description
order by stock_code, rows_found desc;

-- the fix: for each product, take the description that appears most often
merge into products p
using (select stock_code, description
       from (select stock_code,
                    description,
                    row_number() over (partition by stock_code
                                       order by count(*) desc, description) as rn
             from v_good_rows
             where description is not null
             group by stock_code, description)
       where rn = 1) d
on (p.stock_code = d.stock_code)
when matched then
    update set p.description = d.description;

commit;

-- after: the same two products
select stock_code, description as description_after
from products
where stock_code in ('23084', '23203');

-- run the forecast again so the alerts show the correct names
begin
    pkg_forecast.run_forecast('analyst_grace');
exception
    when others then dbms_output.put_line('forecast error: ' || sqlerrm);
end;
/

select alert_type, message from alerts where alert_type like 'demand%';