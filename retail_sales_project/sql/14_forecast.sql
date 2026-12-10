create or replace view v_demand_series as
with bounds as (
    select trunc(min(invoice_date), 'mm') as first_month,
           trunc(max(invoice_date), 'mm') as last_month   -- this last month is incomplete
    from invoices
),
months as (
    select level as month_no,
           add_months(b.first_month, level - 1) as sales_month
    from bounds b
    connect by level <= months_between(b.last_month, b.first_month)
),
top_products as (
    select p.product_id, p.stock_code
    from products p
    where p.stock_code in (select stock_code
                           from v_top_products_value
                           order by total_value desc
                           fetch first 20 rows only)
)
select tp.product_id,
       tp.stock_code,
       m.month_no,
       m.sales_month,
       nvl(d.total_quantity, 0) as qty
from top_products tp
cross join months m
left join v_monthly_product_demand d
       on d.stock_code = tp.stock_code
      and d.sales_month = m.sales_month;

create or replace package pkg_forecast as
    procedure run_forecast(p_username in varchar2);
    procedure show_forecast_accuracy(p_username in varchar2);
    procedure show_forecast(p_username in varchar2, p_how_many in number default 10);
end pkg_forecast;
/

create or replace package body pkg_forecast as

    -- creates the predictions and the alerts (analyst only)
    procedure run_forecast(p_username in varchar2) is
        v_user_id number;
        v_first   date;
        v_n       number;      -- number of complete months (12)
        v_best    varchar2(20);
        v_count   number;
    begin
        pkg_security.check_access(p_username, 'run_forecast');

        select user_id into v_user_id from app_users where username = p_username;
        select min(sales_month), max(month_no) into v_first, v_n from v_demand_series;

        -- start again with an empty forecast
        delete from forecast_results;

        -- months n-3 .. n are already known (back-test), month n+1 is the next month
        for v_target in v_n - 3 .. v_n + 1 loop

            -- method 1: average of the 3 months before
            insert into forecast_results (product_id, forecast_period, predicted_quantity,
                                          method_used, created_at, actual_quantity, created_by)
            select s.product_id,
                   add_months(v_first, v_target - 1),
                   round(avg(s.qty), 0),
                   'moving_avg',
                   sysdate,
                   max(a.qty),
                   v_user_id
            from v_demand_series s
            left join v_demand_series a
                   on a.product_id = s.product_id and a.month_no = v_target
            where s.month_no between v_target - 3 and v_target - 1
            group by s.product_id;

            -- method 2: straight line through the 6 months before
            insert into forecast_results (product_id, forecast_period, predicted_quantity,
                                          method_used, created_at, actual_quantity, created_by)
            select s.product_id,
                   add_months(v_first, v_target - 1),
                   greatest(0, round(regr_intercept(s.qty, s.month_no)
                                     + regr_slope(s.qty, s.month_no) * v_target, 0)),
                   'trend',
                   sysdate,
                   max(a.qty),
                   v_user_id
            from v_demand_series s
            left join v_demand_series a
                   on a.product_id = s.product_id and a.month_no = v_target
            where s.month_no between v_target - 6 and v_target - 1
            group by s.product_id;

        end loop;

        -- the better method is the one with the smaller average error
        select method_used into v_best
        from (select method_used
              from forecast_results
              where actual_quantity is not null
              group by method_used
              order by avg(abs(predicted_quantity - actual_quantity)))
        where rownum   = 1;

                  -- warn when the next month is expected to rise or drop by more than
        -- the percentage in pkg_rules (now 50)
        delete from alerts where alert_type in ('demand_rise', 'demand_drop');

        insert into alerts (alert_type, product_id, message)
        select case when f.predicted_quantity > s.qty * (1 + pkg_rules.c_forecast_change_pct / 100)
                    then 'demand_rise' else 'demand_drop' end,
               f.product_id,
               p.stock_code || ' ' || substr(p.description, 1, 30) || ': ' ||
               to_char(f.forecast_period, 'mon yyyy') || ' forecast is ' ||
               f.predicted_quantity || ' units, last month was ' || s.qty
        from forecast_results f
        join products p on p.product_id = f.product_id
        join v_demand_series s on s.product_id = f.product_id and s.month_no = v_n
        where f.actual_quantity is null
          and f.method_used = v_best
          and s.qty > 0
          and (f.predicted_quantity > s.qty * (1 + pkg_rules.c_forecast_change_pct / 100)
               or f.predicted_quantity < s.qty * (1 - pkg_rules.c_forecast_change_pct / 100));
        v_count := sql%rowcount;  

        commit;
        dbms_output.put_line('forecast saved. better method: ' || v_best);
        dbms_output.put_line('alerts created: ' || v_count);
    end run_forecast;

    -- compares the two methods on the months we already know
    procedure show_forecast_accuracy(p_username in varchar2) is
        v_best varchar2(20);
    begin
        pkg_security.check_access(p_username, 'view_forecasts');

        dbms_output.put_line('how close was each method? (months we already know)');
        dbms_output.put_line(rpad('-', 50, '-'));
        dbms_output.put_line(rpad('method', 14) || lpad('tested', 8) ||
                             lpad('avg real', 14) || lpad('avg error', 14));
        for x in (select method_used,
                         count(*) as tested,
                         round(avg(actual_quantity)) as avg_real,
                         round(avg(abs(predicted_quantity - actual_quantity))) as avg_error
                  from forecast_results
                  where actual_quantity is not null
                  group by method_used
                  order by avg_error) loop
            dbms_output.put_line(rpad(x.method_used, 14) || lpad(x.tested, 8) ||
                                 lpad(to_char(x.avg_real, 'fm999,990'), 14) ||
                                 lpad(to_char(x.avg_error, 'fm999,990'), 14));
            if v_best is null then v_best := x.method_used; end if;
        end loop;

        if v_best is null then
            dbms_output.put_line('there is no forecast yet.');
        else
            dbms_output.put_line('the better method is ' || v_best || ' (smaller average error).');
        end if;
    end show_forecast_accuracy;

    -- shows the expected demand for the next month
    procedure show_forecast(p_username in varchar2, p_how_many in number default 10) is
        v_month date;
    begin
        pkg_security.check_access(p_username, 'view_forecasts');

        select min(forecast_period) into v_month
        from forecast_results
        where actual_quantity is null;

        if v_month is null then
            raise_application_error(-20040,
                'there is no forecast yet. an analyst must run pkg_forecast.run_forecast first.');
        end if;

        dbms_output.put_line('expected demand for ' || to_char(v_month, 'mon yyyy'));
        dbms_output.put_line(rpad('-', 76, '-'));
        dbms_output.put_line(rpad('code', 8) || rpad('product', 26) || lpad('last month', 12) ||
                             lpad('moving_avg', 15) || lpad('trend', 15));
        for x in (select p.stock_code,
                         substr(p.description, 1, 24) as description,
                         s.qty as last_month,
                         max(case when f.method_used = 'moving_avg' then f.predicted_quantity end) as moving_avg,
                         max(case when f.method_used = 'trend' then f.predicted_quantity end) as trend
                  from forecast_results f
                  join products p on p.product_id = f.product_id
                  join v_demand_series s on s.product_id = f.product_id
                       and s.month_no = (select max(month_no) from v_demand_series)
                  where f.actual_quantity is null
                  group by p.stock_code, p.description, s.qty
                  order by moving_avg desc
                  fetch first p_how_many rows only) loop
            dbms_output.put_line(rpad(x.stock_code, 8) || rpad(x.description, 26) ||
                                 lpad(to_char(x.last_month, 'fm999,990'), 12) ||
                                 lpad(to_char(x.moving_avg, 'fm999,990'), 15) ||
                                 lpad(to_char(x.trend, 'fm999,990'), 15));
        end loop;
    end show_forecast;

end pkg_forecast;
/

-- ---------------------------------------------------------------
-- tests
-- ---------------------------------------------------------------
set serveroutput on

-- test 1: the analyst runs the forecast
begin
    pkg_forecast.run_forecast('analyst_grace');
exception
    when others then dbms_output.put_line('test 1 error: ' || sqlerrm);
end;
/

-- test 2: which method was closer to the real months?
begin
    pkg_forecast.show_forecast_accuracy('analyst_grace');
exception
    when others then dbms_output.put_line('test 2 error: ' || sqlerrm);
end;
/

-- test 3: the sales manager sees the expected demand for the next month
begin
    pkg_forecast.show_forecast('manager_david', 10);
exception
    when others then dbms_output.put_line('test 3 error: ' || sqlerrm);
end;
/

-- test 4: a sales manager is not allowed to run the forecast
begin
    pkg_forecast.run_forecast('manager_david');
exception
    when others then dbms_output.put_line('test 4 blocked: ' || sqlerrm);
end;
/

-- the alerts created by the forecast
select alert_type, message from alerts where alert_type like 'demand%';