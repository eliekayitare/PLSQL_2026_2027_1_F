set verify off
set serveroutput on size unlimited

declare
  l_count number;
begin
  if user <> 'NCD_CARE' then
    raise_application_error(-20001, 'connected as ' || user || ' - run this script as ncd_care');
  end if;
  select count(*) into l_count from user_tables where table_name = 'IMPORT_BATCHES';
  if l_count = 0 then
    raise_application_error(-20002, 'import_batches not found - run 01_staging_tables.sql first');
  end if;
end;
/

declare
  type t_list is table of varchar2(30);
  l_tables t_list := t_list(
    'notifications', 'alerts', 'referrals', 'follow_ups', 'care_plans', 'diagnoses',
    'risk_assessments', 'screenings', 'rejected_rows', 'brfss_respondents', 'audit_log',
    'system_config', 'patients', 'user_roles', 'app_users', 'health_centres', 'districts', 'roles');
begin
  for i in 1 .. l_tables.count loop
    begin
      execute immediate 'drop table ' || l_tables(i) || ' cascade constraints purge';
    exception
      when others then
        if sqlcode != -942 then raise; end if;   
    end;
  end loop;
end;
/

create table districts (
  district_id    number generated always as identity,
  district_name  varchar2(60) not null,
  province       varchar2(40),
  constraint pk_districts primary key (district_id),
  constraint uq_districts_name unique (district_name)
);

create table health_centres (
  centre_id     number generated always as identity,
  centre_name   varchar2(100) not null,
  district_id   number not null,
  centre_type   varchar2(30),
  constraint pk_health_centres primary key (centre_id),
  constraint fk_hc_district foreign key (district_id) references districts (district_id),
  constraint uq_hc_name_district unique (centre_name, district_id)
);

create table roles (
  role_id      number generated always as identity,
  role_name    varchar2(30) not null,
  description  varchar2(200),
  constraint pk_roles primary key (role_id),
  constraint uq_roles_name unique (role_name),
  constraint ck_roles_name check (role_name in ('Admin', 'Nurse', 'Doctor', 'District Health Manager'))
);

create table app_users (
  user_id        number generated always as identity,
  full_name      varchar2(100) not null,
  email          varchar2(120) not null,
  password_hash  varchar2(255) not null,
  centre_id      number,
  is_active      char(1) default 'Y' not null,
  created_at     timestamp default systimestamp not null,
  constraint pk_app_users primary key (user_id),
  constraint uq_users_email unique (email),
  constraint fk_users_centre foreign key (centre_id) references health_centres (centre_id),
  constraint ck_users_active check (is_active in ('Y', 'N'))
);

create table user_roles (
  user_id      number not null,
  role_id      number not null,
  assigned_at  timestamp default systimestamp not null,
  constraint pk_user_roles primary key (user_id, role_id),
  constraint fk_ur_user foreign key (user_id) references app_users (user_id),
  constraint fk_ur_role foreign key (role_id) references roles (role_id)
);

create table patients (
  patient_id            number generated always as identity,
  full_name             varchar2(100) not null,
  sex                   char(1) not null,
  date_of_birth         date not null,
  phone                 varchar2(20),
  district_id           number not null,
  registered_centre_id  number not null,
  registered_at         timestamp default systimestamp not null,
  constraint pk_patients primary key (patient_id),
  constraint uq_patients_phone unique (phone),
  constraint fk_pat_district foreign key (district_id) references districts (district_id),
  constraint fk_pat_centre foreign key (registered_centre_id) references health_centres (centre_id),
  constraint ck_patients_sex check (sex in ('M', 'F'))
);

create table system_config (
  config_key    varchar2(50),
  config_value  varchar2(200) not null,
  description   varchar2(300),
  updated_by    number,
  updated_at    timestamp default systimestamp not null,
  constraint pk_system_config primary key (config_key),
  constraint fk_cfg_user foreign key (updated_by) references app_users (user_id)
);

create table audit_log (
  log_id      number generated always as identity,
  user_id     number,
  table_name  varchar2(30) not null,
  record_id   varchar2(50),
  action      varchar2(10) not null,
  old_value   varchar2(4000),
  new_value   varchar2(4000),
  reason      varchar2(300),
  logged_at   timestamp default systimestamp not null,
  constraint pk_audit_log primary key (log_id),
  constraint fk_audit_user foreign key (user_id) references app_users (user_id),
  constraint ck_audit_action check (action in ('INSERT', 'UPDATE', 'DELETE'))
);

create table screenings (
  screening_id    number generated always as identity,
  patient_id      number not null,
  centre_id       number not null,
  screened_by     number not null,
  screening_date  date not null,
  bmi             number(4,1),
  systolic_bp     number(3),
  diastolic_bp    number(3),
  high_chol       number(1),
  smoker          number(1),
  phys_activity   number(1),
  gen_health      number(1),
  notes           varchar2(500),
  constraint pk_screenings primary key (screening_id),
  constraint fk_scr_patient foreign key (patient_id) references patients (patient_id),
  constraint fk_scr_centre foreign key (centre_id) references health_centres (centre_id),
  constraint fk_scr_by foreign key (screened_by) references app_users (user_id),
  constraint uq_scr_patient_day unique (patient_id, screening_date),
  constraint ck_scr_bmi check (bmi between 12 and 70),
  constraint ck_scr_systolic check (systolic_bp between 70 and 250),
  constraint ck_scr_diastolic check (diastolic_bp between 40 and 150),
  constraint ck_scr_bp_order check (systolic_bp > diastolic_bp),
  constraint ck_scr_high_chol check (high_chol in (0, 1)),
  constraint ck_scr_smoker check (smoker in (0, 1)),
  constraint ck_scr_activity check (phys_activity in (0, 1)),
  constraint ck_scr_gen_health check (gen_health between 1 and 5)
);

create table risk_assessments (
  assessment_id  number generated always as identity,
  screening_id   number not null,
  risk_score     number(5,4),
  risk_level     varchar2(10),
  method         varchar2(30),
  assessed_at    timestamp default systimestamp not null,
  constraint pk_risk_assessments primary key (assessment_id),
  constraint fk_risk_screening foreign key (screening_id) references screenings (screening_id),
  constraint uq_risk_screening_method unique (screening_id, method),
  constraint ck_risk_score check (risk_score between 0 and 1),
  constraint ck_risk_level check (risk_level in ('Low', 'Medium', 'High'))
);

create table diagnoses (
  diagnosis_id    number generated always as identity,
  patient_id      number not null,
  diagnosed_by    number not null,
  condition       varchar2(100) not null,
  diagnosis_date  date default sysdate not null,
  status          varchar2(12) default 'Suspected' not null,
  change_reason   varchar2(300),
  constraint pk_diagnoses primary key (diagnosis_id),
  constraint fk_diag_patient foreign key (patient_id) references patients (patient_id),
  constraint fk_diag_by foreign key (diagnosed_by) references app_users (user_id),
  constraint ck_diag_status check (status in ('Suspected', 'Confirmed', 'Ruled out'))
);

create table care_plans (
  plan_id       number generated always as identity,
  diagnosis_id  number not null,
  created_by    number not null,
  plan_details  varchar2(2000),
  start_date    date default sysdate not null,
  end_date      date,
  status        varchar2(10) default 'Active' not null,
  constraint pk_care_plans primary key (plan_id),
  constraint fk_plan_diagnosis foreign key (diagnosis_id) references diagnoses (diagnosis_id),
  constraint fk_plan_by foreign key (created_by) references app_users (user_id),
  constraint ck_plan_status check (status in ('Active', 'Completed', 'Cancelled')),
  constraint ck_plan_dates check (end_date is null or end_date >= start_date)
);

create table follow_ups (
  followup_id     number generated always as identity,
  patient_id      number not null,
  assessment_id   number,
  centre_id       number not null,
  scheduled_date  date not null,
  completed_date  date,
  status          varchar2(10) default 'Pending' not null,
  constraint pk_follow_ups primary key (followup_id),
  constraint fk_fu_patient foreign key (patient_id) references patients (patient_id),
  constraint fk_fu_assessment foreign key (assessment_id) references risk_assessments (assessment_id),
  constraint fk_fu_centre foreign key (centre_id) references health_centres (centre_id),
  constraint ck_fu_status check (status in ('Pending', 'Done', 'Defaulted'))
);

create table referrals (
  referral_id           number generated always as identity,
  patient_id            number not null,
  referred_by           number not null,
  assessment_id         number,
  diagnosis_id          number,
  destination_facility  varchar2(150) not null,
  reason                varchar2(300),
  referral_date         date default sysdate not null,
  status                varchar2(12) default 'Pending' not null,
  constraint pk_referrals primary key (referral_id),
  constraint fk_ref_patient foreign key (patient_id) references patients (patient_id),
  constraint fk_ref_by foreign key (referred_by) references app_users (user_id),
  constraint fk_ref_assessment foreign key (assessment_id) references risk_assessments (assessment_id),
  constraint fk_ref_diagnosis foreign key (diagnosis_id) references diagnoses (diagnosis_id),
  constraint ck_ref_basis check (assessment_id is not null or diagnosis_id is not null)
);

create table alerts (
  alert_id     number generated always as identity,
  patient_id   number not null,
  alert_type   varchar2(40) not null,
  message      varchar2(300),
  severity     varchar2(10) not null,
  created_at   timestamp default systimestamp not null,
  resolved_at  timestamp,
  constraint pk_alerts primary key (alert_id),
  constraint fk_alert_patient foreign key (patient_id) references patients (patient_id),
  constraint ck_alert_severity check (severity in ('Low', 'Medium', 'High'))
);

create table notifications (
  notification_id  number generated always as identity,
  user_id          number not null,
  alert_id         number,
  message          varchar2(300) not null,
  is_read          char(1) default 'N' not null,
  sent_at          timestamp default systimestamp not null,
  constraint pk_notifications primary key (notification_id),
  constraint fk_notif_user foreign key (user_id) references app_users (user_id),
  constraint fk_notif_alert foreign key (alert_id) references alerts (alert_id),
  constraint ck_notif_read check (is_read in ('Y', 'N'))
);

create table brfss_respondents (
  respondent_id         number generated always as identity,
  batch_id              number not null,
  diabetes_binary       number(1) not null,
  highbp                number(1) not null,
  highchol              number(1) not null,
  cholcheck             number(1) not null,
  bmi                   number(3) not null,
  smoker                number(1) not null,
  stroke                number(1) not null,
  heartdiseaseorattack  number(1) not null,
  physactivity          number(1) not null,
  fruits                number(1) not null,
  veggies               number(1) not null,
  hvyalcoholconsump     number(1) not null,
  anyhealthcare         number(1) not null,
  nodocbccost           number(1) not null,
  genhlth               number(1) not null,
  menthlth              number(2) not null,
  physhlth              number(2) not null,
  diffwalk              number(1) not null,
  sex                   number(1) not null,
  age                   number(2) not null,
  education             number(1) not null,
  income                number(1) not null,
  constraint pk_brfss_respondents primary key (respondent_id),
  constraint fk_resp_batch foreign key (batch_id) references import_batches (batch_id),
  constraint ck_resp_diabetes check (diabetes_binary in (0, 1)),
  constraint ck_resp_highbp check (highbp in (0, 1)),
  constraint ck_resp_highchol check (highchol in (0, 1)),
  constraint ck_resp_cholcheck check (cholcheck in (0, 1)),
  constraint ck_resp_bmi check (bmi between 12 and 70),
  constraint ck_resp_smoker check (smoker in (0, 1)),
  constraint ck_resp_stroke check (stroke in (0, 1)),
  constraint ck_resp_heart check (heartdiseaseorattack in (0, 1)),
  constraint ck_resp_activity check (physactivity in (0, 1)),
  constraint ck_resp_fruits check (fruits in (0, 1)),
  constraint ck_resp_veggies check (veggies in (0, 1)),
  constraint ck_resp_alcohol check (hvyalcoholconsump in (0, 1)),
  constraint ck_resp_healthcare check (anyhealthcare in (0, 1)),
  constraint ck_resp_docbc check (nodocbccost in (0, 1)),
  constraint ck_resp_genhlth check (genhlth between 1 and 5),
  constraint ck_resp_menthlth check (menthlth between 0 and 30),
  constraint ck_resp_physhlth check (physhlth between 0 and 30),
  constraint ck_resp_diffwalk check (diffwalk in (0, 1)),
  constraint ck_resp_sex check (sex in (0, 1)),
  constraint ck_resp_age check (age between 1 and 13),
  constraint ck_resp_education check (education between 1 and 6),
  constraint ck_resp_income check (income between 1 and 8)
);

create table rejected_rows (
  reject_id      number generated always as identity,
  batch_id       number not null,
  row_num        number,
  column_name    varchar2(30),
  raw_value      varchar2(200),
  reject_reason  varchar2(200) not null,
  rejected_at    timestamp default systimestamp not null,
  constraint pk_rejected_rows primary key (reject_id),
  constraint fk_rej_batch foreign key (batch_id) references import_batches (batch_id)
);

create index ix_hc_district     on health_centres (district_id);
create index ix_users_centre    on app_users (centre_id);
create index ix_ur_role         on user_roles (role_id);
create index ix_pat_district    on patients (district_id);
create index ix_pat_centre      on patients (registered_centre_id);
create index ix_cfg_user        on system_config (updated_by);
create index ix_audit_user      on audit_log (user_id);
create index ix_scr_centre      on screenings (centre_id);
create index ix_scr_by          on screenings (screened_by);
create index ix_diag_patient    on diagnoses (patient_id);
create index ix_diag_by         on diagnoses (diagnosed_by);
create index ix_plan_diagnosis  on care_plans (diagnosis_id);
create index ix_plan_by         on care_plans (created_by);
create index ix_fu_patient      on follow_ups (patient_id);
create index ix_fu_assessment   on follow_ups (assessment_id);
create index ix_fu_centre       on follow_ups (centre_id);
create index ix_ref_patient     on referrals (patient_id);
create index ix_ref_by          on referrals (referred_by);
create index ix_ref_assessment  on referrals (assessment_id);
create index ix_ref_diagnosis   on referrals (diagnosis_id);
create index ix_alert_patient   on alerts (patient_id);
create index ix_notif_user      on notifications (user_id);
create index ix_notif_alert     on notifications (alert_id);
create index ix_resp_batch      on brfss_respondents (batch_id);
create index ix_rej_batch       on rejected_rows (batch_id);

select count(*) as core_tables
  from user_tables
 where table_name in ('ROLES', 'APP_USERS', 'USER_ROLES', 'DISTRICTS', 'HEALTH_CENTRES', 'PATIENTS',
                      'SCREENINGS', 'RISK_ASSESSMENTS', 'DIAGNOSES', 'CARE_PLANS', 'FOLLOW_UPS',
                      'REFERRALS', 'ALERTS', 'IMPORT_BATCHES', 'STG_BRFSS_2015', 'BRFSS_RESPONDENTS',
                      'REJECTED_ROWS', 'AUDIT_LOG', 'SYSTEM_CONFIG', 'NOTIFICATIONS');

column table_name format a22
select table_name, count(*) as columns_count
  from user_tab_columns
 where table_name in ('ROLES', 'APP_USERS', 'USER_ROLES', 'DISTRICTS', 'HEALTH_CENTRES', 'PATIENTS',
                      'SCREENINGS', 'RISK_ASSESSMENTS', 'DIAGNOSES', 'CARE_PLANS', 'FOLLOW_UPS',
                      'REFERRALS', 'ALERTS', 'IMPORT_BATCHES', 'STG_BRFSS_2015', 'BRFSS_RESPONDENTS',
                      'REJECTED_ROWS', 'AUDIT_LOG', 'SYSTEM_CONFIG', 'NOTIFICATIONS')
 group by rollup (table_name)
 order by table_name;

select count(*) as foreign_keys
  from user_constraints
 where constraint_type = 'R'
   and table_name in ('ROLES', 'APP_USERS', 'USER_ROLES', 'DISTRICTS', 'HEALTH_CENTRES', 'PATIENTS',
                      'SCREENINGS', 'RISK_ASSESSMENTS', 'DIAGNOSES', 'CARE_PLANS', 'FOLLOW_UPS',
                      'REFERRALS', 'ALERTS', 'IMPORT_BATCHES', 'STG_BRFSS_2015', 'BRFSS_RESPONDENTS',
                      'REJECTED_ROWS', 'AUDIT_LOG', 'SYSTEM_CONFIG', 'NOTIFICATIONS');

select constraint_type, count(*) as constraints_count
  from user_constraints
 where table_name in ('ROLES', 'APP_USERS', 'USER_ROLES', 'DISTRICTS', 'HEALTH_CENTRES', 'PATIENTS',
                      'SCREENINGS', 'RISK_ASSESSMENTS', 'DIAGNOSES', 'CARE_PLANS', 'FOLLOW_UPS',
                      'REFERRALS', 'ALERTS', 'IMPORT_BATCHES', 'STG_BRFSS_2015', 'BRFSS_RESPONDENTS',
                      'REJECTED_ROWS', 'AUDIT_LOG', 'SYSTEM_CONFIG', 'NOTIFICATIONS')
 group by constraint_type
 order by constraint_type;
