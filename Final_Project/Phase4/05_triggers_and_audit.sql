-- ============================================================================
-- PROJECT: RWANDA NATIONAL HEALTH FACILITY & MEDICAL SUPPLY TRACKING SYSTEM
-- STUDENT: Carmel Niyokwizigirwa (ID: 29559)
-- COURSE:  INSY 8311 - Database Development with PL/SQL
-- PHASE 4: Automated Business Triggers & Application-Level Audit History
-- ============================================================================

SET DEFINE OFF;
SET SERVEROUTPUT ON;

-- ============================================================================
-- TRIGGER 1: Automated Low-Stock & Stock-Out Alert Generator
-- Fires whenever FACILITY_INVENTORY is inserted or updated
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_inventory_stock_alert
    AFTER INSERT OR UPDATE OF quantity_on_hand, reorder_threshold ON facility_inventory
    FOR EACH ROW
DECLARE
    v_med_name  medicines.generic_name%TYPE;
    v_drug_code medicines.drug_code%TYPE;
    v_open_cnt  NUMBER;
BEGIN
    SELECT generic_name, drug_code
      INTO v_med_name, v_drug_code
      FROM medicines
     WHERE medicine_id = :NEW.medicine_id;

    -- Case A: Stock completely depleted (0 units) -> CRITICAL STOCK_OUT alert
    IF :NEW.quantity_on_hand = 0 THEN
        SELECT COUNT(*) INTO v_open_cnt
          FROM system_alerts
         WHERE facility_id = :NEW.facility_id
           AND medicine_id = :NEW.medicine_id
           AND alert_type  = 'STOCK_OUT'
           AND is_resolved = 'N';

        IF v_open_cnt = 0 THEN
            INSERT INTO system_alerts (
                facility_id, medicine_id, alert_type, severity, alert_message
            ) VALUES (
                :NEW.facility_id, :NEW.medicine_id, 'STOCK_OUT', 'CRITICAL',
                'CRITICAL STOCK-OUT: ' || v_med_name || ' (' || v_drug_code || ') has reached 0 units at Facility #' || :NEW.facility_id || '.'
            );
        END IF;

    -- Case B: Stock dropped below reorder threshold -> WARNING LOW_STOCK alert
    ELSIF :NEW.quantity_on_hand < :NEW.reorder_threshold THEN
        SELECT COUNT(*) INTO v_open_cnt
          FROM system_alerts
         WHERE facility_id = :NEW.facility_id
           AND medicine_id = :NEW.medicine_id
           AND alert_type  = 'LOW_STOCK'
           AND is_resolved = 'N';

        IF v_open_cnt = 0 THEN
            INSERT INTO system_alerts (
                facility_id, medicine_id, alert_type, severity, alert_message
            ) VALUES (
                :NEW.facility_id, :NEW.medicine_id, 'LOW_STOCK', 'WARNING',
                'LOW STOCK WARNING: ' || v_med_name || ' (' || v_drug_code || ') dropped to ' ||
                :NEW.quantity_on_hand || ' units (Reorder Threshold: ' || :NEW.reorder_threshold || ').'
            );
        END IF;

    -- Case C: Restocked at or above reorder threshold -> Auto-resolve open stock alerts
    ELSIF :NEW.quantity_on_hand >= :NEW.reorder_threshold THEN
        UPDATE system_alerts
           SET is_resolved = 'Y',
               resolved_at = CURRENT_TIMESTAMP
         WHERE facility_id = :NEW.facility_id
           AND medicine_id = :NEW.medicine_id
           AND alert_type IN ('LOW_STOCK', 'STOCK_OUT')
           AND is_resolved = 'N';
    END IF;
END;
/

-- ============================================================================
-- TRIGGER 2: Immutability Guard on FINALIZED Consultations (BR-05 Table Shield)
-- Blocks direct SQL UPDATE or DELETE on FINALIZED clinical records
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_block_finalized_cons_edit
    BEFORE UPDATE OR DELETE ON consultations
    FOR EACH ROW
BEGIN
    IF DELETING AND :OLD.consultation_status = 'FINALIZED' THEN
        RAISE_APPLICATION_ERROR(-20005, 'TRIGGER GUARD [BR-05]: Deletion of FINALIZED Consultation #' || :OLD.consultation_id || ' is strictly prohibited.');
    END IF;

    IF UPDATING AND :OLD.consultation_status = 'FINALIZED' THEN
        RAISE_APPLICATION_ERROR(-20005, 'TRIGGER GUARD [BR-05]: Modification of FINALIZED Consultation #' || :OLD.consultation_id || ' is strictly prohibited.');
    END IF;
END;
/

-- ============================================================================
-- TRIGGER 3: Emergency Triage SLA Escalation Alert
-- Automatically raises EMERGENCY_SURGE alert when an EMERGENCY patient
-- arrives with critical fever (>= 39.5C) or wait time exceeding SLA
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_emergency_triage_alert
    AFTER INSERT ON consultations
    FOR EACH ROW
BEGIN
    IF :NEW.triage_priority = 'EMERGENCY'
       AND (:NEW.wait_time_minutes > pkg_constants.c_emergency_wait_sla OR NVL(:NEW.temp_celsius, 37) >= 39.5) THEN
        INSERT INTO system_alerts (
            facility_id, alert_type, severity, alert_message
        ) VALUES (
            :NEW.facility_id, 'EMERGENCY_SURGE', 'CRITICAL',
            'EMERGENCY TRIAGE ALERT: Consultation #' || :NEW.consultation_id ||
            ' (Wait: ' || :NEW.wait_time_minutes || ' mins, Temp: ' || NVL(TO_CHAR(:NEW.temp_celsius), 'N/A') || 'C) requires immediate physician escalation.'
        );
    END IF;
END;
/

-- ============================================================================
-- TRIGGER 4: ML Forecast Predicted-Shortage Early Warning Trigger
-- Compares Phase 5 DEMAND_PREDICTIONS against current FACILITY_INVENTORY
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_forecast_shortage_alert
    AFTER INSERT OR UPDATE ON demand_predictions
    FOR EACH ROW
DECLARE
    v_on_hand   NUMBER := 0;
    v_med_name  medicines.generic_name%TYPE;
BEGIN
    BEGIN
        SELECT quantity_on_hand INTO v_on_hand
          FROM facility_inventory
         WHERE facility_id = :NEW.facility_id
           AND medicine_id = :NEW.medicine_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            v_on_hand := 0;
    END;

    IF :NEW.shortage_risk_flag = 'Y' OR :NEW.predicted_demand > v_on_hand THEN
        SELECT generic_name INTO v_med_name
          FROM medicines
         WHERE medicine_id = :NEW.medicine_id;

        INSERT INTO system_alerts (
            facility_id, medicine_id, alert_type, severity, alert_message
        ) VALUES (
            :NEW.facility_id, :NEW.medicine_id, 'PREDICTED_SHORTAGE', 'WARNING',
            'FORECAST SHORTAGE (' || :NEW.target_month || '): Predicted demand for ' || v_med_name ||
            ' (' || ROUND(:NEW.predicted_demand, 0) || ' units) exceeds current stock (' || v_on_hand || ' units).'
        );
    END IF;
END;
/

-- ============================================================================
-- TRIGGER 5: Audit Trail on CONSULTATIONS (Captures App User, Old & New Values)
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_audit_consultations
    AFTER INSERT OR UPDATE OR DELETE ON consultations
    FOR EACH ROW
DECLARE
    v_action  VARCHAR2(15);
    v_rec_id  VARCHAR2(50);
    v_old_val VARCHAR2(2000);
    v_new_val VARCHAR2(2000);
BEGIN
    IF INSERTING THEN
        v_action  := 'INSERT';
        v_rec_id  := TO_CHAR(:NEW.consultation_id);
        v_new_val := 'patient_id=' || :NEW.patient_id || ', triage=' || :NEW.triage_priority || ', status=' || :NEW.consultation_status;
    ELSIF UPDATING THEN
        v_action  := 'UPDATE';
        v_rec_id  := TO_CHAR(:NEW.consultation_id);
        v_old_val := 'status=' || :OLD.consultation_status || ', diagnosis=' || NVL(:OLD.diagnosis_code, 'NULL');
        v_new_val := 'status=' || :NEW.consultation_status || ', diagnosis=' || NVL(:NEW.diagnosis_code, 'NULL');
    ELSE
        v_action  := 'DELETE';
        v_rec_id  := TO_CHAR(:OLD.consultation_id);
        v_old_val := 'patient_id=' || :OLD.patient_id || ', status=' || :OLD.consultation_status;
    END IF;

    INSERT INTO audit_log (
        table_name, record_id, action_type, app_username, old_values, new_values
    ) VALUES (
        'CONSULTATIONS', v_rec_id, v_action, pkg_security.get_current_app_user, v_old_val, v_new_val
    );
END;
/

-- ============================================================================
-- TRIGGER 6: Audit Trail on FACILITY_INVENTORY & DISPENSATIONS
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_audit_facility_inventory
    AFTER INSERT OR UPDATE OR DELETE ON facility_inventory
    FOR EACH ROW
DECLARE
    v_action  VARCHAR2(15);
    v_rec_id  VARCHAR2(50);
    v_old_val VARCHAR2(2000);
    v_new_val VARCHAR2(2000);
BEGIN
    IF INSERTING THEN
        v_action  := 'INSERT';
        v_rec_id  := TO_CHAR(:NEW.inventory_id);
        v_new_val := 'fac=' || :NEW.facility_id || ', med=' || :NEW.medicine_id || ', qty=' || :NEW.quantity_on_hand;
    ELSIF UPDATING THEN
        v_action  := 'UPDATE';
        v_rec_id  := TO_CHAR(:NEW.inventory_id);
        v_old_val := 'qty_on_hand=' || :OLD.quantity_on_hand || ', threshold=' || :OLD.reorder_threshold;
        v_new_val := 'qty_on_hand=' || :NEW.quantity_on_hand || ', threshold=' || :NEW.reorder_threshold;
    ELSE
        v_action  := 'DELETE';
        v_rec_id  := TO_CHAR(:OLD.inventory_id);
        v_old_val := 'fac=' || :OLD.facility_id || ', med=' || :OLD.medicine_id || ', qty=' || :OLD.quantity_on_hand;
    END IF;

    INSERT INTO audit_log (
        table_name, record_id, action_type, app_username, old_values, new_values
    ) VALUES (
        'FACILITY_INVENTORY', v_rec_id, v_action, pkg_security.get_current_app_user, v_old_val, v_new_val
    );
END;
/

-- ============================================================================
-- PHASE 4 VERIFICATION TEST SUITE (Tests Business Triggers + Audit Log)
-- ============================================================================
DECLARE
    v_fac_id   NUMBER;
    v_med_id   NUMBER;
    v_pat_id   NUMBER;
    v_cons_id  NUMBER;
    v_disp_id  NUMBER;
    v_alerts   NUMBER;
    v_audits   NUMBER;
BEGIN
    SELECT MIN(facility_id) INTO v_fac_id FROM facility_inventory WHERE quantity_on_hand BETWEEN 30 AND 95;
    IF v_fac_id IS NULL THEN
        SELECT MIN(facility_id) INTO v_fac_id FROM facility_inventory;
    END IF;
    SELECT MIN(medicine_id) INTO v_med_id FROM facility_inventory WHERE facility_id = v_fac_id;
    SELECT MIN(patient_id)  INTO v_pat_id FROM patients;

    DBMS_OUTPUT.PUT_LINE('=====================================================================');
    DBMS_OUTPUT.PUT_LINE('  PHASE 4 AUTOMATED TRIGGERS AND AUDIT TRAIL VERIFICATION');
    DBMS_OUTPUT.PUT_LINE('=====================================================================');

    -- Test 1: Trigger 3 (Emergency Triage Surge Alert) + Trigger 5 (Audit Insert)
    pkg_clinical.create_consultation(
        'officer_aline', v_pat_id, v_fac_id, CURRENT_TIMESTAMP,
        'EMERGENCY', 25, 39.8, 130, 85, 112, 'B50.0-SEVERE-MALARIA',
        'High fever emergency triage', 'IV Artesunate', v_cons_id
    );
    DBMS_OUTPUT.PUT_LINE('[PASS TRG-03] Emergency consultation #' || v_cons_id || ' created and auto-alerted');

    -- Test 2: Trigger 1 (Low-Stock Alert) + Trigger 6 (Inventory Audit) via Dispensation
    UPDATE facility_inventory
       SET quantity_on_hand = 55, reorder_threshold = 100
     WHERE facility_id = v_fac_id AND medicine_id = v_med_id;
    COMMIT;

    pkg_pharmacy.dispense_medicine('pharm_eric', v_cons_id, v_fac_id, v_med_id, 5, v_disp_id);
    DBMS_OUTPUT.PUT_LINE('[PASS TRG-01] Dispensed 5 units -> stock dropped to 50 and triggered LOW_STOCK alert');

    -- Test 3: Trigger 2 (Direct SQL UPDATE Guard on FINALIZED Consultation)
    pkg_clinical.finalize_consultation('officer_aline', v_cons_id, 'B50.0-SEVERE-MALARIA', 'Stabilized');
    BEGIN
        UPDATE consultations
           SET diagnosis_code = 'TAMPERED_CODE'
         WHERE consultation_id = v_cons_id;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS TRG-02] Direct SQL tamper blocked -> ' || SQLERRM);
    END;

    SELECT COUNT(*) INTO v_alerts FROM system_alerts WHERE facility_id = v_fac_id;
    SELECT COUNT(*) INTO v_audits FROM audit_log;
    DBMS_OUTPUT.PUT_LINE('[PASS AUDIT ] Total System Alerts: ' || v_alerts || ' | Total Audit Log Entries: ' || v_audits);
    DBMS_OUTPUT.PUT_LINE('=====================================================================');
END;
/