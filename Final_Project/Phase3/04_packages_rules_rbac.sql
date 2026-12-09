-- ============================================================================
-- PROJECT: RWANDA NATIONAL HEALTH FACILITY & MEDICAL SUPPLY TRACKING SYSTEM
-- STUDENT: Carmel Niyokwizigirwa (ID: 29559)
-- COURSE:  INSY 8311 - Database Development with PL/SQL
-- PHASE 3: Core PL/SQL Packages, Configurable Rule Constants, Custom Exceptions & RBAC
-- ============================================================================

SET SERVEROUTPUT ON;

-- ============================================================================
-- 1. PKG_CONSTANTS: Centralized Configurable Business Rule Thresholds
--    (Allows single-line live rule threshold changes during demo)
-- ============================================================================
CREATE OR REPLACE PACKAGE pkg_constants IS
    -- Business Rule 3: Clinical Patient & Vital-Sign Bounds
    c_min_patient_age       CONSTANT NUMBER := 0;
    c_max_patient_age       CONSTANT NUMBER := 120;
    c_min_temp_celsius      CONSTANT NUMBER := 34.0;
    c_max_temp_celsius      CONSTANT NUMBER := 43.0;
    c_min_systolic_bp       CONSTANT NUMBER := 50;
    c_max_systolic_bp       CONSTANT NUMBER := 260;
    c_min_diastolic_bp      CONSTANT NUMBER := 30;
    c_max_diastolic_bp      CONSTANT NUMBER := 160;
    c_min_heart_rate        CONSTANT NUMBER := 30;
    c_max_heart_rate        CONSTANT NUMBER := 240;

    -- Operational Triage & Inventory Thresholds
    c_emergency_wait_sla    CONSTANT NUMBER := 15;   -- max target wait (mins) for EMERGENCY
    c_urgent_wait_sla       CONSTANT NUMBER := 45;   -- max target wait (mins) for URGENT
    c_critical_stock_buffer CONSTANT NUMBER := 25;   -- critical low-stock threshold
END pkg_constants;
/

-- ============================================================================
-- 2. PKG_SECURITY: Centralized RBAC Gatekeeper & Application User Context
--    (Enforces Business Rule 1: Only ACTIVE users with valid role may execute)
-- ============================================================================
CREATE OR REPLACE PACKAGE pkg_security IS
    -- Custom Security Exceptions
    e_inactive_or_unknown_user EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_inactive_or_unknown_user, -20001);

    e_unauthorized_role        EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_unauthorized_role, -20002);

    -- Session Context Helpers (used by Packages & Phase 4 Audit Triggers)
    PROCEDURE set_session_user(p_username IN VARCHAR2);
    FUNCTION  get_current_app_user RETURN VARCHAR2;

    -- Central Access Verification Procedure called by all operational modules
    PROCEDURE verify_access(
        p_username      IN  VARCHAR2,
        p_required_role IN  VARCHAR2,
        p_user_id       OUT NUMBER,
        p_facility_id   OUT NUMBER
    );
END pkg_security;
/

CREATE OR REPLACE PACKAGE BODY pkg_security IS
    g_current_app_user VARCHAR2(50) := 'SYSTEM_BOOTSTRAP';

    -- Autonomous helper so security denials persist even when main tx rolls back
    PROCEDURE log_security_denial(
        p_username IN VARCHAR2,
        p_reason   IN VARCHAR2
    ) IS
        PRAGMA AUTONOMOUS_TRANSACTION;
    BEGIN
        INSERT INTO audit_log (
            table_name, record_id, action_type, app_username, new_values
        ) VALUES (
            'SYSTEM_USERS', NVL(p_username, 'NULL'), 'SECURITY_DENY',
            NVL(p_username, 'UNKNOWN'), SUBSTR(p_reason, 1, 2000)
        );
        COMMIT;
    END log_security_denial;

    PROCEDURE set_session_user(p_username IN VARCHAR2) IS
    BEGIN
        g_current_app_user := NVL(TRIM(p_username), 'UNKNOWN');
    END set_session_user;

    FUNCTION get_current_app_user RETURN VARCHAR2 IS
    BEGIN
        RETURN g_current_app_user;
    END get_current_app_user;

    PROCEDURE verify_access(
        p_username      IN  VARCHAR2,
        p_required_role IN  VARCHAR2,
        p_user_id       OUT NUMBER,
        p_facility_id   OUT NUMBER
    ) IS
        v_status    system_users.account_status%TYPE;
        v_role_code system_roles.role_code%TYPE;
    BEGIN
        SELECT u.user_id, u.facility_id, u.account_status, r.role_code
          INTO p_user_id, p_facility_id, v_status, v_role_code
          FROM system_users u
          JOIN system_roles r ON u.role_id = r.role_id
         WHERE LOWER(u.username) = LOWER(TRIM(p_username));

        -- Business Rule 1: Block INACTIVE accounts
        IF v_status <> 'ACTIVE' THEN
            log_security_denial(p_username, 'Blocked INACTIVE account attempting ' || p_required_role);
            RAISE_APPLICATION_ERROR(-20001, 'SECURITY DENY [BR-01]: User "' || p_username || '" is INACTIVE or suspended.');
        END IF;

        -- Role-Based Access Control (SYSTEM_ADMIN has supervisory override)
        IF v_role_code <> p_required_role AND v_role_code <> 'SYSTEM_ADMIN' THEN
            log_security_denial(p_username, 'Role ' || v_role_code || ' denied access to ' || p_required_role || ' operation');
            RAISE_APPLICATION_ERROR(-20002, 'SECURITY DENY [RBAC]: Role "' || v_role_code || '" cannot perform "' || p_required_role || '" actions.');
        END IF;

        set_session_user(p_username);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            log_security_denial(p_username, 'Unknown username attempted ' || p_required_role);
            RAISE_APPLICATION_ERROR(-20001, 'SECURITY DENY [BR-01]: Unknown user account "' || p_username || '".');
    END verify_access;
END pkg_security;
/

-- ============================================================================
-- 3. PKG_CLINICAL: Triage, Consultations & Clinical Integrity Rules (BR 3, 4, 5)
-- ============================================================================
CREATE OR REPLACE PACKAGE pkg_clinical IS
    -- Custom Clinical Exceptions
    e_invalid_clinical_value EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_invalid_clinical_value, -20003);

    e_duplicate_consultation EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_duplicate_consultation, -20004);

    e_finalized_immutable    EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_finalized_immutable, -20005);

    -- Register new patient (enforces Age 0..120 rule)
    PROCEDURE register_patient(
        p_officer_username IN  VARCHAR2,
        p_national_id      IN  VARCHAR2,
        p_full_name        IN  VARCHAR2,
        p_gender           IN  VARCHAR2,
        p_age_years        IN  NUMBER,
        p_district_id      IN  NUMBER,
        p_phone_number     IN  VARCHAR2,
        p_patient_id       OUT NUMBER
    );

    -- Record triage & clinical consultation (enforces Vitals & Duplicate Visit rules)
    PROCEDURE create_consultation(
        p_officer_username  IN  VARCHAR2,
        p_patient_id        IN  NUMBER,
        p_facility_id       IN  NUMBER,
        p_visit_timestamp   IN  TIMESTAMP,
        p_triage_priority   IN  VARCHAR2,
        p_wait_time_minutes IN  NUMBER,
        p_temp_celsius      IN  NUMBER,
        p_systolic_bp       IN  NUMBER,
        p_diastolic_bp      IN  NUMBER,
        p_heart_rate_bpm    IN  NUMBER,
        p_diagnosis_code    IN  VARCHAR2,
        p_clinical_notes    IN  VARCHAR2,
        p_prescribed_plan   IN  VARCHAR2,
        p_consultation_id   OUT NUMBER
    );

    -- Update or Finalize an OPEN consultation (blocks edits once FINALIZED)
    PROCEDURE finalize_consultation(
        p_officer_username IN VARCHAR2,
        p_consultation_id  IN NUMBER,
        p_diagnosis_code   IN VARCHAR2,
        p_prescribed_plan  IN VARCHAR2
    );

    -- Function: Calculate average waiting time (minutes) for a health facility
    FUNCTION calc_facility_avg_wait(p_facility_id IN NUMBER) RETURN NUMBER;

    -- Cursor Procedure: Retrieve prioritized triage queue for a facility
    PROCEDURE get_facility_triage_queue(
        p_facility_id IN  NUMBER,
        p_queue_cur   OUT SYS_REFCURSOR
    );
END pkg_clinical;
/

CREATE OR REPLACE PACKAGE BODY pkg_clinical IS

    PROCEDURE register_patient(
        p_officer_username IN  VARCHAR2,
        p_national_id      IN  VARCHAR2,
        p_full_name        IN  VARCHAR2,
        p_gender           IN  VARCHAR2,
        p_age_years        IN  NUMBER,
        p_district_id      IN  NUMBER,
        p_phone_number     IN  VARCHAR2,
        p_patient_id       OUT NUMBER
    ) IS
        v_user_id NUMBER;
        v_fac_id  NUMBER;
    BEGIN
        pkg_security.verify_access(p_officer_username, 'HEALTH_OFFICER', v_user_id, v_fac_id);

        -- Business Rule 3: Patient Age Validation (0 to 120 years)
        IF p_age_years IS NULL OR p_age_years < pkg_constants.c_min_patient_age OR p_age_years > pkg_constants.c_max_patient_age THEN
            RAISE_APPLICATION_ERROR(-20003, 'CLINICAL RULE [BR-03]: Patient age (' || NVL(TO_CHAR(p_age_years), 'NULL') || ') must be between 0 and 120 years.');
        END IF;

        INSERT INTO patients (
            national_id_code, full_name, gender, age_years, district_id, phone_number
        ) VALUES (
            TRIM(p_national_id), TRIM(p_full_name), UPPER(TRIM(p_gender)),
            p_age_years, p_district_id, TRIM(p_phone_number)
        ) RETURNING patient_id INTO p_patient_id;

        COMMIT;
    END register_patient;

    PROCEDURE create_consultation(
        p_officer_username  IN  VARCHAR2,
        p_patient_id        IN  NUMBER,
        p_facility_id       IN  NUMBER,
        p_visit_timestamp   IN  TIMESTAMP,
        p_triage_priority   IN  VARCHAR2,
        p_wait_time_minutes IN  NUMBER,
        p_temp_celsius      IN  NUMBER,
        p_systolic_bp       IN  NUMBER,
        p_diastolic_bp      IN  NUMBER,
        p_heart_rate_bpm    IN  NUMBER,
        p_diagnosis_code    IN  VARCHAR2,
        p_clinical_notes    IN  VARCHAR2,
        p_prescribed_plan   IN  VARCHAR2,
        p_consultation_id   OUT NUMBER
    ) IS
        v_user_id  NUMBER;
        v_user_fac NUMBER;
        v_dup_cnt  NUMBER;
    BEGIN
        pkg_security.verify_access(p_officer_username, 'HEALTH_OFFICER', v_user_id, v_user_fac);

        -- Business Rule 3: Validate Vital-Sign Clinical Ranges
        IF p_temp_celsius IS NOT NULL AND (p_temp_celsius < pkg_constants.c_min_temp_celsius OR p_temp_celsius > pkg_constants.c_max_temp_celsius) THEN
            RAISE_APPLICATION_ERROR(-20003, 'CLINICAL RULE [BR-03]: Temperature ' || p_temp_celsius || 'C is outside valid range (34.0 - 43.0C).');
        END IF;

        IF p_systolic_bp IS NOT NULL AND (p_systolic_bp < pkg_constants.c_min_systolic_bp OR p_systolic_bp > pkg_constants.c_max_systolic_bp) THEN
            RAISE_APPLICATION_ERROR(-20003, 'CLINICAL RULE [BR-03]: Systolic BP ' || p_systolic_bp || ' mmHg is outside valid range (50 - 260).');
        END IF;

        IF p_diastolic_bp IS NOT NULL AND (p_diastolic_bp < pkg_constants.c_min_diastolic_bp OR p_diastolic_bp > pkg_constants.c_max_diastolic_bp) THEN
            RAISE_APPLICATION_ERROR(-20003, 'CLINICAL RULE [BR-03]: Diastolic BP ' || p_diastolic_bp || ' mmHg is outside valid range (30 - 160).');
        END IF;

        -- Business Rule 4: Prevent duplicate visit for same patient, facility & timestamp
        SELECT COUNT(*) INTO v_dup_cnt
          FROM consultations
         WHERE patient_id = p_patient_id
           AND facility_id = p_facility_id
           AND visit_timestamp = p_visit_timestamp;

        IF v_dup_cnt > 0 THEN
            RAISE_APPLICATION_ERROR(-20004, 'CLINICAL RULE [BR-04]: Duplicate consultation blocked for Patient ID ' || p_patient_id || ' at this facility and timestamp.');
        END IF;

        INSERT INTO consultations (
            patient_id, facility_id, officer_user_id, visit_timestamp,
            triage_priority, wait_time_minutes, temp_celsius, systolic_bp,
            diastolic_bp, heart_rate_bpm, diagnosis_code, clinical_notes,
            prescribed_plan, consultation_status
        ) VALUES (
            p_patient_id, p_facility_id, v_user_id, NVL(p_visit_timestamp, CURRENT_TIMESTAMP),
            UPPER(TRIM(p_triage_priority)), NVL(p_wait_time_minutes, 0), p_temp_celsius,
            p_systolic_bp, p_diastolic_bp, p_heart_rate_bpm, p_diagnosis_code,
            p_clinical_notes, p_prescribed_plan, 'OPEN'
        ) RETURNING consultation_id INTO p_consultation_id;

        COMMIT;
    END create_consultation;

    PROCEDURE finalize_consultation(
        p_officer_username IN VARCHAR2,
        p_consultation_id  IN NUMBER,
        p_diagnosis_code   IN VARCHAR2,
        p_prescribed_plan  IN VARCHAR2
    ) IS
        v_user_id   NUMBER;
        v_user_fac  NUMBER;
        v_cur_stat  consultations.consultation_status%TYPE;
    BEGIN
        pkg_security.verify_access(p_officer_username, 'HEALTH_OFFICER', v_user_id, v_user_fac);

        SELECT consultation_status INTO v_cur_stat
          FROM consultations
         WHERE consultation_id = p_consultation_id;

        -- Business Rule 5: Finalized consultations cannot be edited or re-finalized
        IF v_cur_stat = 'FINALIZED' THEN
            RAISE_APPLICATION_ERROR(-20005, 'CLINICAL RULE [BR-05]: Consultation #' || p_consultation_id || ' is already FINALIZED and locked against edits.');
        END IF;

        UPDATE consultations
           SET diagnosis_code      = NVL(p_diagnosis_code, diagnosis_code),
               prescribed_plan     = NVL(p_prescribed_plan, prescribed_plan),
               consultation_status = 'FINALIZED',
               finalized_at        = CURRENT_TIMESTAMP
         WHERE consultation_id     = p_consultation_id;

        COMMIT;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20003, 'Consultation #' || p_consultation_id || ' not found.');
    END finalize_consultation;

    FUNCTION calc_facility_avg_wait(p_facility_id IN NUMBER) RETURN NUMBER IS
        v_avg_wait NUMBER;
    BEGIN
        SELECT ROUND(NVL(AVG(wait_time_minutes), 0), 2)
          INTO v_avg_wait
          FROM consultations
         WHERE facility_id = p_facility_id;
        RETURN v_avg_wait;
    END calc_facility_avg_wait;

    PROCEDURE get_facility_triage_queue(
        p_facility_id IN  NUMBER,
        p_queue_cur   OUT SYS_REFCURSOR
    ) IS
    BEGIN
        OPEN p_queue_cur FOR
            SELECT c.consultation_id,
                   p.full_name AS patient_name,
                   p.age_years,
                   c.triage_priority,
                   c.wait_time_minutes,
                   c.temp_celsius,
                   c.consultation_status,
                   c.visit_timestamp
              FROM consultations c
              JOIN patients p ON c.patient_id = p.patient_id
             WHERE c.facility_id = p_facility_id
             ORDER BY CASE c.triage_priority
                          WHEN 'EMERGENCY' THEN 1
                          WHEN 'URGENT'    THEN 2
                          ELSE 3
                      END,
                      c.wait_time_minutes DESC;
    END get_facility_triage_queue;
END pkg_clinical;
/

-- ============================================================================
-- 4. PKG_PHARMACY: Medicine Dispensation, Inventory & Requisition Rules (BR 2, 6)
-- ============================================================================
CREATE OR REPLACE PACKAGE pkg_pharmacy IS
    -- Custom Pharmacy Exceptions
    e_insufficient_stock     EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_insufficient_stock, -20006);

    e_invalid_requisition    EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_invalid_requisition, -20007);

    -- Dispense medicine (enforces PHARMACY_MANAGER role & sufficient stock BR-02)
    PROCEDURE dispense_medicine(
        p_pharm_username    IN  VARCHAR2,
        p_consultation_id   IN  NUMBER,
        p_facility_id       IN  NUMBER,
        p_medicine_id       IN  NUMBER,
        p_quantity          IN  NUMBER,
        p_dispensation_id   OUT NUMBER
    );

    -- Submit replenishment request when stock runs low
    PROCEDURE submit_stock_requisition(
        p_requester_username IN  VARCHAR2,
        p_facility_id        IN  NUMBER,
        p_medicine_id        IN  NUMBER,
        p_quantity_requested IN  NUMBER,
        p_remarks            IN  VARCHAR2,
        p_requisition_id     OUT NUMBER
    );

    -- Approve replenishment order (enforces PHARMACY_MANAGER RBAC BR-06)
    PROCEDURE approve_stock_requisition(
        p_manager_username IN VARCHAR2,
        p_requisition_id   IN NUMBER,
        p_remarks          IN VARCHAR2
    );

    -- Explicit Cursor Report: Print low-stock medicines across facilities
    PROCEDURE print_low_stock_report;
END pkg_pharmacy;
/

CREATE OR REPLACE PACKAGE BODY pkg_pharmacy IS

    PROCEDURE dispense_medicine(
        p_pharm_username    IN  VARCHAR2,
        p_consultation_id   IN  NUMBER,
        p_facility_id       IN  NUMBER,
        p_medicine_id       IN  NUMBER,
        p_quantity          IN  NUMBER,
        p_dispensation_id   OUT NUMBER
    ) IS
        v_pharm_id   NUMBER;
        v_pharm_fac  NUMBER;
        v_on_hand    NUMBER;
        v_cons_stat  consultations.consultation_status%TYPE;
    BEGIN
        pkg_security.verify_access(p_pharm_username, 'PHARMACY_MANAGER', v_pharm_id, v_pharm_fac);

        IF p_quantity IS NULL OR p_quantity <= 0 THEN
            RAISE_APPLICATION_ERROR(-20006, 'PHARMACY RULE [BR-02]: Dispensed quantity must be greater than zero.');
        END IF;

        SELECT consultation_status INTO v_cons_stat
          FROM consultations
         WHERE consultation_id = p_consultation_id;

        IF v_cons_stat = 'CANCELLED' THEN
            RAISE_APPLICATION_ERROR(-20006, 'PHARMACY RULE [BR-02]: Cannot dispense medicine for a CANCELLED consultation.');
        END IF;

        -- Business Rule 2: Lock inventory row & prevent dispensation exceeding stock
        BEGIN
            SELECT quantity_on_hand INTO v_on_hand
              FROM facility_inventory
             WHERE facility_id = p_facility_id
               AND medicine_id = p_medicine_id
               FOR UPDATE;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20006, 'PHARMACY RULE [BR-02]: Medicine ID ' || p_medicine_id || ' is not stocked at Facility #' || p_facility_id || '.');
        END;

        IF v_on_hand < p_quantity THEN
            RAISE_APPLICATION_ERROR(-20006, 'PHARMACY RULE [BR-02]: Insufficient stock! Requested ' || p_quantity || ' units, but only ' || v_on_hand || ' available.');
        END IF;

        INSERT INTO dispensations (
            consultation_id, facility_id, medicine_id, pharmacist_user_id, quantity_dispensed
        ) VALUES (
            p_consultation_id, p_facility_id, p_medicine_id, v_pharm_id, p_quantity
        ) RETURNING dispensation_id INTO p_dispensation_id;

        UPDATE facility_inventory
           SET quantity_on_hand = quantity_on_hand - p_quantity,
               updated_at       = CURRENT_TIMESTAMP
         WHERE facility_id      = p_facility_id
           AND medicine_id      = p_medicine_id;

        COMMIT;
    END dispense_medicine;

    PROCEDURE submit_stock_requisition(
        p_requester_username IN  VARCHAR2,
        p_facility_id        IN  NUMBER,
        p_medicine_id        IN  NUMBER,
        p_quantity_requested IN  NUMBER,
        p_remarks            IN  VARCHAR2,
        p_requisition_id     OUT NUMBER
    ) IS
        v_user_id  NUMBER;
        v_user_fac NUMBER;
    BEGIN
        pkg_security.verify_access(p_requester_username, 'PHARMACY_MANAGER', v_user_id, v_user_fac);

        INSERT INTO stock_requisitions (
            facility_id, medicine_id, requested_by_user_id, quantity_requested, remarks
        ) VALUES (
            p_facility_id, p_medicine_id, v_user_id, p_quantity_requested, p_remarks
        ) RETURNING requisition_id INTO p_requisition_id;

        COMMIT;
    END submit_stock_requisition;

    PROCEDURE approve_stock_requisition(
        p_manager_username IN VARCHAR2,
        p_requisition_id   IN NUMBER,
        p_remarks          IN VARCHAR2
    ) IS
        v_mgr_id   NUMBER;
        v_mgr_fac  NUMBER;
        v_fac_id   NUMBER;
        v_med_id   NUMBER;
        v_qty      NUMBER;
        v_status   stock_requisitions.requisition_status%TYPE;
    BEGIN
        -- Business Rule 6: Only ACTIVE PHARMACY_MANAGER (or SYSTEM_ADMIN) may approve
        pkg_security.verify_access(p_manager_username, 'PHARMACY_MANAGER', v_mgr_id, v_mgr_fac);

        SELECT facility_id, medicine_id, quantity_requested, requisition_status
          INTO v_fac_id, v_med_id, v_qty, v_status
          FROM stock_requisitions
         WHERE requisition_id = p_requisition_id
           FOR UPDATE;

        IF v_status <> 'PENDING' THEN
            RAISE_APPLICATION_ERROR(-20007, 'PHARMACY RULE [BR-06]: Requisition #' || p_requisition_id || ' is already ' || v_status || '.');
        END IF;

        UPDATE stock_requisitions
           SET requisition_status  = 'APPROVED',
               approved_by_user_id = v_mgr_id,
               reviewed_at         = CURRENT_TIMESTAMP,
               remarks             = NVL(p_remarks, remarks)
         WHERE requisition_id      = p_requisition_id;

        MERGE INTO facility_inventory fi
        USING (SELECT v_fac_id AS facility_id, v_med_id AS medicine_id FROM dual) src
           ON (fi.facility_id = src.facility_id AND fi.medicine_id = src.medicine_id)
        WHEN MATCHED THEN
            UPDATE SET fi.quantity_on_hand  = fi.quantity_on_hand + v_qty,
                       fi.last_restocked_at = CURRENT_TIMESTAMP,
                       fi.updated_at        = CURRENT_TIMESTAMP
        WHEN NOT MATCHED THEN
            INSERT (facility_id, medicine_id, quantity_on_hand, last_restocked_at)
            VALUES (v_fac_id, v_med_id, v_qty, CURRENT_TIMESTAMP);

        COMMIT;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20007, 'Requisition #' || p_requisition_id || ' not found.');
    END approve_stock_requisition;

    PROCEDURE print_low_stock_report IS
        CURSOR c_low_stock IS
            SELECT hf.facility_name, m.drug_code, m.generic_name,
                   fi.quantity_on_hand, fi.reorder_threshold
              FROM facility_inventory fi
              JOIN health_facilities hf ON fi.facility_id = hf.facility_id
              JOIN medicines m          ON fi.medicine_id   = m.medicine_id
             WHERE fi.quantity_on_hand < fi.reorder_threshold
             ORDER BY fi.quantity_on_hand ASC
             FETCH FIRST 10 ROWS ONLY;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('--- TOP LOW-STOCK FACILITY ITEMS (BELOW REORDER THRESHOLD) ---');
        FOR r IN c_low_stock LOOP
            DBMS_OUTPUT.PUT_LINE(
                RPAD(SUBSTR(r.facility_name, 1, 30), 31) || ' | ' ||
                RPAD(r.drug_code, 9) || ' | On Hand: ' || LPAD(r.quantity_on_hand, 4) ||
                ' / Threshold: ' || r.reorder_threshold
            );
        END LOOP;
    END print_low_stock_report;
END pkg_pharmacy;
/

SET DEFINE OFF;
SET SERVEROUTPUT ON;

DECLARE
    v_pat_id   NUMBER;
    v_cons_id  NUMBER;
    v_disp_id  NUMBER;
    v_req_id   NUMBER;
    v_fac_id   NUMBER;
    v_dist_id  NUMBER;
    v_med_id   NUMBER;
    v_visit_ts TIMESTAMP := CURRENT_TIMESTAMP;
BEGIN
    SELECT MIN(facility_id) INTO v_fac_id FROM facility_inventory WHERE quantity_on_hand >= 50;
    SELECT MIN(district_id) INTO v_dist_id FROM districts;
    SELECT MIN(medicine_id) INTO v_med_id FROM facility_inventory WHERE facility_id = v_fac_id AND quantity_on_hand >= 50;

    DBMS_OUTPUT.PUT_LINE('=====================================================================');
    DBMS_OUTPUT.PUT_LINE('  PHASE 3 PL/SQL PACKAGES, RBAC AND BUSINESS RULES VERIFICATION');
    DBMS_OUTPUT.PUT_LINE('=====================================================================');

    -- Test 1 (BR-01): Block INACTIVE user
    BEGIN
        pkg_clinical.register_patient('officer_suspended', '1199999999999991', 'Blocked Patient', 'M', 30, v_dist_id, '0780000001', v_pat_id);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS BR-01] Inactive user blocked -> ' || SQLERRM);
    END;

    -- Test 2 (RBAC): Block HEALTH_OFFICER from pharmacy dispensation
    BEGIN
        pkg_pharmacy.dispense_medicine('officer_aline', 1, v_fac_id, v_med_id, 5, v_disp_id);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS RBAC ] Wrong role blocked      -> ' || SQLERRM);
    END;

    -- Test 3 (BR-03): Block impossible patient age (145)
    BEGIN
        pkg_clinical.register_patient('officer_aline', '1199999999999992', 'Invalid Age Patient', 'F', 145, v_dist_id, '0780000002', v_pat_id);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS BR-03] Invalid age blocked   -> ' || SQLERRM);
    END;

    -- Test 4 (Valid Flow): Register patient and create consultation as ACTIVE officer_aline
    pkg_clinical.register_patient(
        'officer_aline', '11998' || TO_CHAR(SYSTIMESTAMP, 'FF6') || '01',
        'Uwimana Claudine', 'F', 29, v_dist_id, '0788123456', v_pat_id
    );
    pkg_clinical.create_consultation(
        'officer_aline', v_pat_id, v_fac_id, v_visit_ts,
        'URGENT', 22, 38.6, 122, 80, 92, 'B50.9-MALARIA',
        'Fever and chills for 2 days', 'Artemether-Lumefantrine 20/120mg', v_cons_id
    );
    DBMS_OUTPUT.PUT_LINE('[PASS VALID] Created Patient #' || v_pat_id || ' and Consultation #' || v_cons_id);

    -- Test 5 (BR-04): Block duplicate consultation for same patient, facility and timestamp
    BEGIN
        pkg_clinical.create_consultation(
            'officer_aline', v_pat_id, v_fac_id, v_visit_ts,
            'URGENT', 22, 38.6, 122, 80, 92, 'B50.9-MALARIA',
            'Duplicate submission', 'Repeat', v_cons_id
        );
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS BR-04] Duplicate visit blocked -> ' || SQLERRM);
    END;

    -- Test 6 (BR-02): Block dispensation exceeding available stock (99999 units)
    BEGIN
        pkg_pharmacy.dispense_medicine('pharm_eric', v_cons_id, v_fac_id, v_med_id, 99999, v_disp_id);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS BR-02] Over-dispensing blocked -> ' || SQLERRM);
    END;

    -- Test 7 (Valid Dispensation + BR-05 Finalize Immutability)
    pkg_pharmacy.dispense_medicine('pharm_eric', v_cons_id, v_fac_id, v_med_id, 6, v_disp_id);
    DBMS_OUTPUT.PUT_LINE('[PASS VALID] Dispensation #' || v_disp_id || ' completed by pharm_eric');

    pkg_clinical.finalize_consultation('officer_aline', v_cons_id, 'B50.9-MALARIA', 'Completed ACT regimen');
    BEGIN
        pkg_clinical.finalize_consultation('officer_aline', v_cons_id, 'B50.9-MALARIA', 'Attempted post-finalize edit');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS BR-05] Finalized lock enforced -> ' || SQLERRM);
    END;

    -- Test 8 (BR-06): Submit and approve stock requisition as PHARMACY_MANAGER
    pkg_pharmacy.submit_stock_requisition('pharm_eric', v_fac_id, v_med_id, 150, 'Monthly malaria buffer restock', v_req_id);
    pkg_pharmacy.approve_stock_requisition('pharm_eric', v_req_id, 'Approved by Pharmacy Manager');
    DBMS_OUTPUT.PUT_LINE('[PASS BR-06] Stock Requisition #' || v_req_id || ' approved and inventory restocked');

    pkg_pharmacy.print_low_stock_report;
    DBMS_OUTPUT.PUT_LINE('=====================================================================');
END;
/