CREATE OR REPLACE TRIGGER trg_delay_alert
AFTER INSERT OR UPDATE OF status ON clean_flights FOR EACH ROW
BEGIN
 IF :NEW.status='DELAYED' AND (INSERTING OR :OLD.status<>'DELAYED') THEN
   INSERT INTO delay_alerts(flight_id,file_id,delay_minutes) VALUES(:NEW.flight_id,:NEW.last_file_id,:NEW.delay_minutes);
 END IF;
END;
/
CREATE OR REPLACE TRIGGER trg_flight_audit
AFTER INSERT OR UPDATE ON clean_flights FOR EACH ROW
DECLARE
 PROCEDURE log_change(p_field VARCHAR2,p_old VARCHAR2,p_new VARCHAR2) IS
 BEGIN
   IF (p_old IS NULL AND p_new IS NOT NULL) OR (p_old IS NOT NULL AND p_new IS NULL) OR p_old<>p_new THEN
     INSERT INTO audit_log(flight_id,file_id,field_name,old_value,new_value,changed_by)
       VALUES(:NEW.flight_id,:NEW.last_file_id,p_field,p_old,p_new,SYS_CONTEXT('USERENV','SESSION_USER'));
   END IF;
 END;
BEGIN
 log_change('STATUS',:OLD.status,:NEW.status);
 log_change('OUT_TIME',TO_CHAR(:OLD.out_time,'YYYY-MM-DD HH24:MI'),TO_CHAR(:NEW.out_time,'YYYY-MM-DD HH24:MI'));
 log_change('OFF_TIME',TO_CHAR(:OLD.off_time,'YYYY-MM-DD HH24:MI'),TO_CHAR(:NEW.off_time,'YYYY-MM-DD HH24:MI'));
 log_change('ON_TIME',TO_CHAR(:OLD.on_time,'YYYY-MM-DD HH24:MI'),TO_CHAR(:NEW.on_time,'YYYY-MM-DD HH24:MI'));
 log_change('IN_TIME',TO_CHAR(:OLD.in_time,'YYYY-MM-DD HH24:MI'),TO_CHAR(:NEW.in_time,'YYYY-MM-DD HH24:MI'));
 log_change('ETD_ATD',TO_CHAR(:OLD.etd_atd,'YYYY-MM-DD HH24:MI'),TO_CHAR(:NEW.etd_atd,'YYYY-MM-DD HH24:MI'));
 log_change('ETA_ATA',TO_CHAR(:OLD.eta_ata,'YYYY-MM-DD HH24:MI'),TO_CHAR(:NEW.eta_ata,'YYYY-MM-DD HH24:MI'));
END;
/
CREATE OR REPLACE TRIGGER trg_pipeline_alert
AFTER UPDATE OF status ON file_log FOR EACH ROW
BEGIN
 IF :NEW.status='FAILED' AND :OLD.status<>'FAILED' THEN
   INSERT INTO pipeline_alerts(file_id,message) VALUES(:NEW.file_id,NVL(:NEW.error_message,'Unknown failure'));
 END IF;
END;
/
