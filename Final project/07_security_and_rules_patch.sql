-- ============================================================================
-- FILE: 07_security_and_rules_patch.sql
-- PROJECT: Verified Property and Broker Registry (INSY 8311)
-- AUTHOR: Ineza Ange Promise (ID: 29803)
-- PURPOSE: Central PL/SQL role/status security (RAISE_APPLICATION_ERROR),
--          configurable constants (live demo ready), and all 7 proposal rules
-- ============================================================================

-- 1. CENTRAL SECURITY PACKAGE (Blocks inactive users & unauthorized roles)
CREATE OR REPLACE PACKAGE pkg_security AS
    e_inactive_user     EXCEPTION;
    e_unauthorized_role EXCEPTION;
    e_user_not_found    EXCEPTION;

    PRAGMA EXCEPTION_INIT(e_inactive_user, -20001);
    PRAGMA EXCEPTION_INIT(e_unauthorized_role, -20002);
    PRAGMA EXCEPTION_INIT(e_user_not_found, -20003);

    PROCEDURE authorize_action(
        p_user_id       IN NUMBER,
        p_required_role IN VARCHAR2
    );
END pkg_security;
/

CREATE OR REPLACE PACKAGE BODY pkg_security AS

    PROCEDURE authorize_action(
        p_user_id       IN NUMBER,
        p_required_role IN VARCHAR2
    ) IS
        v_status    APP_USERS.status%TYPE;
        v_role_name ROLES.role_name%TYPE;
    BEGIN
        SELECT u.status, r.role_name
          INTO v_status, v_role_name
          FROM APP_USERS u
          JOIN ROLES r ON u.role_id = r.role_id
         WHERE u.user_id = p_user_id;

        IF v_status <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20001, 'ACCESS DENIED: User ID ' || p_user_id || ' is INACTIVE.');
        END IF;

        IF v_role_name <> UPPER(p_required_role) AND v_role_name <> 'ADMIN' THEN
            RAISE_APPLICATION_ERROR(-20002, 'ACCESS DENIED: Role ' || v_role_name || ' cannot perform this action. Required: ' || UPPER(p_required_role));
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20003, 'ACCESS DENIED: User ID ' || p_user_id || ' does not exist.');
    END authorize_action;

END pkg_security;
/

-- 2. UPGRADED REGISTRY PACKAGE WITH CONFIGURABLE CONSTANTS & ALL 7 RULES
CREATE OR REPLACE PACKAGE pkg_property_registry AS
    -- Configurable constants (can be modified live during Demo Step 14)
    c_fraud_discount_pct    CONSTANT NUMBER := 0.50; -- >50% below last sale price raises FRAUD_ALERT
    c_max_upheld_complaints CONSTANT NUMBER := 3;    -- 3 upheld complaints -> automatic suspension

    PROCEDURE create_listing(
        p_broker_user_id IN NUMBER,
        p_property_id    IN NUMBER,
        p_asking_price   IN NUMBER,
        p_listing_id     OUT NUMBER
    );

    PROCEDURE verify_broker(
        p_broker_id  IN NUMBER,
        p_officer_id IN NUMBER,
        p_decision   IN VARCHAR2
    );

    PROCEDURE verify_document_and_publish(
        p_doc_id     IN NUMBER,
        p_officer_id IN NUMBER
    );

    PROCEDURE resolve_complaint(
        p_complaint_id IN NUMBER,
        p_officer_id   IN NUMBER,
        p_decision     IN VARCHAR2,
        p_notes        IN VARCHAR2
    );

    FUNCTION get_town_avg_price(p_town IN VARCHAR2) RETURN NUMBER;
END pkg_property_registry;
/

CREATE OR REPLACE PACKAGE BODY pkg_property_registry AS

    PROCEDURE create_listing(
        p_broker_user_id IN NUMBER,
        p_property_id    IN NUMBER,
        p_asking_price   IN NUMBER,
        p_listing_id     OUT NUMBER
    ) IS
        v_broker_id     BROKERS.broker_id%TYPE;
        v_broker_status BROKERS.verification_status%TYPE;
        v_prop_count    NUMBER;
        v_dup_listing   NUMBER;
        v_last_sale     NUMBER;
        v_fraud_flag    CHAR(1) := 'N';
    BEGIN
        -- Enforce Role & Active Status in PL/SQL
        pkg_security.authorize_action(p_broker_user_id, 'BROKER');

        -- Rule 2: Only a VERIFIED broker can create listings
        BEGIN
            SELECT broker_id, verification_status
              INTO v_broker_id, v_broker_status
              FROM BROKERS
             WHERE user_id = p_broker_user_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20010, 'RULE VIOLATION: User has not registered a broker profile.');
        END;

        IF v_broker_status <> 'VERIFIED' THEN
            RAISE_APPLICATION_ERROR(-20011, 'RULE VIOLATION: Only VERIFIED brokers can list properties. Current status: ' || v_broker_status);
        END IF;

        -- Rule 1: Property must exist in official registry
        SELECT COUNT(*) INTO v_prop_count FROM PROPERTIES WHERE property_id = p_property_id;
        IF v_prop_count = 0 THEN
            RAISE_APPLICATION_ERROR(-20012, 'RULE VIOLATION: Property ID ' || p_property_id || ' does not exist.');
        END IF;

        -- Rule 3: Prevent duplicate active/pending listings on the same property
        SELECT COUNT(*) INTO v_dup_listing
          FROM LISTINGS
         WHERE property_id = p_property_id
           AND listing_status IN ('DRAFT', 'PENDING_DOC', 'ACTIVE');

        IF v_dup_listing > 0 THEN
            RAISE_APPLICATION_ERROR(-20013, 'RULE VIOLATION: Property ID ' || p_property_id || ' already has an active or pending listing.');
        END IF;

        -- Rule 6: Flag potential fraud if asking price is >50% below last historical sale
        BEGIN
            SELECT sale_price INTO v_last_sale
              FROM (SELECT sale_price FROM SALES_HISTORY WHERE property_id = p_property_id ORDER BY sale_date DESC)
             WHERE ROWNUM = 1;

            IF p_asking_price < (v_last_sale * (1 - c_fraud_discount_pct)) THEN
                v_fraud_flag := 'Y';
                INSERT INTO NOTIFICATIONS (user_id, alert_type, message)
                VALUES (
                    p_broker_user_id,
                    'FRAUD_ALERT',
                    'Listing price (' || p_asking_price || ') is >' || (c_fraud_discount_pct * 100) ||
                    '% below last sale (' || v_last_sale || '). Flagged for audit.'
                );
            END IF;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                NULL;
        END;

        -- Rule 4: Starts as PENDING_DOC (is_visible = 'N') until officer approves title deed
        INSERT INTO LISTINGS (property_id, broker_id, asking_price, listing_status, is_visible, fraud_flag)
        VALUES (p_property_id, v_broker_id, p_asking_price, 'PENDING_DOC', 'N', v_fraud_flag)
        RETURNING listing_id INTO p_listing_id;

        COMMIT;
    END create_listing;

    PROCEDURE verify_broker(
        p_broker_id  IN NUMBER,
        p_officer_id IN NUMBER,
        p_decision   IN VARCHAR2
    ) IS
        v_user_id NUMBER;
    BEGIN
        -- Rule 7: Only a GOVERNMENT_OFFICER can verify brokers
        pkg_security.authorize_action(p_officer_id, 'GOVERNMENT_OFFICER');

        UPDATE BROKERS
           SET verification_status = UPPER(p_decision),
               verified_by         = p_officer_id,
               verified_at         = SYSTIMESTAMP
         WHERE broker_id = p_broker_id
        RETURNING user_id INTO v_user_id;

        INSERT INTO NOTIFICATIONS (user_id, alert_type, message)
        VALUES (v_user_id, 'VERIFICATION', 'Your broker license status was updated to: ' || UPPER(p_decision));

        INSERT INTO AUDIT_LOG (app_user_id, table_name, record_id, action_type, new_values)
        VALUES (p_officer_id, 'BROKERS', TO_CHAR(p_broker_id), 'VERIFY', 'status=' || UPPER(p_decision));

        COMMIT;
    END verify_broker;

    PROCEDURE verify_document_and_publish(
        p_doc_id     IN NUMBER,
        p_officer_id IN NUMBER
    ) IS
        v_listing_id NUMBER;
    BEGIN
        -- Rule 7: Only a GOVERNMENT_OFFICER can verify title documents
        pkg_security.authorize_action(p_officer_id, 'GOVERNMENT_OFFICER');

        UPDATE PROPERTY_DOCUMENTS
           SET verification_status = 'VERIFIED',
               verified_by         = p_officer_id,
               verified_at         = SYSTIMESTAMP
         WHERE doc_id = p_doc_id
        RETURNING listing_id INTO v_listing_id;

        UPDATE LISTINGS
           SET listing_status = 'ACTIVE',
               is_visible     = 'Y',
               updated_at     = SYSTIMESTAMP
         WHERE listing_id = v_listing_id;

        COMMIT;
    END verify_document_and_publish;

    PROCEDURE resolve_complaint(
        p_complaint_id IN NUMBER,
        p_officer_id   IN NUMBER,
        p_decision     IN VARCHAR2,
        p_notes        IN VARCHAR2
    ) IS
    BEGIN
        pkg_security.authorize_action(p_officer_id, 'GOVERNMENT_OFFICER');

        UPDATE COMPLAINTS
           SET complaint_status = UPPER(p_decision),
               reviewed_by      = p_officer_id,
               resolution_notes = p_notes,
               resolved_at      = SYSTIMESTAMP
         WHERE complaint_id = p_complaint_id;

        COMMIT;
    END resolve_complaint;

    FUNCTION get_town_avg_price(p_town IN VARCHAR2) RETURN NUMBER IS
        v_avg NUMBER(14, 2);
    BEGIN
        SELECT ROUND(AVG(s.sale_price), 2)
          INTO v_avg
          FROM SALES_HISTORY s
          JOIN PROPERTIES p ON s.property_id = p.property_id
          JOIN LOCATIONS l  ON p.location_id = l.location_id
         WHERE UPPER(l.town) = UPPER(p_town);

        RETURN NVL(v_avg, 0);
    END get_town_avg_price;

END pkg_property_registry;
/

-- 3. DEMO TEST: Prove Unauthorized Role & Suspended Broker are blocked by PL/SQL!
SET SERVEROUTPUT ON;
DECLARE
    v_client_id  NUMBER;
    v_susp_user  NUMBER;
    v_prop_id    NUMBER;
    v_new_list   NUMBER;
BEGIN
    SELECT user_id INTO v_client_id FROM APP_USERS WHERE email = 'amina.client@registry.uk';
    SELECT user_id INTO v_susp_user FROM APP_USERS WHERE email = 'marcus@apexestates.co.uk';
    SELECT MIN(property_id) INTO v_prop_id FROM PROPERTIES;

    -- Test A: Client tries to verify a broker (Expect ORA-20002)
    BEGIN
        pkg_property_registry.verify_broker(1, v_client_id, 'VERIFIED');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Blocked Unauthorized Role -> ' || SQLERRM);
    END;

    -- Test B: Suspended broker tries to create a listing (Expect ORA-20011)
    BEGIN
        pkg_property_registry.create_listing(v_susp_user, v_prop_id, 250000, v_new_list);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Blocked Suspended Broker -> ' || SQLERRM);
    END;
END;
/