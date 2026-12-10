-- 13_grants.sql
-- run as owner. sets up the security boundary. app can only execute the packages
-- (no direct table access at all), and ai can only select the safe v_ai_/v_q views.
-- this is why the same rules hold no matter how the database is reached.

-- app (the website): execute on every package, nothing else.
grant execute on pkg_auth to app;
grant execute on pkg_station to app;
grant execute on pkg_subscription to app;
grant execute on pkg_reading to app;
grant execute on pkg_alert to app;
grant execute on pkg_threshold to app;
grant execute on pkg_forecast to app;
grant execute on pkg_read to app;

-- ai (the question answerer): select only, and only on the safe views.
grant select on v_ai_readings to ai;
grant select on v_ai_stations to ai;
grant select on v_ai_alerts to ai;
grant select on v_ai_forecast to ai;
grant select on v_q1_city_avg to ai;
grant select on v_q1_station_avg to ai;
grant select on v_q2_monthly to ai;
grant select on v_q3_days_over_limit to ai;
grant select on v_q3_alerts to ai;
grant select on v_q4_city_year to ai;
grant select on v_q5_data_quality to ai;
grant select on v_q6_forecast to ai;


-- quick sanity check that the connection works.
select count(*) from forecast;
