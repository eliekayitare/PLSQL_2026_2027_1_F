-- ============================================================================
-- FILE: 03_seed_brokers_users.sql
-- PROJECT: Verified Property and Broker Registry (INSY 8311)
-- AUTHOR: Ineza Ange Promise (ID: 29803)
-- PURPOSE: Seed realistic users, brokers, listings, documents, complaints,
--          and forecast benchmarks linked to real West Midlands properties
-- ============================================================================

-- 1. Seed Application Users across all 4 roles
INSERT INTO APP_USERS (role_id, full_name, email, phone, password_hash, status)
SELECT role_id, 'Amina Uwase', 'amina.client@registry.uk', '+44-7700-900101', 'HASH_CLIENT_01', 'ACTIVE'
  FROM ROLES WHERE role_name = 'CLIENT';

INSERT INTO APP_USERS (role_id, full_name, email, phone, password_hash, status)
SELECT role_id, 'David Kamanzi', 'david.client@registry.uk', '+44-7700-900102', 'HASH_CLIENT_02', 'ACTIVE'
  FROM ROLES WHERE role_name = 'CLIENT';

INSERT INTO APP_USERS (role_id, full_name, email, phone, password_hash, status)
SELECT role_id, 'Sarah Jenkins', 'sarah@midlandsprime.co.uk', '+44-7700-900201', 'HASH_BROKER_01', 'ACTIVE'
  FROM ROLES WHERE role_name = 'BROKER';

INSERT INTO APP_USERS (role_id, full_name, email, phone, password_hash, status)
SELECT role_id, 'Marcus Vance', 'marcus@apexestates.co.uk', '+44-7700-900202', 'HASH_BROKER_02', 'ACTIVE'
  FROM ROLES WHERE role_name = 'BROKER';

INSERT INTO APP_USERS (role_id, full_name, email, phone, password_hash, status)
SELECT role_id, 'Claire Bennett', 'claire.pending@newleaf.co.uk', '+44-7700-900203', 'HASH_BROKER_03', 'ACTIVE'
  FROM ROLES WHERE role_name = 'BROKER';

INSERT INTO APP_USERS (role_id, full_name, email, phone, password_hash, status)
SELECT role_id, 'Officer Thomas Wright', 't.wright@landreg.gov.uk', '+44-7700-900301', 'HASH_OFFICER_01', 'ACTIVE'
  FROM ROLES WHERE role_name = 'GOVERNMENT_OFFICER';

INSERT INTO APP_USERS (role_id, full_name, email, phone, password_hash, status)
SELECT role_id, 'Ineza Ange Promise', 'admin@registry.uk', '+44-7700-900401', 'HASH_ADMIN_01', 'ACTIVE'
  FROM ROLES WHERE role_name = 'ADMIN';

-- 2. Seed Brokers (2 Verified, 1 Pending verification)
INSERT INTO BROKERS (user_id, license_number, agency_name, verification_status, verified_by, verified_at, upheld_complaints)
VALUES (
    (SELECT user_id FROM APP_USERS WHERE email = 'sarah@midlandsprime.co.uk'),
    'UK-BRK-2026-8841',
    'Midlands Prime Realty Ltd',
    'VERIFIED',
    (SELECT user_id FROM APP_USERS WHERE email = 't.wright@landreg.gov.uk'),
    SYSTIMESTAMP - INTERVAL '15' DAY,
    0
);

INSERT INTO BROKERS (user_id, license_number, agency_name, verification_status, verified_by, verified_at, upheld_complaints)
VALUES (
    (SELECT user_id FROM APP_USERS WHERE email = 'marcus@apexestates.co.uk'),
    'UK-BRK-2026-9104',
    'Apex Urban Estates',
    'VERIFIED',
    (SELECT user_id FROM APP_USERS WHERE email = 't.wright@landreg.gov.uk'),
    SYSTIMESTAMP - INTERVAL '10' DAY,
    2
);

INSERT INTO BROKERS (user_id, license_number, agency_name, verification_status, upheld_complaints)
VALUES (
    (SELECT user_id FROM APP_USERS WHERE email = 'claire.pending@newleaf.co.uk'),
    'UK-BRK-2026-9550',
    'NewLeaf Property Group',
    'PENDING',
    0
);

-- 3. Seed Listings linked to actual imported PROPERTIES
INSERT INTO LISTINGS (property_id, broker_id, asking_price, listing_status, is_visible, fraud_flag)
VALUES (
    (SELECT MIN(property_id) FROM PROPERTIES),
    (SELECT broker_id FROM BROKERS WHERE license_number = 'UK-BRK-2026-8841'),
    265000,
    'ACTIVE',
    'Y',
    'N'
);

INSERT INTO LISTINGS (property_id, broker_id, asking_price, listing_status, is_visible, fraud_flag)
VALUES (
    (SELECT MIN(property_id) + 1 FROM PROPERTIES),
    (SELECT broker_id FROM BROKERS WHERE license_number = 'UK-BRK-2026-8841'),
    340000,
    'PENDING_DOC',
    'N',
    'N'
);

INSERT INTO LISTINGS (property_id, broker_id, asking_price, listing_status, is_visible, fraud_flag)
VALUES (
    (SELECT MIN(property_id) + 2 FROM PROPERTIES),
    (SELECT broker_id FROM BROKERS WHERE license_number = 'UK-BRK-2026-9104'),
    195000,
    'ACTIVE',
    'Y',
    'N'
);

-- 4. Seed Property Title Documents
INSERT INTO PROPERTY_DOCUMENTS (
    listing_id, property_id, doc_type, doc_reference_code, verification_status, verified_by, verified_at
)
SELECT l.listing_id,
       l.property_id,
       'OFFICIAL_TITLE_DEED',
       'HMLR-DEED-' || l.property_id,
       'VERIFIED',
       (SELECT user_id FROM APP_USERS WHERE email = 't.wright@landreg.gov.uk'),
       SYSTIMESTAMP - INTERVAL '5' DAY
  FROM LISTINGS l
 WHERE l.listing_status = 'ACTIVE';

INSERT INTO PROPERTY_DOCUMENTS (
    listing_id, property_id, doc_type, doc_reference_code, verification_status
)
SELECT l.listing_id,
       l.property_id,
       'ENERGY_PERF_CERT',
       'EPC-CERT-' || l.property_id,
       'PENDING'
  FROM LISTINGS l
 WHERE l.listing_status = 'PENDING_DOC';

-- 5. Seed Open Complaints (Ready to test 3-strike broker suspension trigger!)
INSERT INTO COMPLAINTS (client_user_id, broker_id, listing_id, reason, complaint_status)
VALUES (
    (SELECT user_id FROM APP_USERS WHERE email = 'amina.client@registry.uk'),
    (SELECT broker_id FROM BROKERS WHERE license_number = 'UK-BRK-2026-9104'),
    (SELECT MAX(listing_id) FROM LISTINGS),
    'Broker advertised inaccurate square footage and delayed title disclosure.',
    'OPEN'
);

-- 6. Seed Market Price Forecasts (Used for outlier/price-warning checks)
INSERT INTO PRICE_FORECASTS (town, type_code, forecast_month, predicted_price, model_used, mae_score)
VALUES ('BIRMINGHAM', 'D', DATE '2026-12-01', 415000, 'RandomForestRegressor', 14200.50);

INSERT INTO PRICE_FORECASTS (town, type_code, forecast_month, predicted_price, model_used, mae_score)
VALUES ('BIRMINGHAM', 'S', DATE '2026-12-01', 268000, 'RandomForestRegressor', 9850.00);

INSERT INTO PRICE_FORECASTS (town, type_code, forecast_month, predicted_price, model_used, mae_score)
VALUES ('BIRMINGHAM', 'T', DATE '2026-12-01', 212000, 'RandomForestRegressor', 8400.75);

INSERT INTO PRICE_FORECASTS (town, type_code, forecast_month, predicted_price, model_used, mae_score)
VALUES ('BIRMINGHAM', 'F', DATE '2026-12-01', 165000, 'RandomForestRegressor', 7120.00);

COMMIT;

-- Verify all 15 tables now have data
SELECT table_name, num_rows
  FROM user_tables
 ORDER BY table_name;