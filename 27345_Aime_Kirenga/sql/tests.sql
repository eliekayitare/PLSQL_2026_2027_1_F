EXEC pkg_airq.acknowledge_alert(3, 1);
EXEC pkg_airq.acknowledge_alert(4, 99);
EXEC pkg_airq.acknowledge_alert(4, 1);
EXEC pkg_airq.acknowledge_alert(4, 1);
EXEC pkg_airq.close_alert(4, 1, '   ');
EXEC pkg_airq.close_alert(4, 1, 'SMS sent to schools; outdoor sports suspended for 24h.');
EXEC pkg_airq.close_alert(4, 1, 'Trying to change a closed alert');
UPDATE alerts SET status = 'OPEN' WHERE alert_id = 1;

SELECT alert_id, status, acknowledged_by, acknowledged_at,
       closed_by, closed_at, action_note
FROM   alerts ORDER BY alert_id;




ALTER TRIGGER trg_audit_thresholds    COMPILE;
ALTER TRIGGER trg_audit_users         COMPILE;
ALTER TRIGGER trg_audit_alerts        COMPILE;
ALTER TRIGGER trg_audit_advisories    COMPILE;
ALTER TRIGGER trg_audit_subscriptions COMPILE;




SELECT object_name, object_type, status
FROM   user_objects
WHERE  status = 'INVALID';











EXEC pkg_airq.set_threshold(1, 'SENSITIVE', 90);
EXEC pkg_airq.set_threshold(1, 'SENSITIVE', 100);
EXEC pkg_airq.set_user_active(1, 7, 'Y');
EXEC pkg_airq.set_user_active(1, 7, 'N');
EXEC pkg_airq.acknowledge_alert(4, 2);
EXEC pkg_airq.publish_advisory(4, 'Rubavu', 'Unhealthy', 'Avoid outdoor exercise until AQI drops.', 12);
EXEC pkg_airq.unsubscribe(6, 'Rubavu');
EXEC pkg_airq.subscribe(6, 'Rubavu');

SELECT a.changed_at, a.table_name, a.record_id, a.action, a.details,
       a.old_value, a.new_value, u.full_name AS done_by, a.db_user
FROM   audit_log a
LEFT JOIN app_users u ON u.user_id = a.app_user_id
ORDER  BY a.audit_id;














SET SERVEROUTPUT ON
EXEC pkg_airq.help;
EXEC pkg_airq.show_district_air(5, 'Rubavu');
EXEC pkg_airq.my_notifications(5);
EXEC pkg_airq.my_notifications(5);
EXEC pkg_airq.my_alerts(4);
EXEC pkg_airq.add_reading(2, 'Rubavu', '2026-12-11 10:00', 130, 95, 172);
EXEC pkg_airq.add_reading(2, 'Rubavu', '2026-12-11 10:00', 130, 95, 172);
EXEC pkg_airq.add_reading(2, 'Rubavu', '2030-01-01 10:00', 50, 30, 60);
EXEC pkg_airq.my_alerts(4);
EXEC pkg_airq.data_quality_report(2);
EXEC pkg_airq.list_users(1);
EXEC pkg_airq.view_history(1, 10);
EXEC pkg_airq.list_users(5);



SELECT object_name, object_type FROM user_objects WHERE status = 'INVALID';






SELECT * FROM v_q1_unhealthy_hours ORDER BY unhealthy_hours DESC FETCH FIRST 5 ROWS ONLY;

SELECT * FROM v_q2_hourly_pm25
WHERE  district_name IN ('Nyarugenge', 'Rusizi') AND hour_of_day IN (0, 6, 12, 18, 21)
ORDER  BY district_name, hour_of_day;

SELECT month_name, ROUND(AVG(avg_pm2_5), 1) AS rwanda_avg
FROM   v_q3_monthly_pm25 GROUP BY month_num, month_name ORDER BY month_num;

SELECT year, ROUND(AVG(avg_pm2_5), 2) AS rwanda_avg
FROM   v_q5_yearly_trend GROUP BY year ORDER BY year;


SELECT object_name, object_type FROM user_objects WHERE status = 'INVALID';


SET SERVEROUTPUT ON
EXEC pkg_airq.load_predictions(5);
EXEC pkg_airq.load_predictions(2);
EXEC pkg_airq.show_district_air(5, 'Nyarugenge');
EXEC pkg_airq.show_district_air(5, 'Rusizi');






SET SERVEROUTPUT ON SIZE UNLIMITED
EXEC pkg_ai.ask(5, 'Which district had the most unhealthy hours in the last 12 months?');
EXEC pkg_ai.ask(5, 'What is the air quality forecast for Nyarugenge tomorrow?');
EXEC pkg_ai.ask(3, 'Which month has the worst air in Rwanda?');
EXEC pkg_ai.ask(5, 'What is the population of Kigali?');
EXEC pkg_ai.ask(1, 'Delete all readings for Rubavu.');
EXEC pkg_ai.ask(7, 'Is the air good today?');



EXEC pkg_ai.ask(5, 'Which district had the most unhealthy hours in the last 12 months?');
EXEC pkg_ai.ask(3, 'Which month has the worst air in Rwanda?');
EXEC pkg_ai.ask(5, 'What time of day is the air dirtiest in Kigali?');


EXEC pkg_ai.ask(5, 'What time of day is the air dirtiest in Kigali?');