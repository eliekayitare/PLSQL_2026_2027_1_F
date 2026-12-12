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