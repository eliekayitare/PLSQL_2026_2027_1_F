-- Read-only demonstration queries. Run as owner AFTER the scheduler processes a real feed file.
SET LINESIZE 200
SELECT table_name,COUNT(CASE WHEN constraint_type='P' THEN 1 END) pk,
 COUNT(CASE WHEN constraint_type='R' THEN 1 END) fk,COUNT(CASE WHEN constraint_type='C' THEN 1 END) ck
 FROM user_constraints GROUP BY table_name ORDER BY table_name;
SELECT object_name,object_type,status FROM user_objects WHERE object_type IN ('PACKAGE','PACKAGE BODY','TRIGGER','VIEW') ORDER BY object_type,object_name;
SELECT name,type,line,position,text FROM user_errors ORDER BY name,sequence;
SELECT job_name,enabled,state,last_start_date,next_run_date FROM user_scheduler_jobs WHERE job_name='FLIGHT_PIPELINE_JOB';
SELECT log_date,status,actual_start_date,run_duration,additional_info FROM user_scheduler_job_run_details WHERE job_name='FLIGHT_PIPELINE_JOB' ORDER BY log_date DESC FETCH FIRST 10 ROWS ONLY;
SELECT * FROM v_pipeline_health ORDER BY file_id DESC FETCH FIRST 10 ROWS ONLY;
SELECT reason,COUNT(*) FROM flight_rejects GROUP BY reason ORDER BY 2 DESC;
SELECT * FROM delay_alerts ORDER BY alert_id DESC FETCH FIRST 10 ROWS ONLY;
SELECT * FROM audit_log ORDER BY audit_id DESC FETCH FIRST 15 ROWS ONLY;
SELECT * FROM pipeline_alerts ORDER BY alert_id DESC FETCH FIRST 10 ROWS ONLY;
SELECT * FROM v_flights_by_date ORDER BY operation_date;
SELECT * FROM v_status_summary ORDER BY operation_date,status;
SELECT * FROM v_flights_by_aircraft ORDER BY operation_date,aircraft_registration;
SELECT * FROM v_busiest_routes ORDER BY operation_date,scheduled_flights DESC;
SELECT * FROM v_service_performance ORDER BY operation_date,service_label;
