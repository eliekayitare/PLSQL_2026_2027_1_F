------ 1. CREATE LOOKUP TABLES
CREATE TABLE GENDERS (
gender_id NUMBER CONSTRAINT pk_genders PRIMARY KEY,
gender_name VARCHAR2(20) CONSTRAINT nn_gender_name NOT NULL,
CONSTRAINT uk_gender_name UNIQUE(gender_name)
);

CREATE TABLE BP_CATEGORIES (
category_id NUMBER CONSTRAINT pk_bp_categories PRIMARY KEY,
category_name VARCHAR2(50) CONSTRAINT nn_bp_cat_name NOT NULL,
min_systolic NUMBER NOT NULL,
max_systolic NUMBER NOT NULL,
min_diastolic NUMBER NOT NULL,
max_diastolic NUMBER NOT NULL
);

CREATE TABLE CHOLESTEROL_LEVELS (
level_id NUMBER CONSTRAINT pk_chol_levels PRIMARY KEY,
level_name VARCHAR2(50) NOT NULL,
description VARCHAR2(200)
);

CREATE TABLE GLUCOSE_LEVELS (
level_id NUMBER CONSTRAINT pk_gluc_levels PRIMARY KEY,
level_name VARCHAR2(50) NOT NULL,
description VARCHAR2(200)
);

CREATE TABLE RISK_LEVELS (
risk_level_id NUMBER CONSTRAINT pk_risk_levels PRIMARY KEY,
level_name VARCHAR2(50) NOT NULL,
min_score NUMBER NOT NULL,
max_score NUMBER NOT NULL
);

-- 2. CREATE CORE TABLES
CREATE TABLE ROLES (
role_id NUMBER CONSTRAINT pk_roles PRIMARY KEY,
role_name VARCHAR2(50) CONSTRAINT nn_role_name NOT NULL,
description VARCHAR2(200),
CONSTRAINT uk_role_name UNIQUE(role_name)
);

CREATE TABLE APP_USERS (
user_id NUMBER CONSTRAINT pk_app_users PRIMARY KEY,
username VARCHAR2(50) CONSTRAINT nn_username NOT NULL,
password_hash VARCHAR2(255) CONSTRAINT nn_password NOT NULL,
role_id NUMBER CONSTRAINT nn_user_role NOT NULL,
is_active NUMBER(1) DEFAULT 1 CONSTRAINT nn_user_active NOT NULL,
created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
CONSTRAINT fk_user_role FOREIGN KEY (role_id) REFERENCES ROLES(role_id),
CONSTRAINT ck_user_active CHECK (is_active IN (0,1)),
CONSTRAINT uk_username UNIQUE(username)
);

CREATE TABLE PATIENTS (
patient_id NUMBER CONSTRAINT pk_patients PRIMARY KEY,
national_id VARCHAR2(20),
age_days NUMBER CONSTRAINT nn_age NOT NULL,
gender_id NUMBER CONSTRAINT nn_patient_gender NOT NULL,
height_cm NUMBER CONSTRAINT nn_height NOT NULL,
weight_kg NUMBER(5,1) CONSTRAINT nn_weight NOT NULL,
created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
CONSTRAINT fk_patient_gender FOREIGN KEY (gender_id) REFERENCES GENDERS(gender_id),
CONSTRAINT uk_national_id UNIQUE(national_id),
CONSTRAINT ck_patient_age CHECK (age_days >= 6570), -- 18 years
CONSTRAINT ck_patient_height CHECK (height_cm BETWEEN 100 AND 250),
CONSTRAINT ck_patient_weight CHECK (weight_kg BETWEEN 30 AND 300)
);

-- 3. CREATE HEALTH & RECORDS
CREATE TABLE HEALTH_RECORDS (
record_id NUMBER CONSTRAINT pk_health_records PRIMARY KEY,
patient_id NUMBER CONSTRAINT nn_hr_patient NOT NULL,
assessment_date DATE DEFAULT SYSDATE NOT NULL,
ap_hi NUMBER CONSTRAINT nn_ap_hi NOT NULL,
ap_lo NUMBER CONSTRAINT nn_ap_lo NOT NULL,
bp_category_id NUMBER, 
cholesterol_id NUMBER CONSTRAINT nn_chol_id NOT NULL,
gluc_id NUMBER CONSTRAINT nn_gluc_id NOT NULL,
smoke NUMBER(1) DEFAULT 0 NOT NULL,
alco NUMBER(1) DEFAULT 0 NOT NULL,
active NUMBER(1) DEFAULT 1 NOT NULL,
cardio_target NUMBER(1),
   
CONSTRAINT fk_hr_patient FOREIGN KEY (patient_id) REFERENCES PATIENTS(patient_id),
CONSTRAINT fk_hr_bp_cat FOREIGN KEY (bp_category_id) REFERENCES BP_CATEGORIES(category_id),
CONSTRAINT fk_hr_chol FOREIGN KEY (cholesterol_id) REFERENCES CHOLESTEROL_LEVELS(level_id),
CONSTRAINT fk_hr_gluc FOREIGN KEY (gluc_id) REFERENCES GLUCOSE_LEVELS(level_id),
CONSTRAINT ck_hr_bp_order CHECK (ap_hi > ap_lo),
CONSTRAINT ck_hr_bp_range CHECK (ap_hi BETWEEN 60 AND 250 AND ap_lo BETWEEN 40 AND 150),
CONSTRAINT ck_hr_smoke CHECK (smoke IN (0,1)),
CONSTRAINT ck_hr_alco CHECK (alco IN (0,1)),
CONSTRAINT ck_hr_active CHECK (active IN (0,1)),
CONSTRAINT ck_hr_cardio CHECK (cardio_target IN (0,1))
);

CREATE TABLE PREDICTION_MODELS (
model_id NUMBER CONSTRAINT pk_prediction_models PRIMARY KEY,
model_name VARCHAR2(100) NOT NULL,
algorithm_type VARCHAR2(50)
);

CREATE TABLE PREDICTIONS (
prediction_id NUMBER CONSTRAINT pk_predictions PRIMARY KEY,
patient_id NUMBER CONSTRAINT nn_pred_patient NOT NULL,
model_id NUMBER CONSTRAINT nn_pred_model NOT NULL,
risk_score NUMBER(5,2) NOT NULL,
risk_level_id NUMBER CONSTRAINT nn_pred_risk NOT NULL,
prediction_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
   
CONSTRAINT fk_pred_patient FOREIGN KEY (patient_id) REFERENCES PATIENTS(patient_id),
CONSTRAINT fk_pred_model FOREIGN KEY (model_id) REFERENCES PREDICTION_MODELS(model_id),
CONSTRAINT fk_pred_risk_level FOREIGN KEY (risk_level_id) REFERENCES RISK_LEVELS(risk_level_id), 
CONSTRAINT ck_pred_score CHECK (risk_score BETWEEN 0 AND 100)
);

CREATE TABLE ALERTS (
alert_id NUMBER CONSTRAINT pk_alerts PRIMARY KEY,
patient_id NUMBER CONSTRAINT nn_alert_patient NOT NULL,
record_id NUMBER,
alert_type VARCHAR2(50) NOT NULL,
message VARCHAR2(255) NOT NULL,
severity VARCHAR2(20) NOT NULL,
is_resolved NUMBER(1) DEFAULT 0,
created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
CONSTRAINT fk_alert_patient FOREIGN KEY (patient_id) REFERENCES PATIENTS(patient_id),
CONSTRAINT fk_alert_record FOREIGN KEY (record_id) REFERENCES HEALTH_RECORDS(record_id),
CONSTRAINT ck_alert_resolved CHECK (is_resolved IN (0,1))
);

-- 4. CREATE ETL, LOGGING & AI TABLES
CREATE TABLE STG_CARDIO (
stg_id NUMBER CONSTRAINT pk_stg_cardio PRIMARY KEY,
raw_data VARCHAR2(4000) NOT NULL,
load_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE LOAD_BATCHES (
batch_id NUMBER CONSTRAINT pk_load_batches PRIMARY KEY,
file_name VARCHAR2(100) NOT NULL,
load_start_time TIMESTAMP NOT NULL,
load_end_time TIMESTAMP,
status VARCHAR2(20) NOT NULL
);

CREATE TABLE REJECTED_ROWS (
reject_id NUMBER CONSTRAINT pk_rejected_rows PRIMARY KEY,
batch_id NUMBER NOT NULL,
raw_data VARCHAR2(4000) NOT NULL,
rejection_reason VARCHAR2(255) NOT NULL,
reject_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
CONSTRAINT fk_reject_batch FOREIGN KEY (batch_id) REFERENCES LOAD_BATCHES(batch_id)
);

CREATE TABLE DATA_QUALITY_RULES (
rule_id NUMBER CONSTRAINT pk_data_quality_rules PRIMARY KEY,
rule_name VARCHAR2(100) NOT NULL,
rule_sql VARCHAR2(1000) NOT NULL,
is_active NUMBER(1) DEFAULT 1,
CONSTRAINT ck_rule_active CHECK (is_active IN (0,1))
);

CREATE TABLE AUDIT_LOG (
log_id NUMBER CONSTRAINT pk_audit_log PRIMARY KEY,
user_id NUMBER NOT NULL,
table_name VARCHAR2(50) NOT NULL,
action_type VARCHAR2(20) NOT NULL,
record_id NUMBER,
action_timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
old_value CLOB,
new_value CLOB,
CONSTRAINT fk_audit_user FOREIGN KEY (user_id) REFERENCES APP_USERS(user_id)
);

CREATE TABLE AI_QUERY_LOG (
query_id NUMBER CONSTRAINT pk_ai_query_log PRIMARY KEY,
user_id NUMBER NOT NULL,
prompt_text CLOB NOT NULL,
ai_response CLOB,
query_timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
CONSTRAINT fk_ai_user FOREIGN KEY (user_id) REFERENCES APP_USERS(user_id)
);

--==========6. CREATE INDEXES (For Performance)
CREATE INDEX idx_users_role ON APP_USERS(role_id);
CREATE INDEX idx_patients_gender ON PATIENTS(gender_id);
CREATE INDEX idx_hr_patient ON HEALTH_RECORDS(patient_id);
CREATE INDEX idx_hr_date ON HEALTH_RECORDS(assessment_date);
CREATE INDEX idx_pred_patient ON PREDICTIONS(patient_id);
CREATE INDEX idx_pred_model ON PREDICTIONS(model_id);

----================================================================================================
----===================== PROVE THAT TABLE AND CONSTRAINTS EXIST ====================================

SELECT table_name,
COUNT(CASE WHEN c.constraint_type = 'P' THEN 1 END) AS pk,
COUNT(CASE WHEN c.constraint_type = 'R' THEN 1 END) AS fk,
COUNT(CASE WHEN c.constraint_type = 'C' THEN 1 END) AS chk
FROM user_constraints GROUP BY table_name ORDER BY table_name;


----======================================================================