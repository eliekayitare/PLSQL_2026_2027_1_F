-- ============================================
-- HECCMS - TABLE CREATION
-- Phase 1
-- ============================================

-- 1. HOUSEHOLDS
CREATE TABLE households (
    household_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    household_name VARCHAR2(100) NOT NULL,
    address VARCHAR2(255),
    city VARCHAR2(100),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 2. ROLES
CREATE TABLE roles (
    role_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    role_name VARCHAR2(50) NOT NULL UNIQUE,
    description VARCHAR2(255)
);

-- 3. USERS
CREATE TABLE users (
    user_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    household_id NUMBER,
    role_id NUMBER NOT NULL,
    username VARCHAR2(50) NOT NULL UNIQUE,
    password_hash VARCHAR2(255) NOT NULL,
    email VARCHAR2(100) UNIQUE,
    account_status VARCHAR2(20) DEFAULT 'ACTIVE',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_users_households
        FOREIGN KEY (household_id)
        REFERENCES households(household_id),

    CONSTRAINT fk_users_roles
        FOREIGN KEY (role_id)
        REFERENCES roles(role_id),

    CONSTRAINT chk_user_status
        CHECK (account_status IN ('ACTIVE', 'INACTIVE', 'SUSPENDED'))
);

-- 4. ROLE_PERMISSIONS
CREATE TABLE role_permissions (
    permission_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    role_id NUMBER NOT NULL,
    permission_name VARCHAR2(100) NOT NULL,
    description VARCHAR2(255),

    CONSTRAINT fk_permissions_roles
        FOREIGN KEY (role_id)
        REFERENCES roles(role_id),

    CONSTRAINT uq_role_permission
        UNIQUE (role_id, permission_name)
);

-- 5. METERS
CREATE TABLE meters (
    meter_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    household_id NUMBER NOT NULL,
    meter_number VARCHAR2(50) NOT NULL UNIQUE,
    meter_type VARCHAR2(30),
    installation_date DATE,
    meter_status VARCHAR2(20) DEFAULT 'ACTIVE',

    CONSTRAINT fk_meters_households
        FOREIGN KEY (household_id)
        REFERENCES households(household_id),

    CONSTRAINT chk_meter_status
        CHECK (meter_status IN ('ACTIVE', 'INACTIVE', 'FAULTY'))
);


-- 6. ELECTRICITY_READINGS
CREATE TABLE electricity_readings (
    reading_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    meter_id NUMBER NOT NULL,
    reading_date DATE NOT NULL,
    reading_time VARCHAR2(8),
    global_active_power NUMBER(10,4),
    global_reactive_power NUMBER(10,4),
    voltage NUMBER(10,3),
    global_intensity NUMBER(10,3),
    sub_metering_1 NUMBER(10,3),
    sub_metering_2 NUMBER(10,3),
    sub_metering_3 NUMBER(10,3),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_readings_meters
        FOREIGN KEY (meter_id)
        REFERENCES meters(meter_id),

    CONSTRAINT uq_meter_reading
        UNIQUE (meter_id, reading_date, reading_time)
);


-- 7. TARIFFS
CREATE TABLE tariffs (
    tariff_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    tariff_name VARCHAR2(100) NOT NULL,
    price_per_kwh NUMBER(10,4) NOT NULL,
    effective_from DATE NOT NULL,
    effective_to DATE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT chk_tariff_price
        CHECK (price_per_kwh > 0),

    CONSTRAINT chk_tariff_dates
        CHECK (effective_to IS NULL OR effective_to >= effective_from)
);

-- 8. ELECTRICITY_BILLS
CREATE TABLE electricity_bills (
    bill_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    household_id NUMBER NOT NULL,
    tariff_id NUMBER NOT NULL,
    billing_month DATE NOT NULL,
    total_consumption NUMBER(12,4) NOT NULL,
    total_cost NUMBER(12,2) NOT NULL,
    payment_status VARCHAR2(20) DEFAULT 'UNPAID',
    generated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_bills_households
        FOREIGN KEY (household_id)
        REFERENCES households(household_id),

    CONSTRAINT fk_bills_tariffs
        FOREIGN KEY (tariff_id)
        REFERENCES tariffs(tariff_id),

    CONSTRAINT chk_bill_consumption
        CHECK (total_consumption >= 0),

    CONSTRAINT chk_bill_cost
        CHECK (total_cost >= 0),

    CONSTRAINT chk_payment_status
        CHECK (payment_status IN ('PAID', 'UNPAID', 'OVERDUE')),

    CONSTRAINT uq_household_bill_month
        UNIQUE (household_id, billing_month)
);

DROP TABLE appliances CASCADE CONSTRAINTS;
DROP TABLE consumption_summaries CASCADE CONSTRAINTS;

-- 9. CONSUMPTION_ALERTS
CREATE TABLE consumption_alerts (
    alert_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    household_id NUMBER NOT NULL,
    alert_type VARCHAR2(50) NOT NULL,
    alert_message VARCHAR2(500),
    severity VARCHAR2(20) DEFAULT 'MEDIUM',
    alert_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    alert_status VARCHAR2(20) DEFAULT 'OPEN',

    CONSTRAINT fk_alerts_households
        FOREIGN KEY (household_id)
        REFERENCES households(household_id),

    CONSTRAINT chk_alert_severity
        CHECK (severity IN ('LOW', 'MEDIUM', 'HIGH', 'CRITICAL')),

    CONSTRAINT chk_alert_status
        CHECK (alert_status IN ('OPEN', 'RESOLVED'))
);

-- 10. CONSUMPTION_PREDICTIONS
CREATE TABLE consumption_predictions (
    prediction_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    household_id NUMBER NOT NULL,
    prediction_date DATE NOT NULL,
    predicted_consumption NUMBER(12,4),
    actual_consumption NUMBER(12,4),
    prediction_method VARCHAR2(100),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_predictions_households
        FOREIGN KEY (household_id)
        REFERENCES households(household_id)
);

-- 11. AUDIT_LOG
CREATE TABLE audit_log (
    audit_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id NUMBER,
    action_type VARCHAR2(50) NOT NULL,
    table_name VARCHAR2(100) NOT NULL,
    record_id NUMBER,
    action_details VARCHAR2(1000),
    action_timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_audit_users
        FOREIGN KEY (user_id)
        REFERENCES users(user_id)
);