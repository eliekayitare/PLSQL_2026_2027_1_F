-- phase 7: the children and the dose rules, run as vaxgap
-- security_pkg and the tables must exist

-- the error codes and texts of the business rules
create or replace package vax_error_pkg as
c_future_birth constant pls_integer := -20401;
c_future_dose constant pls_integer := -20402;
c_dose_before_birth constant pls_integer := -20403;
c_too_early constant pls_integer := -20404;
c_too_soon constant pls_integer := -20405;
c_already_given constant pls_integer := -20406;
c_wrong_centre constant pls_integer := -20407;
c_dose_not_found constant pls_integer := -20408;
c_parent_not_found constant pls_integer := -20409;
c_prev_not_given constant pls_integer := -20410;

-- stop with the standard text of the code, and an optional detail
procedure raise_error (p_code pls_integer, p_detail varchar2 default null);
end vax_error_pkg;
/

create or replace package body vax_error_pkg as

-- private: the standard text of each code
function error_text (p_code pls_integer) return varchar2 is
begin
return case p_code
when c_future_birth then 'the birth date cannot be in the future'
when c_future_dose then 'a dose cannot be given in the future'
when c_dose_before_birth then 'a dose cannot be given before the birth of the child'
when c_too_early then 'the child is too young for this dose'
when c_too_soon then 'the time since the previous dose is too short'
when c_already_given then 'this dose is already given'
when c_wrong_centre then 'this child belongs to another health centre'
when c_dose_not_found then 'dose not found'
when c_parent_not_found then 'parent not found'
when c_prev_not_given then 'the previous dose is not given yet'
else 'unknown error'
end;
end error_text;

procedure raise_error (p_code pls_integer, p_detail varchar2 default null) is
begin
raise_application_error(p_code, error_text(p_code) || case when p_detail is not null then ': ' || p_detail end);
end raise_error;

end vax_error_pkg;
/
show errors

-- rule 2: a child cannot be born in the future
create or replace trigger trg_children_birth
before insert or update of birth_date on children
for each row
begin
if :new.birth_date > trunc(sysdate) then
vax_error_pkg.raise_error(vax_error_pkg.c_future_birth, to_char(:new.birth_date, 'yyyy-mm-dd'));
end if;
end trg_children_birth;
/
show errors

-- when a child is registered, all the doses of the schedule are created with their due dates
create or replace trigger trg_children_create_doses
after insert on children
for each row
begin
insert into child_doses (child_id, schedule_id, due_date)
select :new.child_id, schedule_id, :new.birth_date + due_age_days
from vaccine_schedule;
end trg_children_create_doses;
/
show errors

-- rules 2 and 3: a given dose is not in the future, not before the birth, and not before the minimum age
create or replace trigger trg_doses_given_rules
before insert or update of given_date on child_doses
for each row
when (new.given_date is not null)
declare
v_birth date;
v_min_age number;
begin
select birth_date into v_birth from children where child_id = :new.child_id;
select min_age_days into v_min_age from vaccine_schedule where schedule_id = :new.schedule_id;
if :new.given_date > trunc(sysdate) then
vax_error_pkg.raise_error(vax_error_pkg.c_future_dose, to_char(:new.given_date, 'yyyy-mm-dd'));
elsif :new.given_date < v_birth then
vax_error_pkg.raise_error(vax_error_pkg.c_dose_before_birth, to_char(:new.given_date, 'yyyy-mm-dd'));
elsif :new.given_date - v_birth < v_min_age then
vax_error_pkg.raise_error(vax_error_pkg.c_too_early, 'age ' || trunc(:new.given_date - v_birth) || ' days, minimum ' || v_min_age);
end if;
end trg_doses_given_rules;
/
show errors

-- the actions of the nurse
create or replace package child_pkg as
-- register a child at the health centre of the nurse and link the parent, gives back the child id
function register_child (p_full_name varchar2, p_birth_date date, p_sex char, p_parent_username varchar2, p_relationship varchar2 default 'MOTHER') return number;
-- record that a dose was given
procedure record_dose (p_dose_id number, p_given_date date default trunc(sysdate));
end child_pkg;
/

create or replace package body child_pkg as

function register_child (p_full_name varchar2, p_birth_date date, p_sex char, p_parent_username varchar2, p_relationship varchar2 default 'MOTHER') return number is
v_centre number;
v_guardian number;
v_child number;
begin
security_pkg.require_role('NURSE');
-- the child belongs to the health centre of the nurse
select centre_id into v_centre from app_users where user_id = security_pkg.current_user_id;
-- the parent must be an active parent account
begin
select g.guardian_id into v_guardian
from guardians g join app_users u on u.user_id = g.user_id
where u.username = p_parent_username and u.role = 'PARENT' and u.is_active = 'Y';
exception
when no_data_found then
vax_error_pkg.raise_error(vax_error_pkg.c_parent_not_found, p_parent_username);
end;
insert into children (full_name, birth_date, sex, centre_id)
values (p_full_name, trunc(p_birth_date), p_sex, v_centre)
returning child_id into v_child;
insert into child_guardians (child_id, guardian_id, relationship)
values (v_child, v_guardian, p_relationship);
return v_child;
end register_child;

procedure record_dose (p_dose_id number, p_given_date date default trunc(sysdate)) is
v_child number;
v_status varchar2(10);
v_vaccine number;
v_dose_number number;
v_min_interval number;
v_child_centre number;
v_nurse_centre number;
v_prev_given date;
begin
security_pkg.require_role('NURSE');
begin
select d.child_id, d.status, s.vaccine_id, s.dose_number, s.min_interval_days, c.centre_id
into v_child, v_status, v_vaccine, v_dose_number, v_min_interval, v_child_centre
from child_doses d
join vaccine_schedule s on s.schedule_id = d.schedule_id
join children c on c.child_id = d.child_id
where d.dose_id = p_dose_id;
exception
when no_data_found then
vax_error_pkg.raise_error(vax_error_pkg.c_dose_not_found, to_char(p_dose_id));
end;
-- only a nurse of the health centre of the child
select centre_id into v_nurse_centre from app_users where user_id = security_pkg.current_user_id;
if v_nurse_centre <> v_child_centre then
vax_error_pkg.raise_error(vax_error_pkg.c_wrong_centre);
end if;
if v_status = 'GIVEN' then
vax_error_pkg.raise_error(vax_error_pkg.c_already_given);
end if;
-- rule 4: the previous dose of the same vaccine must be given, and long enough ago
if v_dose_number > 1 then
select d.given_date into v_prev_given
from child_doses d join vaccine_schedule s on s.schedule_id = d.schedule_id
where d.child_id = v_child and s.vaccine_id = v_vaccine and s.dose_number = v_dose_number - 1;
if v_prev_given is null then
vax_error_pkg.raise_error(vax_error_pkg.c_prev_not_given);
elsif trunc(p_given_date) - v_prev_given < v_min_interval then
vax_error_pkg.raise_error(vax_error_pkg.c_too_soon, 'minimum ' || v_min_interval || ' days');
end if;
end if;
-- the trigger checks the date and the minimum age
update child_doses
set given_date = trunc(p_given_date), status = 'GIVEN', given_by = security_pkg.current_user_id
where dose_id = p_dose_id;
end record_dose;

end child_pkg;
/
show errors
