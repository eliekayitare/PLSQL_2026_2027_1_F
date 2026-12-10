-- 18_rules_package.sql


create or replace package pkg_rules as
    -- an alert is created when one sales line has more units than this
    c_large_quantity      constant number := 5000;

    -- an alert is created when the forecast is this many percent
    -- above or below last month's quantity
    c_forecast_change_pct constant number := 50;
end pkg_rules;
/

-- check: shows the two limits
set serveroutput on
begin
    dbms_output.put_line('large quantity limit: ' || pkg_rules.c_large_quantity || ' units');
    dbms_output.put_line('forecast change limit: ' || pkg_rules.c_forecast_change_pct || ' percent');
end;
/