-- ============================================================================
-- PROJECT: SmartTrade & Freight Logistics Risk Management System (STFL-RMS)
-- SCRIPT : 01_schema_tables.sql
-- PURPOSE: Creates sequences, 16 normalized relational tables, named
--          constraints (PRIMARY KEY, FOREIGN KEY, UNIQUE, CHECK), and indexes in dependency order.
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ----------------------------------------------------------------------------
-- SECTION 1: SEQUENCES FOR PRIMARY KEY GENERATION
-- ----------------------------------------------------------------------------
CREATE SEQUENCE seq_roles        START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_role_perms   START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_app_users    START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_ship_modes   START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_geo_loc      START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_customers    START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_prod_cat     START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_products     START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_orders       START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_order_items  START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_payments     START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_shipments    START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_risk_rev     START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_ship_alerts  START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_audit_log    START WITH 1 INCREMENT BY 1 NOCACHE;

-- ----------------------------------------------------------------------------
-- SECTION 2: TIER 1 - INDEPENDENT PARENT / LOOKUP TABLES
-- ----------------------------------------------------------------------------

-- 1. ROLES: Defines the four authorized system roles
CREATE TABLE roles (
    role_id     NUMBER          NOT NULL,
    role_name   VARCHAR2(30)    NOT NULL,
    description VARCHAR2(200),
    CONSTRAINT pk_roles      PRIMARY KEY (role_id),
    CONSTRAINT uq_roles_name UNIQUE (role_name),
    CONSTRAINT ck_roles_name CHECK (role_name IN ('MERCHANT', 'DISPATCHER', 'RISK_OFFICER', 'ADMIN'))
);

-- 2. SHIPPING_MODES: Defines service tiers and maximum SLA transit days (Rule 4)
CREATE TABLE shipping_modes (
    shipping_mode_id NUMBER       NOT NULL,
    mode_name        VARCHAR2(30) NOT NULL,
    max_sla_days     NUMBER(2)    NOT NULL,
    description      VARCHAR2(200),
    CONSTRAINT pk_ship_modes     PRIMARY KEY (shipping_mode_id),
    CONSTRAINT uq_ship_mode_name UNIQUE (mode_name),
    CONSTRAINT ck_ship_sla_days  CHECK (max_sla_days >= 0)
);

-- 3. GEO_LOCATIONS: Normalized markets, regions, countries, and cities
CREATE TABLE geo_locations (
    location_id    NUMBER        NOT NULL,
    market         VARCHAR2(50)  NOT NULL,
    region         VARCHAR2(60)  NOT NULL,
    country        VARCHAR2(80)  NOT NULL,
    state_province VARCHAR2(80)  DEFAULT 'UNKNOWN' NOT NULL,
    city           VARCHAR2(80)  DEFAULT 'UNKNOWN' NOT NULL,
    postal_code    VARCHAR2(25)  DEFAULT 'UNKNOWN' NOT NULL,
    CONSTRAINT pk_geo_loc     PRIMARY KEY (location_id),
    CONSTRAINT uq_geo_nat_key UNIQUE (market, region, country, state_province, city, postal_code)
);

-- 4. PRODUCT_CATEGORIES: Product category and department taxonomy
CREATE TABLE product_categories (
    category_id        NUMBER        NOT NULL,
    source_category_id NUMBER,
    category_name      VARCHAR2(100) NOT NULL,
    department_name    VARCHAR2(100) DEFAULT 'GENERAL' NOT NULL,
    CONSTRAINT pk_prod_cat      PRIMARY KEY (category_id),
    CONSTRAINT uq_cat_src_id    UNIQUE (source_category_id),
    CONSTRAINT uq_cat_name_dept UNIQUE (category_name, department_name)
);

-- ----------------------------------------------------------------------------
-- SECTION 3: TIER 2 - LEVEL-1 CHILD TABLES
-- ----------------------------------------------------------------------------

-- 5. ROLE_PERMISSIONS: Maps allowed action codes to each role (Rule 1)
CREATE TABLE role_permissions (
    role_perm_id    NUMBER       NOT NULL,
    role_id         NUMBER       NOT NULL,
    permission_code VARCHAR2(40) NOT NULL,
    description     VARCHAR2(200),
    CONSTRAINT pk_role_perms   PRIMARY KEY (role_perm_id),
    CONSTRAINT fk_rp_role      FOREIGN KEY (role_id) REFERENCES roles (role_id),
    CONSTRAINT uq_rp_role_perm UNIQUE (role_id, permission_code)
);

-- 6. APP_USERS: System users, assigned roles, and active status (Rule 1)
CREATE TABLE app_users (
    user_id        NUMBER        NOT NULL,
    username       VARCHAR2(40)  NOT NULL,
    full_name      VARCHAR2(100) NOT NULL,
    email          VARCHAR2(120) NOT NULL,
    role_id        NUMBER        NOT NULL,
    account_status VARCHAR2(15)  DEFAULT 'ACTIVE' NOT NULL,
    created_at     TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT pk_app_users      PRIMARY KEY (user_id),
    CONSTRAINT fk_users_role     FOREIGN KEY (role_id) REFERENCES roles (role_id),
    CONSTRAINT uq_users_username UNIQUE (username),
    CONSTRAINT uq_users_email    UNIQUE (email),
    CONSTRAINT ck_users_status   CHECK (account_status IN ('ACTIVE', 'INACTIVE'))
);

-- 7. CUSTOMERS: Customer master profiles linked to home location
CREATE TABLE customers (
    customer_id        NUMBER       NOT NULL,
    source_customer_id NUMBER,
    first_name         VARCHAR2(80) NOT NULL,
    last_name          VARCHAR2(80) NOT NULL,
    segment            VARCHAR2(40) NOT NULL,
    location_id        NUMBER       NOT NULL,
    CONSTRAINT pk_customers   PRIMARY KEY (customer_id),
    CONSTRAINT fk_cust_loc    FOREIGN KEY (location_id) REFERENCES geo_locations (location_id),
    CONSTRAINT uq_cust_src_id UNIQUE (source_customer_id)
);

-- 8. PRODUCTS: Product catalog with positive unit price enforcement (Rule 6)
CREATE TABLE products (
    product_id        NUMBER        NOT NULL,
    source_product_id NUMBER,
    product_name      VARCHAR2(200) NOT NULL,
    category_id       NUMBER        NOT NULL,
    unit_price        NUMBER(12,2)  NOT NULL,
    product_status    VARCHAR2(20)  DEFAULT 'ACTIVE' NOT NULL,
    CONSTRAINT pk_products    PRIMARY KEY (product_id),
    CONSTRAINT fk_prod_cat    FOREIGN KEY (category_id) REFERENCES product_categories (category_id),
    CONSTRAINT uq_prod_src_id UNIQUE (source_product_id),
    CONSTRAINT ck_prod_price  CHECK (unit_price > 0),
    CONSTRAINT ck_prod_status CHECK (product_status IN ('ACTIVE', 'DISCONTINUED'))
);

-- ----------------------------------------------------------------------------
-- SECTION 4: TIER 3 - POLICY CONFIGURATION & ORDER HEADERS
-- ----------------------------------------------------------------------------

-- 9. POLICY_CONFIG: Dynamic business rule thresholds adjustable by Admin
CREATE TABLE policy_config (
    policy_key   VARCHAR2(40)  NOT NULL,
    policy_value NUMBER(12,2)  NOT NULL,
    unit         VARCHAR2(20)  NOT NULL,
    description  VARCHAR2(250) NOT NULL,
    updated_by   NUMBER        NOT NULL,
    updated_at   TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT pk_policy_cfg  PRIMARY KEY (policy_key),
    CONSTRAINT fk_policy_user FOREIGN KEY (updated_by) REFERENCES app_users (user_id)
);

-- 10. ORDERS: Commercial trade order headers (Rules 2, 3, 5)
CREATE TABLE orders (
    order_id           NUMBER       NOT NULL,
    source_order_id    NUMBER,
    customer_id        NUMBER       NOT NULL,
    order_location_id  NUMBER       NOT NULL,
    created_by         NUMBER       NOT NULL,
    order_date         DATE         NOT NULL,
    order_status       VARCHAR2(25) DEFAULT 'PENDING' NOT NULL,
    is_suspected_fraud CHAR(1)      DEFAULT 'N' NOT NULL,
    gross_amount       NUMBER(12,2) DEFAULT 0 NOT NULL,
    discount_rate      NUMBER(6,4)  DEFAULT 0 NOT NULL,
    net_sales          NUMBER(12,2) DEFAULT 0 NOT NULL,
    net_profit         NUMBER(12,2) DEFAULT 0 NOT NULL,
    CONSTRAINT pk_orders     PRIMARY KEY (order_id),
    CONSTRAINT fk_ord_cust   FOREIGN KEY (customer_id)       REFERENCES customers (customer_id),
    CONSTRAINT fk_ord_loc    FOREIGN KEY (order_location_id) REFERENCES geo_locations (location_id),
    CONSTRAINT fk_ord_user   FOREIGN KEY (created_by)        REFERENCES app_users (user_id),
    CONSTRAINT uq_ord_src_id UNIQUE (source_order_id),
    CONSTRAINT ck_ord_status CHECK (order_status IN (
        'PENDING', 'APPROVED', 'BLOCKED_PROFIT', 'SUSPECTED_FRAUD', 'CANCELLED', 'COMPLETED'
    )),
    CONSTRAINT ck_ord_fraud  CHECK (is_suspected_fraud IN ('Y', 'N')),
    CONSTRAINT ck_ord_disc   CHECK (discount_rate BETWEEN 0 AND 1)
);

-- ----------------------------------------------------------------------------
-- SECTION 5: TIER 4 - LINE ITEMS, PAYMENTS, SHIPMENTS & RISK REVIEWS
-- ----------------------------------------------------------------------------

-- 11. ORDER_ITEMS: Individual order lines with quantity & price bounds (Rule 6)
CREATE TABLE order_items (
    order_item_id      NUMBER       NOT NULL,
    source_item_id     NUMBER,
    order_id           NUMBER       NOT NULL,
    product_id         NUMBER       NOT NULL,
    quantity           NUMBER(4)    NOT NULL,
    unit_price         NUMBER(12,2) NOT NULL,
    item_discount_rate NUMBER(6,4)  DEFAULT 0 NOT NULL,
    line_sales         NUMBER(12,2) DEFAULT 0 NOT NULL,
    line_profit        NUMBER(12,2) DEFAULT 0 NOT NULL,
    CONSTRAINT pk_order_items PRIMARY KEY (order_item_id),
    CONSTRAINT fk_oi_order    FOREIGN KEY (order_id)   REFERENCES orders (order_id),
    CONSTRAINT fk_oi_prod     FOREIGN KEY (product_id) REFERENCES products (product_id),
    CONSTRAINT uq_oi_src_id   UNIQUE (source_item_id),
    CONSTRAINT ck_oi_qty      CHECK (quantity BETWEEN 1 AND 50),
    CONSTRAINT ck_oi_price    CHECK (unit_price > 0),
    CONSTRAINT ck_oi_disc     CHECK (item_discount_rate BETWEEN 0 AND 1)
);

-- 12. PAYMENTS: 1:1 order settlement tracking (Rule 5)
CREATE TABLE payments (
    payment_id     NUMBER       NOT NULL,
    order_id       NUMBER       NOT NULL,
    payment_type   VARCHAR2(30) NOT NULL,
    payment_status VARCHAR2(20) DEFAULT 'PENDING' NOT NULL,
    amount_paid    NUMBER(12,2) DEFAULT 0 NOT NULL,
    payment_date   DATE,
    CONSTRAINT pk_payments   PRIMARY KEY (payment_id),
    CONSTRAINT fk_pay_order  FOREIGN KEY (order_id) REFERENCES orders (order_id),
    CONSTRAINT uq_pay_order  UNIQUE (order_id),
    CONSTRAINT ck_pay_type   CHECK (payment_type IN ('DEBIT', 'TRANSFER', 'CASH', 'PAYMENT')),
    CONSTRAINT ck_pay_status CHECK (payment_status IN ('PENDING', 'PAID', 'FAILED', 'REFUNDED'))
);

-- 13. SHIPMENTS: 1:1 freight dispatch and transit tracking (Rules 3, 4, 5, 7)
CREATE TABLE shipments (
    shipment_id            NUMBER       NOT NULL,
    order_id               NUMBER       NOT NULL,
    shipping_mode_id       NUMBER       NOT NULL,
    carrier_name           VARCHAR2(60),
    scheduled_transit_days NUMBER(3)    NOT NULL,
    dispatch_date          DATE,
    delivery_date          DATE,
    actual_transit_days    NUMBER(3),
    delivery_status        VARCHAR2(25) DEFAULT 'SCHEDULED' NOT NULL,
    CONSTRAINT pk_shipments   PRIMARY KEY (shipment_id),
    CONSTRAINT fk_ship_order  FOREIGN KEY (order_id)         REFERENCES orders (order_id),
    CONSTRAINT uq_ship_order  UNIQUE (order_id),
    CONSTRAINT fk_ship_mode   FOREIGN KEY (shipping_mode_id) REFERENCES shipping_modes (shipping_mode_id),
    CONSTRAINT ck_ship_sched  CHECK (scheduled_transit_days >= 0),
    CONSTRAINT ck_ship_status CHECK (delivery_status IN (
        'SCHEDULED', 'IN_TRANSIT', 'DELIVERED', 'DELAYED_RISK', 'CANCELLED'
    ))
);

-- 14. RISK_REVIEWS: Compliance investigation and override decisions (Rules 2 & 5)
CREATE TABLE risk_reviews (
    review_id      NUMBER        NOT NULL,
    order_id       NUMBER        NOT NULL,
    trigger_reason VARCHAR2(40)  NOT NULL,
    review_status  VARCHAR2(25)  DEFAULT 'PENDING' NOT NULL,
    reviewed_by    NUMBER,
    decision_notes VARCHAR2(400),
    created_at     TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    reviewed_at    TIMESTAMP,
    CONSTRAINT pk_risk_rev   PRIMARY KEY (review_id),
    CONSTRAINT fk_rr_order   FOREIGN KEY (order_id)    REFERENCES orders (order_id),
    CONSTRAINT fk_rr_user    FOREIGN KEY (reviewed_by) REFERENCES app_users (user_id),
    CONSTRAINT ck_rr_reason  CHECK (trigger_reason IN (
        'NEGATIVE_PROFIT', 'SUSPECTED_FRAUD', 'HIGH_VALUE_PENDING_PAY', 'MANUAL_AUDIT'
    )),
    CONSTRAINT ck_rr_status  CHECK (review_status IN ('PENDING', 'APPROVED_OVERRIDE', 'BLOCKED'))
);

-- ----------------------------------------------------------------------------
-- SECTION 6: TIER 5 - AUTOMATED ALERTS & AUDIT TRAIL
-- ----------------------------------------------------------------------------

-- 15. SHIPMENT_ALERTS: Automated late-delivery notifications (Rule 7)
CREATE TABLE shipment_alerts (
    alert_id         NUMBER        NOT NULL,
    shipment_id      NUMBER        NOT NULL,
    order_id         NUMBER        NOT NULL,
    scheduled_days   NUMBER(3)     NOT NULL,
    actual_days      NUMBER(3)     NOT NULL,
    delay_days       NUMBER(3)     NOT NULL,
    alert_status     VARCHAR2(20)  DEFAULT 'OPEN' NOT NULL,
    resolved_by      NUMBER,
    resolution_notes VARCHAR2(400),
    created_at       TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    resolved_at      TIMESTAMP,
    CONSTRAINT pk_ship_alerts PRIMARY KEY (alert_id),
    CONSTRAINT fk_sa_ship     FOREIGN KEY (shipment_id) REFERENCES shipments (shipment_id),
    CONSTRAINT fk_sa_order    FOREIGN KEY (order_id)    REFERENCES orders (order_id),
    CONSTRAINT fk_sa_user     FOREIGN KEY (resolved_by) REFERENCES app_users (user_id),
    CONSTRAINT ck_sa_status   CHECK (alert_status IN ('OPEN', 'RESOLVED'))
);

-- 16. AUDIT_LOG: Immutable governance log of all critical decisions & edits
CREATE TABLE audit_log (
    audit_id         NUMBER        NOT NULL,
    app_user_id      NUMBER,
    action_type      VARCHAR2(50)  NOT NULL,
    table_name       VARCHAR2(40)  NOT NULL,
    record_id        VARCHAR2(60)  NOT NULL,
    old_value        VARCHAR2(500),
    new_value        VARCHAR2(500),
    action_timestamp TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT pk_audit_log PRIMARY KEY (audit_id),
    CONSTRAINT fk_aud_user  FOREIGN KEY (app_user_id) REFERENCES app_users (user_id)
);

-- ----------------------------------------------------------------------------
-- SECTION 7: PERFORMANCE INDEXES ON FOREIGN KEYS & ANALYTICAL COLUMNS
-- ----------------------------------------------------------------------------
CREATE INDEX idx_orders_cust       ON orders (customer_id);
CREATE INDEX idx_orders_loc        ON orders (order_location_id);
CREATE INDEX idx_orders_date       ON orders (order_date);
CREATE INDEX idx_orders_status     ON orders (order_status);
CREATE INDEX idx_oi_order          ON order_items (order_id);
CREATE INDEX idx_oi_product        ON order_items (product_id);
CREATE INDEX idx_ship_mode         ON shipments (shipping_mode_id);
CREATE INDEX idx_ship_status       ON shipments (delivery_status);
CREATE INDEX idx_rr_order          ON risk_reviews (order_id);
CREATE INDEX idx_sa_shipment       ON shipment_alerts (shipment_id);
CREATE INDEX idx_audit_table_rec   ON audit_log (table_name, record_id);

PROMPT >>> 01_schema_tables.sql executed successfully.