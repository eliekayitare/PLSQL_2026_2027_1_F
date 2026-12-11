-- Project: AgriScope Rwanda
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- File: 18_database_security.sql
-- Execute as SYSDBA in XEPDB1

set serveroutput on;
set define on;
set verify off;

show user;
show con_name;

prompt === CREATING APPLICATION ACCOUNT ===

accept app_password char prompt 'Enter application password: ' hide

create user agriwatch_app identified by "&app_password";

undefine app_password

prompt === CREATING AI ACCOUNT ===

accept ai_password char prompt 'Enter AI password: ' hide

create user agriwatch_ai identified by "&ai_password";

undefine ai_password

prompt === GRANTING CONNECTION PRIVILEGES ===

grant create session to agriwatch_app;
grant create session to agriwatch_ai;

prompt === GRANTING APPLICATION ACCESS ===

grant execute on agriwatch.app_pkg to agriwatch_app;

prompt === GRANTING AI READ-ONLY ACCESS ===

grant select on agriwatch.vw_district_production to agriwatch_ai;
grant select on agriwatch.vw_crop_production to agriwatch_ai;
grant select on agriwatch.vw_season_comparison to agriwatch_ai;
grant select on agriwatch.vw_loss_summary to agriwatch_ai;
grant select on agriwatch.vw_crop_productivity to agriwatch_ai;
grant select on agriwatch.vw_data_quality to agriwatch_ai;
grant select on agriwatch.vw_rejected_summary to agriwatch_ai;
grant select on agriwatch.vw_model_performance to agriwatch_ai;
grant select on agriwatch.vw_recommended_predictions to agriwatch_ai;

prompt === ACCOUNT VERIFICATION ===

select username, account_status
from dba_users
where username in ('AGRIWATCH_APP', 'AGRIWATCH_AI');

prompt === OBJECT PRIVILEGES ===

select grantee, table_name, privilege
from dba_tab_privs
where owner = 'AGRIWATCH'
and grantee in ('AGRIWATCH_APP', 'AGRIWATCH_AI')
order by grantee, table_name;

prompt === DIRECT TABLE ACCESS VERIFICATION ===

select count(*) as direct_table_grants
from dba_tab_privs p
join dba_tables t
on p.owner = t.owner
and p.table_name = t.table_name
where p.owner = 'AGRIWATCH'
and p.grantee in ('AGRIWATCH_APP', 'AGRIWATCH_AI');

prompt === WRITE PRIVILEGES VERIFICATION ===

select count(*) as write_privileges
from dba_tab_privs
where grantee in ('AGRIWATCH_APP', 'AGRIWATCH_AI')
and privilege in ('INSERT', 'UPDATE', 'DELETE', 'ALTER');

prompt === DATABASE SECURITY CONFIGURATION COMPLETE ===
