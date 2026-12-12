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