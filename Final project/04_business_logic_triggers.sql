-- ============================================================================
-- FILE: 04_business_logic_triggers.sql
-- PROJECT: Verified Property and Broker Registry (INSY 8311)
-- AUTHOR: Ineza Ange Promise (ID: 29803)
-- PURPOSE: Triggers (Audit Trail, 3-Strike Broker Suspension, Price Outlier Alert)
--          and Core Registry Package (Broker Verification, Doc Approval, Analytics)
-- ============================================================================

-- 1. TRIGGER: Automatic Audit Log on LISTINGS changes (WHO, WHAT, WHEN)
CREATE OR REPLACE TRIGGER trg_audit_listings
AFTER INSERT OR UPDATE OR DELETE ON LISTINGS
FOR EACH ROW
DECLARE
    v_action    VARCHAR2(20);
    v_record_id VARCHAR2(60);
    v_old_vals  VARCHAR2(1000);
    v_new_vals  VARCHAR2(1000);
BEGIN
    IF INSERTING THEN
        v_action    := 'INSERT';
        v_record_id := TO_CHAR(:NEW.listing_id);
        v_new_vals  := 'prop_id=' || :NEW.property_id || ', price=' || :NEW.asking_price ||
                       ', status=' || :NEW.listing_status || ', visible=' || :NEW.is_visible;
    ELSIF UPDATING THEN
        v_action    := 'UPDATE';
        v_record_id := TO_CHAR(:NEW.listing_id);
        v_old_vals  := 'price=' || :OLD.asking_price || ', status=' || :OLD.listing_status ||
                       ', visible=' || :OLD.is_visible || ', fraud=' || :OLD.fraud_flag;
        v_new_vals  := 'price=' || :NEW.asking_price || ', status=' || :NEW.listing_status ||
                       ', visible=' || :NEW.is_visible || ', fraud=' || :NEW.fraud_flag;
    ELSIF DELETING THEN
        v_action    := 'DELETE';
        v_record_id := TO_CHAR(:OLD.listing_id);
        v_old_vals  := 'prop_id=' || :OLD.property_id || ', status=' || :OLD.listing_status;
    END IF;

    INSERT INTO AUDIT_LOG (table_name, record_id, action_type, old_values, new_values)
    VALUES ('LISTINGS', v_record_id, v_action, v_old_vals, v_new_vals);
END;
/

-- 2. TRIGGER: Price Outlier & Fraud Flag Check against PRICE_FORECASTS
CREATE OR REPLACE TRIGGER trg_listing_price_guard
BEFORE INSERT OR UPDATE OF asking_price ON LISTINGS
FOR EACH ROW
DECLARE
    v_town            VARCHAR2(80);
    v_type_code       CHAR(1);
    v_predicted_price NUMBER(14, 2);
    v_broker_user_id  NUMBER;
BEGIN
    SELECT l.town, p.type_code
      INTO v_town, v_type_code
      FROM PROPERTIES p
      JOIN LOCATIONS l ON p.location_id = l.location_id
     WHERE p.property_id = :NEW.property_id;

    BEGIN
        SELECT predicted_price
          INTO v_predicted_price
          FROM PRICE_FORECASTS
         WHERE UPPER(town) = UPPER(v_town)
           AND type_code = v_type_code
           AND ROWNUM = 1;

        -- Flag listing if asking price exceeds 150% of predicted market benchmark
        IF :NEW.asking_price > (v_predicted_price * 1.50) THEN
            :NEW.fraud_flag := 'Y';

            SELECT user_id INTO v_broker_user_id
              FROM BROKERS WHERE broker_id = :NEW.broker_id;

            INSERT INTO NOTIFICATIONS (user_id, alert_type, message)
            VALUES (
                v_broker_user_id,
                'PRICE_WARNING',
                'Asking price (' || :NEW.asking_price || ') exceeds 150% of forecast (' ||
                v_predicted_price || ') for ' || v_town || '. Listing flagged for review.'
            );
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            NULL;
    END;
END;
/

-- 3. TRIGGER: 3-Strike Automatic Broker Suspension when Complaint is UPHELD
CREATE OR REPLACE TRIGGER trg_complaint_three_strikes
AFTER UPDATE OF complaint_status ON COMPLAINTS
FOR EACH ROW
WHEN (NEW.complaint_status = 'UPHELD' AND OLD.complaint_status <> 'UPHELD')
DECLARE
    v_new_strikes    NUMBER;
    v_broker_user_id NUMBER;
BEGIN
    UPDATE BROKERS
       SET upheld_complaints = upheld_complaints + 1
     WHERE broker_id = :NEW.broker_id
    RETURNING upheld_complaints, user_id INTO v_new_strikes, v_broker_user_id;

    IF v_new_strikes >= 3 THEN
        UPDATE BROKERS
           SET verification_status = 'SUSPENDED'
         WHERE broker_id = :NEW.broker_id;

        UPDATE LISTINGS
           SET listing_status = 'HIDDEN',
               is_visible     = 'N',
               updated_at     = SYSTIMESTAMP
         WHERE broker_id = :NEW.broker_id
           AND listing_status IN ('ACTIVE', 'PENDING_DOC');

        INSERT INTO NOTIFICATIONS (user_id, alert_type, message)
        VALUES (
            v_broker_user_id,
            'SUSPENSION',
            'Account suspended automatically after reaching ' || v_new_strikes || ' upheld complaints.'
        );
    END IF;
END;
/

-- 4. CORE REGISTRY PACKAGE (Procedures & Analytical Function)
CREATE OR REPLACE PACKAGE pkg_property_registry AS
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

    PROCEDURE verify_broker(
        p_broker_id  IN NUMBER,
        p_officer_id IN NUMBER,
        p_decision   IN VARCHAR2
    ) IS
        v_user_id NUMBER;
    BEGIN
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

-- 5. ANALYTICAL VIEW: Town & Property Type Market Summary
CREATE OR REPLACE VIEW vw_west_midlands_market_summary AS
SELECT l.town,
       pt.type_name AS property_type,
       COUNT(s.sale_id) AS total_sales,
       ROUND(MIN(s.sale_price), 2) AS min_price,
       ROUND(AVG(s.sale_price), 2) AS avg_price,
       ROUND(MAX(s.sale_price), 2) AS max_price
  FROM SALES_HISTORY s
  JOIN PROPERTIES p      ON s.property_id = p.property_id
  JOIN LOCATIONS l       ON p.location_id = l.location_id
  JOIN PROPERTY_TYPES pt ON p.type_code = pt.type_code
 GROUP BY l.town, pt.type_name;