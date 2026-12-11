-- 06b_forecast.sql : weekly withdrawal forecast (package pkg_forecast)


create or replace package pkg_forecast as

    --error code: 20501 the forecast has not yet been built
    e_no_forecast exception; pragma exception_init(e_no_forecast, -20501);

    procedure pr_build_forecast(p_user varchar2);
    function fn_mae(p_user varchar2) return sys_refcursor;
    function fn_series(p_user varchar2, p_course_pres_id number) return sys_refcursor;
    function fn_warning(p_user varchar2, p_course_pres_id number) return sys_refcursor;
end pkg_forecast;
/



create or replace package body pkg_forecast as

    -- The present week is as_of_day / 7: the same present day the risk score uses

    function fn_as_of_week return number is
        v_day number;
    begin
        select setting_value into v_day from risk_settings where setting_name = 'as_of_day';
        return floor(v_day / 7);
    end fn_as_of_week;

    -- The method with the lower mean absolute error over the backtest weeks (5 to the present week)

    function fn_best_method return varchar2 is
        v_week number := fn_as_of_week;
        v_ma number;
        v_tr number;
    begin
        select avg(abs(forecast_moving_avg - actual_withdrawals)),
                avg(abs(forecast_trend - actual_withdrawals))
        into v_ma, v_tr
        from withdrawal_forecast
        where week_no between 5 and v_week
            and forecast_moving_avg is not null and forecast_trend is not null;
        if v_ma is null then
            raise_application_error(-20501, 'The forecast has not been built yet: run pr_build forecast first');
        end if;

        return case when v_tr < v_ma then 'TREND' else 'MOVING_AVG' end;
    end fn_best_method;

    -- Rebuilds the whole table: actual weekly withdrawals, the backtest forecasts and the next 4 weeks

    procedure pr_build_forecast(p_user varchar2) is 
        v_week number;
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN,TEACHER');
        v_week := fn_as_of_week;
        delete from withdrawal_forecast;

        -- 1. actual withdrawals per presentation and week (unregistering on day 0 or later)
        insert into withdrawal_forecast(course_pres_id, week_no, actual_withdrawals)
        select cp.course_pres_id, w.week_no, count(e.student_id)
        from course_presentations cp
        join (select level - 1 as week_no from dual connect by level <= 60) w
            on w.week_no <= floor(cp.length_days / 7)
        left join enrollments e 
             on e.course_pres_id = cp.course_pres_id
             and e.unreg_day >= 0 and floor(e.unreg_day / 7) = week_no
        group by cp.course_pres_id, w.week_no;


        -- 2.backtest: each week from 5 to the present is forecast using only the weeks before it.
        -- Moving average = mean of the 3 weeks before. Trend = least-squares line through up to 8 weeks before 

        merge into withdrawal_forecast w 
        using (
            select course_pres_id, week_no,
                avg(actual_withdrawals) over (partition by course_pres_id order by week_no rows between 3 preceding and 1 preceding) as ma,
                regr_slope(actual_withdrawals, week_no) over (partition by course_pres_id order by week_no rows between 8 preceding and 1 preceding) as slope,
                regr_intercept(actual_withdrawals, week_no) over (partition by course_pres_id order by week_no rows between 8 preceding and 1 preceding) as icpt
            from withdrawal_forecast
        ) x 
        on (w.course_pres_id = x.course_pres_id and w.week_no = x.week_no)
        when matched then update set 
            w.forecast_moving_avg = round(x.ma, 2),
            w.forecast_trend = round(greatest(0, x.icpt + x.slope * x.week_no), 2)
            where w.week_no between 5 and v_week;
        
        -- 3. the next  4 weeks: one forecast from the weeks up to the present extend forward

        merge into withdrawal_forecast w
        using (
            select course_pres_id,
             avg(case when week_no >= v_week - 2 then actual_withdrawals end) as ma,
             regr_slope(actual_withdrawals, week_no) as slope,
             regr_intercept(actual_withdrawals, week_no) as icpt 
            from withdrawal_forecast
            where week_no between v_week - 7 and v_week
            group by course_pres_id
        ) x
        on (w.course_pres_id = x.course_pres_id)
        when matched then update set
            w.forecast_moving_avg = round(x.ma, 2),
            w.forecast_trend = round(greatest(0, x.icpt + x.slope * w.week_no), 2)
            where w.week_no between v_week + 1 and v_week + 4;
        
        insert into audit_log(user_id, action_type, table_name, details)
        values(pkg_security.fn_user_id(p_user), 'FLAG', 'WITHDRAWL_FORECAST', 'Forecast built as of week  ' || v_week);
    end pr_build_forecast;



    -- Error of each method over the backtest week, and and which one the warning uses

    function fn_mae(p_user varchar2) return sys_refcursor is
        v_rc sys_refcursor;
        v_week number := fn_as_of_week;
        v_best varchar2(12);
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN,TEACHER');
        v_best := fn_best_method;

        open v_rc for 
            select 'MOVING_AVG' as method,
                round(avg(abs(forecast_moving_avg - actual_withdrawals)), 3) as mae,
                count(*) as forecasts,
                case when v_best = 'MOVING_AVG' then 'Y' else 'N' end as used 
            from withdrawal_forecast
            where week_no between 5 and v_week
                and forecast_moving_avg is not null and forecast_trend is not null
            union all select 'TREND',
                round(avg(abs(forecast_trend - actual_withdrawals)), 3),
                count(*),
                case when v_best = 'TREND' then 'Y' else 'N' end 
            from withdrawal_forecast
            where week_no between 5 and v_week
                and forecast_moving_avg is not null and forecast_trend is not null;
        return v_rc;
    end fn_mae;
    
    
    -- The chart data of one presentation: history, backtest forecasts and the next 4 weeks.
    -- phase: FUTUE for the weeks after the present day (their actual value is only for "what really happened")

    function fn_series(p_user varchar2, p_course_pres_id number) return sys_refcursor is
        v_rc sys_refcursor;
        v_week number := fn_as_of_week;
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN,TEACHER');
        open v_rc for
            select week_no, actual_withdrawals, forecast_moving_avg, forecast_trend,
                   case when week_no > v_week then 'FUTURE' else 'HISTORY' end as phase
            from withdrawal_forecast
            where course_pres_id = p_course_pres_id and week_no <= v_week + 4
            order by week_no;
        return v_rc;
    end fn_series;

    -- The warning: compares the forecast of the next 4 weeks with the last 4 actual weeks
    function fn_warning(p_user varchar2, p_course_pres_id number) return sys_refcursor is
        v_rc sys_refcursor;
        v_week number := fn_as_of_week;
        v_best varchar2(12);
        v_last4 number;
        v_next4 number;
        v_pct number;
        v_limit number;
        v_warn varchar2(1);
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN,TEACHER');
        v_best := fn_best_method;
        select setting_value into v_limit from risk_settings where setting_name = 'warn_rise_pct';

        select sum(actual_withdrawals) into v_last4
        from withdrawal_forecast
        where course_pres_id = p_course_pres_id and week_no between v_week - 3 and v_week;

        select sum(case when v_best = 'TREND' then forecast_trend else forecast_moving_avg end) into v_next4
        from withdrawal_forecast
        where course_pres_id = p_course_pres_id and week_no between v_week + 1 and v_week + 4;

        if v_last4 is null or v_next4 is null then
            raise_application_error(-20501, 'No forecast for this presentation: run pr_build_forecast first');
        end if;
        v_pct := case when v_last4 > 0 then round(100 * (v_next4 - v_last4) / v_last4, 1) end;
        v_warn := case when v_pct is not null and v_pct > v_limit then 'Y' else 'N' end;

        open v_rc for
            select p_course_pres_id as course_pres_id, v_best as method, v_last4 as last4_actual,
                   round(v_next4, 1) as next4_forecast, v_pct as change_pct, v_warn as warning,
                   case when v_warn = 'Y' then 'Rising withdrawals expected: act on the HIGH-risk students'
                        else 'No rise expected' end as message,
                   (select count(*)
                      from risk_flags f
                      join enrollments e on e.enrolment_id = f.enrolment_id
                     where e.course_pres_id = p_course_pres_id and f.risk_level = 'HIGH') as high_risk_active
            from dual;
        return v_rc;
    end fn_warning;

end pkg_forecast;
/

select name, type, line, text from user_errors order by name, sequence;   -- expect no rows


-- Tests
begin
    pkg_forecast.pr_build_forecast('admin');
end;
/
commit;

var rc refcursor
var cp number

exec :rc := pkg_forecast.fn_mae('teacher1')
print rc

begin
    select course_pres_id into :cp from (
        select course_pres_id from withdrawal_forecast
        group by course_pres_id order by sum(actual_withdrawals) desc)
    where rownum = 1;
end;
/
exec :rc := pkg_forecast.fn_series('teacher1', :cp)
print rc
exec :rc := pkg_forecast.fn_warning('teacher1', :cp)
print rc