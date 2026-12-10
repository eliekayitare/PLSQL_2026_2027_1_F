-- ==========================================
-- Project: RwandaHire
-- Author: Muyango Hirwa Herve
-- Student ID: 29276
-- Script: 09_prediction_pkg.sql
-- Purpose: Compare prediction methods and forecast skill demand
-- ==========================================

set serveroutput on size unlimited
whenever sqlerror exit sql.sqlcode rollback
create or replace package prediction_pkg authid definer as
procedure run_forecast;
end prediction_pkg;
/
create or replace package body prediction_pkg as
c_forecast_period constant date := date '2024-01-01';
c_window constant pls_integer := 3;
type t_series is table of number index by pls_integer;
-- Keep predictions between 0% and 100%
function valid_share(p_value number) return number is
begin
return greatest(0,least(1,p_value));
end valid_share;
-- METHOD 1: Moving Average
function moving_average(p_values t_series,p_n pls_integer) return number is
v_total number := 0;
begin
for i in p_n-c_window+1..p_n loop
v_total := v_total+p_values(i);
end loop;
return valid_share(v_total/c_window);
end moving_average;
-- METHOD 2: Linear Regression
function linear_regression(p_values t_series,p_n pls_integer) return number is
v_sum_x number := 0;
v_sum_y number := 0;
v_sum_xy number := 0;
v_sum_x2 number := 0;
v_slope number;
v_intercept number;
begin
for i in 1..p_n loop
v_sum_x := v_sum_x+i;
v_sum_y := v_sum_y+p_values(i);
v_sum_xy := v_sum_xy+(i*p_values(i));
v_sum_x2 := v_sum_x2+(i*i);
end loop;
v_slope := (p_n*v_sum_xy-v_sum_x*v_sum_y)/(p_n*v_sum_x2-v_sum_x*v_sum_x);
v_intercept := (v_sum_y-v_slope*v_sum_x)/p_n;
return valid_share(v_intercept+v_slope*(p_n+1));
end linear_regression;
-- Store prediction results without creating duplicates
procedure save_result(p_skill_id number,p_method varchar2,p_forecast number,p_mae number,p_selected char) is
begin
merge into skill_predictions p
using (select p_skill_id as skill_id,c_forecast_period as forecast_period,p_method as method,round(p_forecast,6) as predicted_share,round(p_mae,6) as test_mae,p_selected as selected_method from dual) s
on (p.skill_id=s.skill_id and p.forecast_period=s.forecast_period and p.method=s.method)
when matched then update set p.predicted_share=s.predicted_share,p.test_mae=s.test_mae,p.selected_method=s.selected_method,p.created_at=systimestamp where p.predicted_share<>s.predicted_share or p.test_mae<>s.test_mae or p.selected_method<>s.selected_method
when not matched then insert (skill_id,forecast_period,method,predicted_share,test_mae,selected_method) values(s.skill_id,s.forecast_period,s.method,s.predicted_share,s.test_mae,s.selected_method);
end save_result;
-- Compare forecasting methods
procedure run_forecast is
v_values t_series;
v_test t_series;
v_n pls_integer;
v_ma_error number;
v_lr_error number;
v_ma_forecast number;
v_lr_forecast number;
v_selected varchar2(30);
v_ma_selected char(1);
v_lr_selected char(1);
v_processed number := 0;
begin
if sys_context('USERENV','SESSION_USER')<>'RWANDAHIRE' then
raise_application_error(-20401,'Only the database owner can generate predictions.');
end if;
-- Verify both algorithms with known test values
v_test(1) := 0.10;
v_test(2) := 0.20;
v_test(3) := 0.30;
if abs(moving_average(v_test,3)-0.20)>0.000001 or abs(linear_regression(v_test,3)-0.40)>0.000001 then
raise_application_error(-20402,'Prediction algorithm validation failed.');
end if;
dbms_output.put_line('ALGORITHM VALIDATION: PASS');
dbms_output.put_line('========================================');
dbms_output.put_line('RWANDAHIRE SKILL DEMAND PREDICTION');
dbms_output.put_line('========================================');
for r in (select skill_id,skill_name from skills where skill_kind='TECHNICAL' and skill_name in ('sql','python','excel') order by skill_name) loop
v_values.delete;
v_n := 0;
v_ma_error := 0;
v_lr_error := 0;
-- Retrieve twelve monthly observations from analytical views
for m in (select t.month_start,nvl(s.postings_with_skill,0)/nullif(t.jobs_with_skills,0) as skill_share from v_historical_monthly_totals t left join v_historical_skill_counts s on s.month_start=t.month_start and s.skill_id=r.skill_id order by t.month_start) loop
v_n := v_n+1;
if m.month_start<>add_months(date '2023-01-01',v_n-1) or m.skill_share is null or m.skill_share<0 or m.skill_share>1 then
raise_application_error(-20403,'Missing or invalid monthly observation.');
end if;
v_values(v_n) := m.skill_share;
end loop;
if v_n<>12 then
raise_application_error(-20404,'Twelve monthly observations are required.');
end if;
-- Test both methods on October, November and December
for i in 10..12 loop
v_ma_forecast := moving_average(v_values,i-1);
v_lr_forecast := linear_regression(v_values,i-1);
v_ma_error := v_ma_error+abs(v_values(i)-v_ma_forecast);
v_lr_error := v_lr_error+abs(v_values(i)-v_lr_forecast);
end loop;
-- Calculate Mean Absolute Error
v_ma_error := round(v_ma_error/3,6);
v_lr_error := round(v_lr_error/3,6);
-- Forecast January 2024 using all twelve observations
v_ma_forecast := moving_average(v_values,12);
v_lr_forecast := linear_regression(v_values,12);
-- Select the method with the smallest error
if v_ma_error<=v_lr_error then
v_selected := 'MOVING_AVERAGE';
v_ma_selected := 'Y';
v_lr_selected := 'N';
else
v_selected := 'LINEAR_REGRESSION';
v_ma_selected := 'N';
v_lr_selected := 'Y';
end if;
-- Remove an outdated method selection if necessary
update skill_predictions set selected_method='N' where skill_id=r.skill_id and forecast_period=c_forecast_period and selected_method='Y' and method<>v_selected;
-- Save both methods
save_result(r.skill_id,'MOVING_AVERAGE',v_ma_forecast,v_ma_error,v_ma_selected);
save_result(r.skill_id,'LINEAR_REGRESSION',v_lr_forecast,v_lr_error,v_lr_selected);
v_processed := v_processed+1;
-- Display comparison results
dbms_output.put_line('SKILL: '||upper(r.skill_name));
dbms_output.put_line('HISTORICAL OBSERVATIONS: '||v_n);
dbms_output.put_line('MOVING AVERAGE FORECAST: '||round(v_ma_forecast*100,2)||'%');
dbms_output.put_line('MOVING AVERAGE MAE: '||round(v_ma_error*100,4)||' percentage points');
dbms_output.put_line('LINEAR REGRESSION FORECAST: '||round(v_lr_forecast*100,2)||'%');
dbms_output.put_line('LINEAR REGRESSION MAE: '||round(v_lr_error*100,4)||' percentage points');
dbms_output.put_line('SELECTED METHOD: '||v_selected);
dbms_output.put_line('----------------------------------------');
end loop;
if v_processed<>3 then
raise_application_error(-20405,'Not all three required skills were processed.');
end if;
dbms_output.put_line('SKILLS PROCESSED: '||v_processed);
dbms_output.put_line('PREDICTION RECORDS GENERATED OR VERIFIED: '||v_processed*2);
dbms_output.put_line('FORECAST PERIOD: JANUARY 2024');
dbms_output.put_line('PREDICTION COMPLETED SUCCESSFULLY');
end run_forecast;
end prediction_pkg;
/
show errors package prediction_pkg
show errors package body prediction_pkg
select object_name,object_type,status from user_objects where object_name='PREDICTION_PKG';


-- Generate and verify prediction results
declare
v_valid number;
begin
prediction_pkg.run_forecast;
select count(*) into v_valid from (select p.skill_id from skill_predictions p join skills s on s.skill_id=p.skill_id where p.forecast_period=date '2024-01-01' and s.skill_kind='TECHNICAL' and s.skill_name in ('sql','python','excel') group by p.skill_id having count(*)=2 and sum(case when p.selected_method='Y' then 1 else 0 end)=1 and min(case when p.selected_method='Y' then p.test_mae end)=min(p.test_mae));
if v_valid<>3 then
raise_application_error(-20406,'Prediction method selection failed.');
end if;
dbms_output.put_line('METHOD SELECTION VERIFICATION: PASS');
commit;
exception
when others then
rollback;
raise;
end;
/

-- Verify prediction results

select upper(s.skill_name) as skill_name,p.method,round(p.predicted_share*100,2) as forecast_percentage,round(p.test_mae*100,4) as mae,p.selected_method from skill_predictions p join skills s on s.skill_id=p.skill_id where p.forecast_period=date '2024-01-01' order by s.skill_name,p.test_mae,p.method;
select skill_name,forecast_period,method,predicted_percentage,round(test_mae*100,4) as mae from v_selected_predictions order by predicted_percentage desc;
select notification_type,count(*) as total from notifications where notification_type='SKILL_DEMAND' group by notification_type;
select user_id,message,created_at from notifications where notification_type='SKILL_DEMAND' order by notification_id desc fetch first 5 rows only;