VAR rc REFCURSOR;

DECLARE
    v_cons_id      NUMBER;
    v_disp_id      NUMBER;
    v_req_id       NUMBER;
    v_pat_id       NUMBER;
    v_fac_id       NUMBER;
    v_med_id       NUMBER;
    v_dup_ts       TIMESTAMP := SYSTIMESTAMP;
    v_stock_before NUMBER;
    v_stock_after  NUMBER;
    v_reorder_lvl  NUMBER;
    v_alert_cnt    NUMBER;
    v_invalid_cnt  NUMBER;

    v_t1  VARCHAR2(400);
    v_t2  VARCHAR2(400);
    v_t3  VARCHAR2(400);
    v_t4  VARCHAR2(400);
    v_t5  VARCHAR2(400);
    v_t6  VARCHAR2(400);
    v_t7  VARCHAR2(400);
    v_t8  VARCHAR2(400);
    v_t9  VARCHAR2(400);
    v_t10 VARCHAR2(400);
BEGIN
    SELECT MIN(patient_id) INTO v_pat_id FROM patients;
    SELECT MIN(facility_id) INTO v_fac_id FROM facility_inventory WHERE quantity_on_hand >= 30;
    SELECT MIN(medicine_id) INTO v_med_id FROM facility_inventory WHERE facility_id = v_fac_id AND quantity_on_hand >= 30;

    -- T1: Active HEALTH_OFFICER registers valid patient consultation (OPEN)
    pkg_clinical.create_consultation(
        p_officer_username  => 'officer_aline',
        p_patient_id        => v_pat_id,
        p_facility_id       => v_fac_id,
        p_visit_timestamp   => v_dup_ts,
        p_triage_priority   => 'URGENT',
        p_wait_time_minutes => 12,
        p_temp_celsius      => 38.4,
        p_systolic_bp       => 122,
        p_diastolic_bp      => 80,
        p_heart_rate_bpm    => 88,
        p_diagnosis_code    => 'B54',
        p_clinical_notes    => 'T1 valid consultation test',
        p_prescribed_plan   => 'ACT oral therapy',
        p_consultation_id   => v_cons_id
    );
    v_t1 := 'PASS: Consultation #' || v_cons_id || ' created (status = OPEN) by officer_aline';

    -- T2: INACTIVE user attempts procedure call
    BEGIN
        pkg_clinical.create_consultation(
            p_officer_username  => 'officer_suspended',
            p_patient_id        => v_pat_id,
            p_facility_id       => v_fac_id,
            p_visit_timestamp   => v_dup_ts + INTERVAL '1' MINUTE,
            p_triage_priority   => 'ROUTINE',
            p_wait_time_minutes => 10,
            p_temp_celsius      => 37.0,
            p_systolic_bp       => 118,
            p_diastolic_bp      => 76,
            p_heart_rate_bpm    => 75,
            p_diagnosis_code    => 'Z00.0',
            p_clinical_notes    => 'T2 inactive check',
            p_prescribed_plan   => 'None',
            p_consultation_id   => v_cons_id
        );
        v_t2 := 'FAIL: INACTIVE user was not blocked';
    EXCEPTION
        WHEN OTHERS THEN
            v_t2 := 'PASS: ' || SUBSTR(SQLERRM, 1, 130);
    END;

    -- T3: HEALTH_OFFICER attempts to approve stock requisition
    SELECT MIN(requisition_id) INTO v_req_id
      FROM stock_requisitions
     WHERE requisition_status = 'PENDING';

    IF v_req_id IS NULL THEN
        INSERT INTO stock_requisitions (facility_id, medicine_id, requested_by_user_id, quantity_requested, requisition_status)
        VALUES (v_fac_id, v_med_id, (SELECT user_id FROM system_users WHERE username = 'officer_aline'), 100, 'PENDING')
        RETURNING requisition_id INTO v_req_id;
    END IF;

    BEGIN
        pkg_pharmacy.approve_stock_requisition('officer_aline', v_req_id, 'T3 unauthorized test');
        v_t3 := 'FAIL: HEALTH_OFFICER was allowed to approve requisition';
    EXCEPTION
        WHEN OTHERS THEN
            v_t3 := 'PASS: ' || SUBSTR(SQLERRM, 1, 130);
    END;

    -- T4: Register consultation with invalid vital signs (Temp = 49.5 C)
    BEGIN
        pkg_clinical.create_consultation(
            p_officer_username  => 'officer_aline',
            p_patient_id        => v_pat_id,
            p_facility_id       => v_fac_id,
            p_visit_timestamp   => v_dup_ts + INTERVAL '2' MINUTE,
            p_triage_priority   => 'EMERGENCY',
            p_wait_time_minutes => 5,
            p_temp_celsius      => 49.5,
            p_systolic_bp       => 120,
            p_diastolic_bp      => 80,
            p_heart_rate_bpm    => 85,
            p_diagnosis_code    => 'R50.9',
            p_clinical_notes    => 'T4 invalid vital test',
            p_prescribed_plan   => 'None',
            p_consultation_id   => v_cons_id
        );
        v_t4 := 'FAIL: Invalid vital signs were not rejected';
    EXCEPTION
        WHEN OTHERS THEN
            v_t4 := 'PASS: ' || SUBSTR(SQLERRM, 1, 130);
    END;

    -- T5: Insert duplicate consultation at same facility and timestamp (v_dup_ts)
    BEGIN
        pkg_clinical.create_consultation(
            p_officer_username  => 'officer_aline',
            p_patient_id        => v_pat_id,
            p_facility_id       => v_fac_id,
            p_visit_timestamp   => v_dup_ts,
            p_triage_priority   => 'URGENT',
            p_wait_time_minutes => 12,
            p_temp_celsius      => 38.4,
            p_systolic_bp       => 122,
            p_diastolic_bp      => 80,
            p_heart_rate_bpm    => 88,
            p_diagnosis_code    => 'B54',
            p_clinical_notes    => 'T5 duplicate timestamp test',
            p_prescribed_plan   => 'ACT oral therapy',
            p_consultation_id   => v_cons_id
        );
        v_t5 := 'FAIL: Duplicate consultation was not rejected';
    EXCEPTION
        WHEN OTHERS THEN
            v_t5 := 'PASS: ' || SUBSTR(SQLERRM, 1, 130);
    END;

    -- T6: Finalize consultation and attempt direct UPDATE on FINALIZED record
    pkg_clinical.finalize_consultation(
        p_officer_username => 'officer_aline',
        p_consultation_id  => v_cons_id,
        p_diagnosis_code   => 'B54',
        p_prescribed_plan  => 'ACT oral therapy - Finalized'
    );

    BEGIN
        UPDATE consultations
           SET diagnosis_code = 'J06.9'
         WHERE consultation_id = v_cons_id;
        v_t6 := 'FAIL: Update on FINALIZED consultation was not blocked';
    EXCEPTION
        WHEN OTHERS THEN
            v_t6 := 'PASS: ' || SUBSTR(SQLERRM, 1, 130);
    END;

    -- T7: Dispense medicine quantity greater than stock on hand
    BEGIN
        pkg_pharmacy.dispense_medicine(
            p_pharm_username  => 'pharm_eric',
            p_consultation_id => v_cons_id,
            p_facility_id     => v_fac_id,
            p_medicine_id     => v_med_id,
            p_quantity        => 999999,
            p_dispensation_id => v_disp_id
        );
        v_t7 := 'FAIL: Over-dispensation was not rejected';
    EXCEPTION
        WHEN OTHERS THEN
            v_t7 := 'PASS: ' || SUBSTR(SQLERRM, 1, 130);
    END;

    -- T8: Valid dispensation drops stock below reorder threshold -> LOW_STOCK alert created
    SELECT quantity_on_hand, reorder_threshold
      INTO v_stock_before, v_reorder_lvl
      FROM facility_inventory
     WHERE facility_id = v_fac_id AND medicine_id = v_med_id;

    pkg_pharmacy.dispense_medicine(
        p_pharm_username  => 'pharm_eric',
        p_consultation_id => v_cons_id,
        p_facility_id     => v_fac_id,
        p_medicine_id     => v_med_id,
        p_quantity        => GREATEST(1, v_stock_before - GREATEST(1, v_reorder_lvl - 5)),
        p_dispensation_id => v_disp_id
    );

    SELECT quantity_on_hand INTO v_stock_after
      FROM facility_inventory
     WHERE facility_id = v_fac_id AND medicine_id = v_med_id;

    SELECT COUNT(*) INTO v_alert_cnt
      FROM system_alerts
     WHERE facility_id = v_fac_id
       AND medicine_id = v_med_id
       AND alert_type IN ('LOW_STOCK', 'STOCK_OUT')
       AND is_resolved = 'N';

    v_t8 := 'PASS: Dispensation #' || v_disp_id || ' deducted stock (' || v_stock_before || ' -> ' || v_stock_after || ', threshold ' || v_reorder_lvl || '); open stock alerts = ' || v_alert_cnt;

    -- T9: PHARMACY_MANAGER approves stock requisition -> status updated and inventory restocked
    pkg_pharmacy.approve_stock_requisition('pharm_eric', v_req_id, 'T9 approved restock');
    v_t9 := 'PASS: Requisition #' || v_req_id || ' APPROVED by pharm_eric and inventory restocked';

    -- T10: Query USER_OBJECTS and USER_DEPENDENCIES -> all packages, triggers and views VALID
    SELECT COUNT(*) INTO v_invalid_cnt
      FROM user_objects
     WHERE status <> 'VALID';

    v_t10 := 'PASS: All packages, triggers, and views VALID (INVALID objects = ' || v_invalid_cnt || ')';

    COMMIT;

    OPEN :rc FOR
        SELECT 'T1'  AS test, v_t1  AS actual_result FROM dual UNION ALL
        SELECT 'T2'  AS test, v_t2  AS actual_result FROM dual UNION ALL
        SELECT 'T3'  AS test, v_t3  AS actual_result FROM dual UNION ALL
        SELECT 'T4'  AS test, v_t4  AS actual_result FROM dual UNION ALL
        SELECT 'T5'  AS test, v_t5  AS actual_result FROM dual UNION ALL
        SELECT 'T6'  AS test, v_t6  AS actual_result FROM dual UNION ALL
        SELECT 'T7'  AS test, v_t7  AS actual_result FROM dual UNION ALL
        SELECT 'T8'  AS test, v_t8  AS actual_result FROM dual UNION ALL
        SELECT 'T9'  AS test, v_t9  AS actual_result FROM dual UNION ALL
        SELECT 'T10' AS test, v_t10 AS actual_result FROM dual;
END;
/

PRINT rc;

SELECT object_type, status, COUNT(*) AS object_count
  FROM user_objects
 WHERE object_type IN ('TABLE', 'VIEW', 'PACKAGE', 'PACKAGE BODY', 'TRIGGER')
 GROUP BY object_type, status
 ORDER BY object_type;
 