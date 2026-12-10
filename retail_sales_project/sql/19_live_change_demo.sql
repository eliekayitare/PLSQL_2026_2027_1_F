set serveroutput on

-- part 1: the alerts with the current limit (50 percent)
select alert_type, message
from alerts
where alert_type in ('demand_rise', 'demand_drop')
order by alert_type;

-- part 2: change the limit to 30 and recompile the package.
-- this is the only line that changes: c_forecast_change_pct (was 50, now 30)
create or replace package pkg_rules as
    c_large_quantity      constant number := 5000;
    c_forecast_change_pct constant number := 30;
end pkg_rules;
/

-- part 3: run the forecast again and show the new alerts
exec pkg_forecast.run_forecast('analyst_grace');

select alert_type, message
from alerts
where alert_type in ('demand_rise', 'demand_drop')
order by alert_type;

-- part 4: put the limit back to 50 and rerun the forecast (cleans up the demo)
create or replace package pkg_rules as
    c_large_quantity      constant number := 5000;
    c_forecast_change_pct constant number := 50;
end pkg_rules;
/

exec pkg_forecast.run_forecast('analyst_grace');

select alert_type, count(*) as total
from alerts
where alert_type in ('demand_rise', 'demand_drop')
group by alert_type;