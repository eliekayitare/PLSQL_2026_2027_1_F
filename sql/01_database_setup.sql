-- Project: AgriScope Rwanda
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- Course: INSY 8311
-- Purpose: Verify database environment

set serveroutput on;

prompt === DATABASE ENVIRONMENT ===

select user from dual;

select sys_context('USERENV', 'CON_NAME') as database_name from dual;

select banner from v$version;

prompt === BASELINE TABLE COUNT ===

select count(*) as existing_tables from user_tables;

prompt === GRANTED PRIVILEGES ===

select privilege from user_sys_privs order by privilege;

prompt === ENVIRONMENT VERIFICATION COMPLETE ===
