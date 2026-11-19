-- phase 5: the remaining 12 tables (users, health system, alerts, predictions, history)
-- run as vaxgap, the real data tables of phase 3 must exist

-- drop old versions so the script can be run again
begin
for t in (select table_name from user_tables where table_name in ('AUDIT_LOG', 'PREDICTIONS', 'NOTIFICATIONS', 'ALERTS', 'CHILD_DOSES', 'VACCINE_SCHEDULE', 'CHILD_GUARDIANS', 'CHILDREN', 'GUARDIANS', 'THRESHOLDS', 'APP_USERS', 'HEALTH_CENTRES')) loop
execute immediate 'drop table ' || t.table_name || ' cascade constraints';
end loop;
end;
/

-- the health centres where the nurses work
create table health_centres (
centre_id number generated always as identity,
name varchar2(100) not null,
district varchar2(50) not null,
country_id number not null,
constraint pk_health_centres primary key (centre_id),
constraint uq_health_centres_name unique (name),
constraint fk_centres_country foreign key (country_id) references countries (country_id)
);

-- the accounts of the 4 roles, the password is kept only as a hash
create table app_users (
user_id number generated always as identity,
username varchar2(30) not null,
full_name varchar2(100) not null,
password_hash varchar2(64) not null,
role varchar2(10) not null,
is_active char(1) default 'Y' not null,
centre_id number,
created_at timestamp default systimestamp,
constraint pk_app_users primary key (user_id),
constraint uq_app_users_username unique (username),
constraint fk_users_centre foreign key (centre_id) references health_centres (centre_id),
constraint ck_users_role check (role in ('NURSE', 'OFFICER', 'ADMIN', 'PARENT')),
constraint ck_users_active check (is_active in ('Y', 'N')),
constraint ck_users_nurse_centre check (role <> 'NURSE' or centre_id is not null)
);

-- the limits of the system, only the admin can change them
create table thresholds (
code varchar2(30) not null,
value number not null,
description varchar2(200),
updated_by number,
updated_at timestamp default systimestamp,
constraint pk_thresholds primary key (code),
constraint fk_thresholds_user foreign key (updated_by) references app_users (user_id)
);

-- the parents, each one has an account
create table guardians (
guardian_id number generated always as identity,
user_id number not null,
phone varchar2(20),
constraint pk_guardians primary key (guardian_id),
constraint uq_guardians_user unique (user_id),
constraint fk_guardians_user foreign key (user_id) references app_users (user_id)
);

-- the children, the birth date is checked by a trigger later because a check cannot use the date of today
create table children (
child_id number generated always as identity,
full_name varchar2(100) not null,
birth_date date not null,
sex char(1) not null,
centre_id number not null,
status varchar2(10) default 'ACTIVE' not null,
created_at timestamp default systimestamp,
constraint pk_children primary key (child_id),
constraint fk_children_centre foreign key (centre_id) references health_centres (centre_id),
constraint ck_children_sex check (sex in ('F', 'M')),
constraint ck_children_status check (status in ('ACTIVE', 'INACTIVE'))
);

-- which parent has which child
create table child_guardians (
child_id number not null,
guardian_id number not null,
relationship varchar2(10) not null,
constraint pk_child_guardians primary key (child_id, guardian_id),
constraint fk_cg_child foreign key (child_id) references children (child_id),
constraint fk_cg_guardian foreign key (guardian_id) references guardians (guardian_id),
constraint ck_cg_relationship check (relationship in ('MOTHER', 'FATHER', 'GUARDIAN'))
);

-- the vaccine schedule, one row for each dose of each vaccine
create table vaccine_schedule (
schedule_id number generated always as identity,
vaccine_id number not null,
dose_number number(1) not null,
min_age_days number not null,
due_age_days number not null,
grace_days number default 14 not null,
min_interval_days number default 0 not null,
constraint pk_vaccine_schedule primary key (schedule_id),
constraint fk_schedule_vaccine foreign key (vaccine_id) references vaccines (vaccine_id),
constraint uq_schedule unique (vaccine_id, dose_number),
constraint ck_schedule_dose check (dose_number between 1 and 4),
constraint ck_schedule_ages check (min_age_days >= 0 and due_age_days >= min_age_days),
constraint ck_schedule_grace check (grace_days >= 0 and min_interval_days >= 0)
);

-- one row for each dose a child must receive, with its due date and its status
create table child_doses (
dose_id number generated always as identity,
child_id number not null,
schedule_id number not null,
due_date date not null,
given_date date,
status varchar2(10) default 'PENDING' not null,
given_by number,
constraint pk_child_doses primary key (dose_id),
constraint fk_doses_child foreign key (child_id) references children (child_id),
constraint fk_doses_schedule foreign key (schedule_id) references vaccine_schedule (schedule_id),
constraint fk_doses_user foreign key (given_by) references app_users (user_id),
constraint uq_child_doses unique (child_id, schedule_id),
constraint ck_doses_status check (status in ('PENDING', 'GIVEN', 'OVERDUE')),
constraint ck_doses_given check ((status = 'GIVEN' and given_date is not null and given_by is not null) or (status <> 'GIVEN' and given_date is null))
);

-- the alerts for the nurses and the officers
create table alerts (
alert_id number generated always as identity,
alert_type varchar2(20) not null,
country_id number,
vaccine_id number,
dose_id number,
message varchar2(400) not null,
status varchar2(10) default 'OPEN' not null,
created_at timestamp default systimestamp,
closed_by number,
closed_at timestamp,
constraint pk_alerts primary key (alert_id),
constraint fk_alerts_country foreign key (country_id) references countries (country_id),
constraint fk_alerts_vaccine foreign key (vaccine_id) references vaccines (vaccine_id),
constraint fk_alerts_dose foreign key (dose_id) references child_doses (dose_id),
constraint fk_alerts_user foreign key (closed_by) references app_users (user_id),
constraint ck_alerts_type check (alert_type in ('DOSE_OVERDUE', 'LOW_COVERAGE', 'COVERAGE_DROP', 'PREDICTED_LOW')),
constraint ck_alerts_status check (status in ('OPEN', 'CLOSED'))
);

-- the reminders and overdue messages for the parents
create table notifications (
notification_id number generated always as identity,
guardian_id number not null,
dose_id number not null,
kind varchar2(10) not null,
message varchar2(400) not null,
send_on date not null,
status varchar2(10) default 'PENDING' not null,
sent_at timestamp,
constraint pk_notifications primary key (notification_id),
constraint fk_notif_guardian foreign key (guardian_id) references guardians (guardian_id),
constraint fk_notif_dose foreign key (dose_id) references child_doses (dose_id),
constraint uq_notifications unique (guardian_id, dose_id, kind),
constraint ck_notif_kind check (kind in ('REMINDER', 'OVERDUE')),
constraint ck_notif_status check (status in ('PENDING', 'SENT'))
);

-- the predicted coverage of next year, with the two methods and their error
create table predictions (
prediction_id number generated always as identity,
country_id number not null,
vaccine_id number not null,
target_year number(4) not null,
method varchar2(10) not null,
predicted_pct number(5,2) not null,
error_mae number(6,2),
is_best char(1) default 'N' not null,
created_at timestamp default systimestamp,
constraint pk_predictions primary key (prediction_id),
constraint fk_pred_country foreign key (country_id) references countries (country_id),
constraint fk_pred_vaccine foreign key (vaccine_id) references vaccines (vaccine_id),
constraint uq_predictions unique (country_id, vaccine_id, target_year, method),
constraint ck_pred_method check (method in ('LINEAR', 'SMOOTHING')),
constraint ck_pred_pct check (predicted_pct between 0 and 100),
constraint ck_pred_best check (is_best in ('Y', 'N'))
);

-- the history of every important change: who, what and when
create table audit_log (
log_id number generated always as identity,
table_name varchar2(30) not null,
record_id varchar2(50),
action varchar2(10) not null,
old_value varchar2(1000),
new_value varchar2(1000),
changed_by varchar2(50),
changed_at timestamp default systimestamp,
constraint pk_audit_log primary key (log_id),
constraint ck_audit_action check (action in ('INSERT', 'UPDATE', 'DELETE'))
);

-- check: the 18 tables of the project (the 3 external staging tables are not counted)
select count(*) as project_tables from user_tables where table_name not like 'EXT%';

-- check: the named constraints by type (P = primary key, R = foreign key, U = unique, C = check)
select constraint_type, count(*) as total from user_constraints
where constraint_name not like 'SYS%'
group by constraint_type order by constraint_type;
