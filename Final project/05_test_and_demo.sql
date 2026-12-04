-- ============================================================================
-- FILE: 05_test_and_demo.sql
-- PROJECT: Verified Property and Broker Registry (INSY 8311)
-- AUTHOR: Ineza Ange Promise (ID: 29803)
-- PURPOSE: End-to-end verification of triggers, procedures, functions, and views
-- ============================================================================
SET SERVEROUTPUT ON;

-- 1. Test Procedure: Officer verifies pending broker (Claire Bennett)
DECLARE
    v_broker_id  NUMBER;
    v_officer_id NUMBER;
BEGIN
    SELECT broker_id INTO v_broker_id FROM BROKERS WHERE license_number = 'UK-BRK-2026-9550';
    SELECT user_id INTO v_officer_id FROM APP_USERS WHERE email = 't.wright@landreg.gov.uk';

    pkg_property_registry.verify_broker(
        p_broker_id  => v_broker_id,
        p_officer_id => v_officer_id,
        p_decision   => 'VERIFIED'
    );
END;
/

-- 2. Test Procedure + Audit Trigger: Create pending listing/doc, approve it & auto-publish
DECLARE
    v_prop_id    NUMBER;
    v_broker_id  NUMBER;
    v_listing_id NUMBER;
    v_doc_id     NUMBER;
    v_officer_id NUMBER;
BEGIN
    SELECT property_id INTO v_prop_id
      FROM PROPERTIES p
     WHERE NOT EXISTS (SELECT 1 FROM LISTINGS l WHERE l.property_id = p.property_id)
       AND ROWNUM = 1;

    SELECT broker_id INTO v_broker_id FROM BROKERS WHERE license_number = 'UK-BRK-2026-8841';
    SELECT user_id INTO v_officer_id FROM APP_USERS WHERE email = 't.wright@landreg.gov.uk';

    INSERT INTO LISTINGS (property_id, broker_id, asking_price, listing_status, is_visible, fraud_flag)
    VALUES (v_prop_id, v_broker_id, 340000, 'PENDING_DOC', 'N', 'N')
    RETURNING listing_id INTO v_listing_id;

    INSERT INTO PROPERTY_DOCUMENTS (listing_id, property_id, doc_type, doc_reference_code, verification_status)
    VALUES (v_listing_id, v_prop_id, 'ENERGY_PERF_CERT', 'EPC-CERT-' || v_prop_id, 'PENDING')
    RETURNING doc_id INTO v_doc_id;

    pkg_property_registry.verify_document_and_publish(
        p_doc_id     => v_doc_id,
        p_officer_id => v_officer_id
    );
END;
/

-- 3. Test 3-Strike Suspension Trigger: Uphold 3rd complaint against Marcus Vance (UK-BRK-2026-9104)
DECLARE
    v_complaint_id NUMBER;
    v_officer_id   NUMBER;
BEGIN
    SELECT MIN(complaint_id) INTO v_complaint_id FROM COMPLAINTS WHERE complaint_status = 'OPEN';
    SELECT user_id INTO v_officer_id FROM APP_USERS WHERE email = 't.wright@landreg.gov.uk';

    pkg_property_registry.resolve_complaint(
        p_complaint_id => v_complaint_id,
        p_officer_id   => v_officer_id,
        p_decision     => 'UPHELD',
        p_notes        => 'Verified misleading listing details; third upheld strike triggers automatic suspension.'
    );
END;
/

-- 4. Test Analytical Function: Average property sale price in Birmingham
SELECT pkg_property_registry.get_town_avg_price('BIRMINGHAM') AS birmingham_avg_sale_price
  FROM DUAL;

-- 5. Verification Queries for Screenshots & Demo Walkthrough
SELECT broker_id, license_number, agency_name, verification_status, upheld_complaints
  FROM BROKERS;

SELECT listing_id, property_id, broker_id, asking_price, listing_status, is_visible
  FROM LISTINGS;

SELECT audit_id, table_name, record_id, action_type, old_values, new_values
  FROM AUDIT_LOG
 ORDER BY audit_id;

SELECT notification_id, user_id, alert_type, message
  FROM NOTIFICATIONS
 ORDER BY notification_id;

SELECT *
  FROM vw_west_midlands_market_summary
 WHERE ROWNUM <= 15
 ORDER BY total_sales DESC;