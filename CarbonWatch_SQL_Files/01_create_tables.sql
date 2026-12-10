create table roles(role_id number not null,role_name varchar2(50) not null,CONSTRAINT pk_roles primary key (role_id),
CONSTRAINT uq_roles_role_name UNIQUE (role_name),CONSTRAINT ck_roles_role_name check (role_name IN ('CITIZEN','ANALYST','ADMIN')));

insert into roles (role_id,role_name) values (1,'CITIZEN');
insert into roles (role_id,role_name) values (2,'ANALYST');
insert into roles (role_id,role_name) values (3,'ADMIN');

create table app_users (user_id number GENERATED ALWAYS AS IDENTITY,
db_username varchar2(50) not null,
full_name varchar2(100) not null,
role_id number not null,
account_status varchar2(10) DEFAULT 'ACTIVE' not null,
created_at date DEFAULT  SYSDATE not null,
CONSTRAINT pk_app_users PRIMARY KEY (user_id),
CONSTRAINT uq_app_users_db_username UNIQUE (db_username),
CONSTRAINT fk_app_users_roles FOREIGN KEY (role_id) REFERENCES roles(role_id),
CONSTRAINT ck_app_users_account_status CHECK (account_status IN('ACTIVE','INACTIVE')));

COMMIT;

create table  countries (iso_code varchar2(3) not null,
country_name varchar2(100) not null,
is_east_africa char(1) DEFAULT 'N' not null,
CONSTRAINT pk_countries primary key (iso_code),
CONSTRAINT uq_countries_country_name unique (country_name),
CONSTRAINT ck_countries_is_east_africa check(is_east_africa IN ('Y', 'N')));


create table regions (region_id NUMBER GENERATED ALWAYS AS IDENTITY,
region_name varchar2(100) not null,
CONSTRAINT pk_regions PRIMARY KEY (region_id
),CONSTRAINT uq_regions_region_name UNIQUE (region_name)) ;

COMMIT;

create table country_yearly_data (data_id NUMBER GENERATED ALWAYS AS IDENTITY,
iso_code varchar2(3) not null,
data_year number(4) not null,
population number ,gdp number,
co2 number not null,
co2_per_capita number,
oil_co2 number,
gas_co2 number,
cement_co2 number,
methane number,
total_ghg number,
data_status varchar2(10) DEFAULT 'VALID' not null,
loaded_at date DEFAULT SYSDATE not null,
CONSTRAINT pk_country_yearly_data primary key (data_id),
CONSTRAINT fk_country_yearly_data_countries FOREIGN KEY (iso_code) REFERENCES countries (iso_code),
CONSTRAINT uq_country_yearly_data_country_year
 UNIQUE (iso_code, data_year),CONSTRAINT ck_country_yearly_data_year
CHECK (data_year BETWEEN 1750 AND 2100), CONSTRAINT ck_country_yearly_data_co2
CHECK (co2 >= 0), CONSTRAINT ck_country_yearly_data_status
CHECK (data_status IN ('VALID', 'PENDING')));

create table  region_yearly_data(data_id number GENERATED ALWAYS AS IDENTITY,
region_id  NUMBER NOT NULL, data_year NUMBER(4) NOT NULL,  
population NUMBER, gdp NUMBER,  co2  NUMBER, co2_per_capita  NUMBER,
 oil_co2 NUMBER, 
 gas_co2 NUMBER,
 cement_co2 NUMBER,
 methane NUMBER,
 total_ghg NUMBER, loaded_at DATE DEFAULT SYSDATE NOT NULL,
CONSTRAINT pk_region_yearly_data PRIMARY KEY (data_id),
CONSTRAINT fk_region_yearly_data_regions
FOREIGN KEY (region_id) REFERENCES regions (region_id),
CONSTRAINT uq_region_yearly_data_region_year
UNIQUE (region_id, data_year),
CONSTRAINT ck_region_yearly_data_year
CHECK (data_year BETWEEN 1750 AND 2100));

COMMIT;

create table rejected_rows(reject_id NUMBER GENERATED ALWAYS AS IDENTITY,
source_country  VARCHAR2(100),
source_iso_code VARCHAR2(20),
source_year  VARCHAR2(20),
source_co2  VARCHAR2(50),
reason_code VARCHAR2(20)  NOT NULL,
reject_reason VARCHAR2(200) NOT NULL,
rejected_at DATE DEFAULT SYSDATE NOT NULL,
CONSTRAINT pk_rejected_rows PRIMARY KEY (reject_id), 
CONSTRAINT ck_rejected_rows_reason_code
CHECK (reason_code IN ('MISSING_CO2', 'NEGATIVE_CO2', 'DUPLICATE_CO2', 'BAD_YEAR', 'OTHER')));


create table outlier_flags( flag_id  NUMBER GENERATED ALWAYS AS IDENTITY,
data_id NUMBER NOT NULL,
co2_per_capita NUMBER  NOT NULL,
limit_used NUMBER NOT NULL,
review_status   VARCHAR2(10) DEFAULT 'PENDING' NOT NULL,
reviewed_by  NUMBER, 
reviewed_at  DATE, 
decision_note VARCHAR2(200),
flagged_at  DATE  DEFAULT SYSDATE NOT NULL,
CONSTRAINT pk_outlier_flags PRIMARY KEY (flag_id),
CONSTRAINT uq_outlier_flags_data_id UNIQUE (data_id), 
CONSTRAINT fk_outlier_flags_data
FOREIGN KEY (data_id) REFERENCES country_yearly_data (data_id), 
CONSTRAINT fk_outlier_flags_app_users
FOREIGN KEY (reviewed_by) REFERENCES app_users (user_id), 
CONSTRAINT ck_outlier_flags_review_status
CHECK (review_status IN ('PENDING', 'APPROVED', 'REJECTED')),
CONSTRAINT ck_outlier_flags_decision
CHECK ((review_status = 'PENDING'  AND reviewed_by IS NULL)
OR (review_status <> 'PENDING' AND reviewed_by IS NOT NULL)));

COMMIT;


create table settings(setting_name   VARCHAR2(30)  NOT NULL,
setting_value  NUMBER  NOT NULL,
description    VARCHAR2(200), 
updated_by     NUMBER,
updated_at     DATE  DEFAULT SYSDATE NOT NULL,
CONSTRAINT pk_settings PRIMARY KEY (setting_name),
CONSTRAINT fk_settings_app_users
FOREIGN KEY (updated_by) REFERENCES app_users (user_id),
CONSTRAINT ck_settings_name
CHECK (setting_name IN ('ALERT_LIMIT_PERCENT', 'OUTLIER_LIMIT_PER_CAPITA')),
CONSTRAINT ck_settings_value CHECK (setting_value > 0));

INSERT INTO settings (setting_name, setting_value, description)
VALUES ('ALERT_LIMIT_PERCENT', 20, 'Alert if CO2 per person rises by more than this percent in one year');

INSERT INTO settings (setting_name, setting_value, description)
VALUES ('OUTLIER_LIMIT_PER_CAPITA', 100, 'CO2 per person above this value (tonnes) is flagged for the analyst');

create table alerts ( alert_id        NUMBER GENERATED ALWAYS AS IDENTITY,
iso_code  VARCHAR2(3)  NOT NULL, 
data_year NUMBER(4) NOT NULL, 
previous_value NUMBER  NOT NULL, 
current_value NUMBER NOT NULL,
change_percent  NUMBER NOT NULL, 
limit_used  NUMBER  NOT NULL, 
created_at DATE  DEFAULT SYSDATE NOT NULL,
CONSTRAINT pk_alerts PRIMARY KEY (alert_id),
CONSTRAINT fk_alerts_countries FOREIGN KEY (iso_code) REFERENCES countries (iso_code),
CONSTRAINT uq_alerts_country_year UNIQUE (iso_code, data_year)); 

commit;

create table audit_log(log_id       NUMBER GENERATED ALWAYS AS IDENTITY,
table_name   VARCHAR2(30)  NOT NULL,
action_type  VARCHAR2(20)  NOT NULL,
record_id    VARCHAR2(50),
old_value    VARCHAR2(400), 
new_value    VARCHAR2(400),
done_by      VARCHAR2(30)  DEFAULT USER NOT NULL, 
done_at      DATE          DEFAULT SYSDATE NOT NULL,
CONSTRAINT pk_audit_log PRIMARY KEY (log_id), 
CONSTRAINT ck_audit_log_action_type
CHECK (action_type IN ('INSERT', 'UPDATE', 'ROLE_CHANGE', 'DELETE_BLOCKED')));
 
create table predictions (prediction_id    NUMBER GENERATED ALWAYS AS IDENTITY,
iso_code         VARCHAR2(3)  NOT NULL,
target_year      NUMBER(4)    NOT NULL,
method_name      VARCHAR2(20) NOT NULL,
predicted_value  NUMBER       NOT NULL,
test_error       NUMBER,
is_chosen        CHAR(1)      DEFAULT 'N' NOT NULL,
created_at       DATE         DEFAULT SYSDATE NOT NULL,
CONSTRAINT pk_predictions PRIMARY KEY (prediction_id), 
CONSTRAINT fk_predictions_countries  FOREIGN KEY (iso_code) REFERENCES countries (iso_code),
CONSTRAINT uq_predictions_country_year_method UNIQUE (iso_code, target_year, method_name),
CONSTRAINT ck_predictions_method_name CHECK (method_name IN ('LINEAR_TREND', 'AVG_GROWTH')),
CONSTRAINT ck_predictions_is_chosen  CHECK (is_chosen IN ('Y', 'N')) ); 
  
COMMIT; 


-- Check: should show 12 project tables
SELECT COUNT(*) FROM user_tables
WHERE user_tables.table_name IN ('ROLES','APP_USERS','COUNTRIES','REGIONS',
      'COUNTRY_YEARLY_DATA','REGION_YEARLY_DATA','REJECTED_ROWS','OUTLIER_FLAGS',
      'SETTINGS','ALERTS','AUDIT_LOG','PREDICTIONS');

