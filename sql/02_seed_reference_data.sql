-- ============================================================================
-- PROJECT: SmartTrade & Freight Logistics Risk Management System (STFL-RMS)
-- SCRIPT : 02_seed_reference_data.sql
-- PURPOSE: Populates ROLES, ROLE_PERMISSIONS, APP_USERS, SHIPPING_MODES, and
--          POLICY_CONFIG, then verifies tables and constraints in Oracle.
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;

-- ----------------------------------------------------------------------------
-- 1. SEED ROLES (4 System Roles)
-- ----------------------------------------------------------------------------
INSERT INTO roles (role_id, role_name, description) VALUES
    (seq_roles.NEXTVAL, 'ADMIN',        'System administrator: manages users, policies, ETL loads, and audits');
INSERT INTO roles (role_id, role_name, description) VALUES
    (seq_roles.NEXTVAL, 'MERCHANT',     'Sales representative: creates orders, applies discounts, views profitability');
INSERT INTO roles (role_id, role_name, description) VALUES
    (seq_roles.NEXTVAL, 'DISPATCHER',   'Logistics coordinator: assigns shipping modes, records dispatch/delivery, resolves delay alerts');
INSERT INTO roles (role_id, role_name, description) VALUES
    (seq_roles.NEXTVAL, 'RISK_OFFICER', 'Risk & compliance officer: audits fraud/loss orders, approves overrides & high-value shipments');

-- ----------------------------------------------------------------------------
-- 2. SEED ROLE_PERMISSIONS (Action-Level Access Matrix for Rule 1)
-- ----------------------------------------------------------------------------
-- ADMIN permissions (role_id = 1)
INSERT INTO role_permissions VALUES (seq_role_perms.NEXTVAL, 1, 'MANAGE_USERS',      'Create, activate, and deactivate user accounts');
INSERT INTO role_permissions VALUES (seq_role_perms.NEXTVAL, 1, 'UPDATE_POLICY',     'Modify dynamic business policy thresholds');
INSERT INTO role_permissions VALUES (seq_role_perms.NEXTVAL, 1, 'RUN_ETL',           'Execute staging data loading and view rejection reports');
INSERT INTO role_permissions VALUES (seq_role_perms.NEXTVAL, 1, 'VIEW_ANALYTICS',    'Access operational dashboards and audit logs');

-- MERCHANT permissions (role_id = 2)
INSERT INTO role_permissions VALUES (seq_role_perms.NEXTVAL, 2, 'CREATE_ORDER',      'Create new customer orders and add order items');
INSERT INTO role_permissions VALUES (seq_role_perms.NEXTVAL, 2, 'APPLY_DISCOUNT',    'Apply promotional discounts within policy limits');
INSERT INTO role_permissions VALUES (seq_role_perms.NEXTVAL, 2, 'CANCEL_ORDER',      'Cancel pending unshipped customer orders');
INSERT INTO role_permissions VALUES (seq_role_perms.NEXTVAL, 2, 'VIEW_ANALYTICS',    'View catalog prices and order profitability');

-- DISPATCHER permissions (role_id = 3)
INSERT INTO role_permissions VALUES (seq_role_perms.NEXTVAL, 3, 'ASSIGN_SHIPMENT',   'Assign shipping mode, carrier, and scheduled SLA');
INSERT INTO role_permissions VALUES (seq_role_perms.NEXTVAL, 3, 'RECORD_DISPATCH',   'Record physical dispatch date for cleared orders');
INSERT INTO role_permissions VALUES (seq_role_perms.NEXTVAL, 3, 'RECORD_DELIVERY',   'Record actual delivery date and transit days');
INSERT INTO role_permissions VALUES (seq_role_perms.NEXTVAL, 3, 'RESOLVE_ALERT',     'Resolve open late-delivery shipment alerts');
INSERT INTO role_permissions VALUES (seq_role_perms.NEXTVAL, 3, 'VIEW_ANALYTICS',    'Monitor shipment SLA performance');

-- RISK_OFFICER permissions (role_id = 4)
INSERT INTO role_permissions VALUES (seq_role_perms.NEXTVAL, 4, 'REVIEW_RISK',       'Investigate flagged fraud and negative-profit orders');
INSERT INTO role_permissions VALUES (seq_role_perms.NEXTVAL, 4, 'OVERRIDE_RISK',     'Approve authorized overrides for loss or high-value pending orders');
INSERT INTO role_permissions VALUES (seq_role_perms.NEXTVAL, 4, 'BLOCK_ORDER',       'Block high-risk or suspected fraudulent orders');
INSERT INTO role_permissions VALUES (seq_role_perms.NEXTVAL, 4, 'VIEW_ANALYTICS',    'Read compliance, risk, and audit reports');

-- ----------------------------------------------------------------------------
-- 3. SEED INITIAL APPLICATION USERS (Active + Inactive Test Accounts)
-- ----------------------------------------------------------------------------
INSERT INTO app_users (user_id, username, full_name, email, role_id, account_status) VALUES
    (seq_app_users.NEXTVAL, 'elissa.admin',   'Tuyumvire Elissa (Admin)',     'admin@stfl-rms.com',      1, 'ACTIVE');
INSERT INTO app_users (user_id, username, full_name, email, role_id, account_status) VALUES
    (seq_app_users.NEXTVAL, 'alice.merchant', 'Alice Mukamana (Merchant)',     'merchant@stfl-rms.com',   2, 'ACTIVE');
INSERT INTO app_users (user_id, username, full_name, email, role_id, account_status) VALUES
    (seq_app_users.NEXTVAL, 'bob.dispatch',   'Bob Habimana (Dispatcher)',     'dispatch@stfl-rms.com',   3, 'ACTIVE');
INSERT INTO app_users (user_id, username, full_name, email, role_id, account_status) VALUES
    (seq_app_users.NEXTVAL, 'claire.risk',    'Claire Uwase (Risk Officer)',   'risk@stfl-rms.com',       4, 'ACTIVE');
INSERT INTO app_users (user_id, username, full_name, email, role_id, account_status) VALUES
    (seq_app_users.NEXTVAL, 'david.inactive', 'David Niyonzima (Suspended)',   'inactive@stfl-rms.com',   2, 'INACTIVE');

-- ----------------------------------------------------------------------------
-- 4. SEED SHIPPING_MODES (Rule 4 SLA Transit Ceilings)
-- ----------------------------------------------------------------------------
INSERT INTO shipping_modes VALUES (seq_ship_modes.NEXTVAL, 'Same Day',       0, 'Urgent same-day delivery (0 scheduled transit days)');
INSERT INTO shipping_modes VALUES (seq_ship_modes.NEXTVAL, 'First Class',    1, 'Priority air/express freight (max 1 scheduled transit day)');
INSERT INTO shipping_modes VALUES (seq_ship_modes.NEXTVAL, 'Second Class',   2, 'Expedited regional freight (max 2 scheduled transit days)');
INSERT INTO shipping_modes VALUES (seq_ship_modes.NEXTVAL, 'Standard Class', 4, 'Economy surface/ocean freight (max 4 scheduled transit days)');

-- ----------------------------------------------------------------------------
-- 5. SEED POLICY_CONFIG (Configurable Business Rule Thresholds)
-- ----------------------------------------------------------------------------
INSERT INTO policy_config VALUES ('MAX_DISCOUNT_PCT',     25.00, 'PERCENT', 'Maximum promotional discount allowed without violation (Rule 2)', 1, SYSTIMESTAMP);
INSERT INTO policy_config VALUES ('MIN_PROFIT_AMOUNT',     0.00, 'USD',     'Minimum net profit required before risk review block (Rule 2)',   1, SYSTIMESTAMP);
INSERT INTO policy_config VALUES ('HIGH_VALUE_LIMIT',   1500.00, 'USD',     'Order value threshold requiring paid status or clearance (Rule 5)',1, SYSTIMESTAMP);
INSERT INTO policy_config VALUES ('MIN_LINE_QTY',          1.00, 'UNITS',   'Minimum allowed quantity per order line item (Rule 6)',           1, SYSTIMESTAMP);
INSERT INTO policy_config VALUES ('MAX_LINE_QTY',         50.00, 'UNITS',   'Maximum allowed quantity per order line item (Rule 6)',           1, SYSTIMESTAMP);
INSERT INTO policy_config VALUES ('HUB_MONTHLY_CAPACITY',6000.00,'ORDERS',  'Monthly hub order volume warning ceiling (Question 5)',           1, SYSTIMESTAMP);
INSERT INTO policy_config VALUES ('HUB_MAX_LATE_PCT',     50.00, 'PERCENT', 'Monthly late-delivery rate warning threshold (Question 5)',       1, SYSTIMESTAMP);

COMMIT;

-- ----------------------------------------------------------------------------
-- 6. VERIFICATION QUERIES (For Part 4 of Final Demo)
-- ----------------------------------------------------------------------------
SELECT table_name, num_rows
FROM user_tables
ORDER BY table_name;

SELECT table_name,
       SUM(CASE WHEN constraint_type = 'P' THEN 1 ELSE 0 END) AS pk_count,
       SUM(CASE WHEN constraint_type = 'R' THEN 1 ELSE 0 END) AS fk_count,
       SUM(CASE WHEN constraint_type = 'U' THEN 1 ELSE 0 END) AS uq_count,
       SUM(CASE WHEN constraint_type = 'C' THEN 1 ELSE 0 END) AS ck_count
FROM user_constraints
WHERE table_name NOT LIKE 'BIN$%'
GROUP BY table_name
ORDER BY table_name;

PROMPT >>> 02_seed_reference_data.sql executed successfully.



