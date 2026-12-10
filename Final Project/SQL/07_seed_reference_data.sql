set verify off
set serveroutput on size unlimited
set linesize 200
set timing on

declare
  l_count number;
begin
  if user <> 'NCD_CARE' then
    raise_application_error(-20001, 'connected as ' || user || ' - run this script as ncd_care');
  end if;
  select count(*) into l_count from user_tables
   where table_name in ('ROLES', 'DISTRICTS', 'HEALTH_CENTRES', 'SYSTEM_CONFIG', 'APP_USERS', 'USER_ROLES');
  if l_count < 6 then
    raise_application_error(-20002, 'core tables not found - run 03_create_tables.sql first');
  end if;
end;
/

merge into roles r
using (select 'Admin' as role_name,
              'Create, activate and deactivate users; assign roles; manage health centres and reference data; read the audit history.' as description
         from dual
       union all
       select 'Nurse',
              'Nurse (Screening Officer): register patients; record screenings (BMI, blood pressure, cholesterol, lifestyle); schedule follow-ups.'
         from dual
       union all
       select 'Doctor',
              'Confirm or change a diagnosis; create care plans; approve referrals; close follow-ups; view all patients of own health centre.'
         from dual
       union all
       select 'District Health Manager',
              'Read-only aggregated reports, charts, alerts and predictions. Cannot see or edit individual treatment details.'
         from dual) s
   on (r.role_name = s.role_name)
 when matched then update set r.description = s.description
 when not matched then insert (role_name, description) values (s.role_name, s.description);

merge into districts d
using (select 'Gasabo' as district_name, 'Kigali City' as province from dual
       union all select 'Kicukiro', 'Kigali City' from dual
       union all select 'Nyarugenge', 'Kigali City' from dual
       union all select 'Musanze', 'Northern Province' from dual
       union all select 'Huye', 'Southern Province' from dual
       union all select 'Muhanga', 'Southern Province' from dual
       union all select 'Rubavu', 'Western Province' from dual
       union all select 'Rwamagana', 'Eastern Province' from dual
       union all select 'Nyagatare', 'Eastern Province' from dual) s
   on (d.district_name = s.district_name)
 when matched then update set d.province = s.province
 when not matched then insert (district_name, province) values (s.district_name, s.province);

merge into health_centres h
using (select s.centre_name, d.district_id, s.centre_type
         from (select 'Gasabo Health Centre' as centre_name, 'Gasabo' as district_name, 'Health Centre' as centre_type from dual
               union all select 'Gasabo District Hospital', 'Gasabo', 'District Hospital' from dual
               union all select 'Kicukiro Health Centre', 'Kicukiro', 'Health Centre' from dual
               union all select 'Kicukiro District Hospital', 'Kicukiro', 'District Hospital' from dual
               union all select 'Nyarugenge Health Centre', 'Nyarugenge', 'Health Centre' from dual
               union all select 'Nyarugenge District Hospital', 'Nyarugenge', 'District Hospital' from dual
               union all select 'Musanze Health Centre', 'Musanze', 'Health Centre' from dual
               union all select 'Huye Health Centre', 'Huye', 'Health Centre' from dual
               union all select 'Muhanga Health Centre', 'Muhanga', 'Health Centre' from dual
               union all select 'Rubavu Health Centre', 'Rubavu', 'Health Centre' from dual
               union all select 'Rwamagana Health Centre', 'Rwamagana', 'Health Centre' from dual
               union all select 'Nyagatare Health Centre', 'Nyagatare', 'Health Centre' from dual) s
         join districts d on d.district_name = s.district_name) x
   on (h.centre_name = x.centre_name and h.district_id = x.district_id)
 when matched then update set h.centre_type = x.centre_type
 when not matched then insert (centre_name, district_id, centre_type)
      values (x.centre_name, x.district_id, x.centre_type);

merge into system_config c
using (select 'bmi_min' as config_key, '12' as config_value, 'lowest accepted bmi' as description from dual
       union all select 'bmi_max', '70', 'highest accepted bmi' from dual
       union all select 'systolic_bp_min', '70', 'lowest accepted systolic blood pressure' from dual
       union all select 'systolic_bp_max', '250', 'highest accepted systolic blood pressure' from dual
       union all select 'diastolic_bp_min', '40', 'lowest accepted diastolic blood pressure' from dual
       union all select 'diastolic_bp_max', '150', 'highest accepted diastolic blood pressure' from dual
       union all select 'min_patient_age', '18', 'a patient must be at least this old at registration' from dual
       union all select 'followup_window_days', '30', 'a high-risk patient needs a follow-up within this many days' from dual
       union all select 'missed_followup_days', '7', 'a follow-up overdue by more than this many days becomes defaulted' from dual) s
   on (c.config_key = s.config_key)
 when matched then update set c.config_value = s.config_value, c.description = s.description, c.updated_at = systimestamp
 when not matched then insert (config_key, config_value, description)
      values (s.config_key, s.config_value, s.description);

merge into app_users u
using (select 'System Admin' as full_name, 'admin@ncdcare.test' as email,
              cast(null as number) as centre_id
         from dual
       union all
       select 'Test Nurse', 'nurse@ncdcare.test',
              (select centre_id from health_centres where centre_name = 'Gasabo Health Centre')
         from dual
       union all
       select 'Test Doctor', 'doctor@ncdcare.test',
              (select centre_id from health_centres where centre_name = 'Gasabo Health Centre')
         from dual
       union all
       select 'Test Doctor Kicukiro', 'doctor2@ncdcare.test',
              (select centre_id from health_centres where centre_name = 'Kicukiro Health Centre')
         from dual
       union all
       select 'Test District Manager', 'manager@ncdcare.test',
              cast(null as number)
         from dual) s
   on (u.email = s.email)
 when matched then update set u.full_name = s.full_name, u.centre_id = s.centre_id
 when not matched then insert (full_name, email, password_hash, centre_id)
      values (s.full_name, s.email, rawtohex(standard_hash('Ncd@2026', 'SHA256')), s.centre_id);

merge into user_roles ur
using (select u.user_id, r.role_id
         from app_users u
         join roles r
           on (u.email, r.role_name) in (('admin@ncdcare.test', 'Admin'),
                                         ('nurse@ncdcare.test', 'Nurse'),
                                         ('doctor@ncdcare.test', 'Doctor'),
                                         ('doctor2@ncdcare.test', 'Doctor'),
                                         ('manager@ncdcare.test', 'District Health Manager'))) s
   on (ur.user_id = s.user_id and ur.role_id = s.role_id)
 when not matched then insert (user_id, role_id) values (s.user_id, s.role_id);

commit;

column table_name format a16
column result     format a6
select table_name, expected, actual,
       case when expected = actual then 'PASS' else 'FAIL' end as result
  from (select 'roles' as table_name, 4 as expected, (select count(*) from roles) as actual from dual
        union all select 'districts', 9, (select count(*) from districts) from dual
        union all select 'health_centres', 12, (select count(*) from health_centres) from dual
        union all select 'system_config', 9, (select count(*) from system_config) from dual
        union all select 'app_users', 5, (select count(*) from app_users) from dual
        union all select 'user_roles', 5, (select count(*) from user_roles) from dual);

column full_name   format a24
column email       format a24
column role_name   format a24
column centre_name format a28
select u.full_name, u.email, r.role_name, h.centre_name
  from app_users u
  join user_roles ur on ur.user_id = u.user_id
  join roles r       on r.role_id = ur.role_id
  left join health_centres h on h.centre_id = u.centre_id
 order by u.user_id;

column district_name format a14
column province      format a20
select d.district_name, d.province, count(h.centre_id) as centres
  from districts d
  left join health_centres h on h.district_id = d.district_id
 group by d.district_name, d.province
 order by d.province, d.district_name;

column config_key   format a22
column config_value format a8
column description  format a70
select config_key, config_value, description
  from system_config
 order by config_key;
