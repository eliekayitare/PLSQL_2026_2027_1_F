-- ==========================================
-- Project: RwandaHire
-- Author: Muyango Hirwa Herve
-- Student ID: 29276
-- Script: 05_security_pkg.sql
-- Purpose: Authentication and role-based access control
-- Prerequisite: SYS grants execute on sys.dbms_crypto to rwandahire
-- ==========================================

set serveroutput on size unlimited
whenever sqlerror exit sql.sqlcode rollback
create or replace package security_pkg authid definer as
procedure set_password(p_user_id varchar2,p_password varchar2);
procedure login(p_email varchar2,p_password varchar2);
procedure logout;
function current_user_id return varchar2;
function current_role return varchar2;
procedure require_role(p_role varchar2);
end security_pkg;
/
create or replace package body security_pkg as
-- Private authenticated session identity
g_user_id varchar2(80);
c_iterations constant pls_integer := 600000;
-- Generate a salted password hash
function hash_password(p_password varchar2,p_salt raw) return raw is
v_key raw(32767);
v_u raw(32);
v_result raw(32);
begin
v_key := utl_i18n.string_to_raw(p_password,'AL32UTF8');
v_u := dbms_crypto.mac(utl_raw.concat(p_salt,hextoraw('00000001')),dbms_crypto.hmac_sh256,v_key);
v_result := v_u;
for i in 2..c_iterations loop
v_u := dbms_crypto.mac(v_u,dbms_crypto.hmac_sh256,v_key);
v_result := utl_raw.bit_xor(v_result,v_u);
end loop;
return v_result;
end;
-- Set password through the trusted database owner
procedure set_password(p_user_id varchar2,p_password varchar2) is
v_salt raw(16);
v_hash raw(32);
begin
if sys_context('USERENV','SESSION_USER')<>'RWANDAHIRE' then
raise_application_error(-20101,'Only the trusted database owner can provision passwords.');
end if;
if p_password is null or length(p_password)<12 or lengthb(p_password)>512 then
raise_application_error(-20102,'Password must contain at least 12 characters and no more than 512 bytes.');
end if;
v_salt := dbms_crypto.randombytes(16);
v_hash := hash_password(p_password,v_salt);
update users set password_hash=rawtohex(v_salt)||':'||rawtohex(v_hash) where user_id=p_user_id;
if sql%rowcount=0 then
raise_application_error(-20103,'User account does not exist.');
end if;
end set_password;
-- Authenticate using email and password
procedure login(p_email varchar2,p_password varchar2) is
v_user_id varchar2(80);
v_status varchar2(10);
v_stored varchar2(255);
v_salt raw(16);
v_hash raw(32);
begin
g_user_id := null;
if p_password is null or lengthb(p_password)>512 then
raise_application_error(-20104,'Invalid email or password.');
end if;
select user_id,status,password_hash into v_user_id,v_status,v_stored from users where email=lower(trim(p_email));
if v_stored is null then
raise_application_error(-20104,'Invalid email or password.');
end if;
v_salt := hextoraw(substr(v_stored,1,32));
v_hash := hash_password(p_password,v_salt);
if rawtohex(v_hash)<>substr(v_stored,34) then
raise_application_error(-20104,'Invalid email or password.');
end if;
if v_status<>'ACTIVE' then
raise_application_error(-20105,'Your account is inactive.');
end if;
g_user_id := v_user_id;
exception
when no_data_found then
g_user_id := null;
raise_application_error(-20104,'Invalid email or password.');
end login;
-- Clear authenticated identity
procedure logout is
begin
g_user_id := null;
end logout;
-- Check authenticated user and account status
function current_user_id return varchar2 is
v_status varchar2(10);
begin
if g_user_id is null then
raise_application_error(-20106,'Login required.');
end if;
select status into v_status from users where user_id=g_user_id;
if v_status<>'ACTIVE' then
g_user_id := null;
raise_application_error(-20105,'Your account is inactive.');
end if;
return g_user_id;
exception
when no_data_found then
g_user_id := null;
raise_application_error(-20107,'User account no longer exists.');
end current_user_id;
-- Retrieve current user role
function current_role return varchar2 is
v_role varchar2(20);
v_user_id varchar2(80);
begin
v_user_id := current_user_id;
select role_code into v_role from users where user_id=v_user_id;
return v_role;
end current_role;
-- Enforce role permissions
procedure require_role(p_role varchar2) is
v_role varchar2(20);
begin
v_role := current_role;
if p_role is null or v_role<>upper(trim(p_role)) then
raise_application_error(-20108,'Access denied. Required role: '||p_role);
end if;
end require_role;
end security_pkg;
/
show errors package security_pkg
show errors package body security_pkg
select object_name,object_type,status from user_objects where object_name='SECURITY_PKG';

-- Security validation tests
declare
v_user_id varchar2(80);
v_email varchar2(254);
v_password varchar2(100);
v_role varchar2(20);
begin
dbms_output.put_line('RWANDAHIRE SECURITY TEST REPORT');
dbms_output.put_line('----------------------------------------');
savepoint security_test;
select min(user_id) into v_user_id from users where role_code='JOB_SEEKER' and status='ACTIVE';
select email into v_email from users where user_id=v_user_id;
v_password := rawtohex(dbms_crypto.randombytes(16));
security_pkg.set_password(v_user_id,v_password);
dbms_output.put_line('TEST 1: Password provisioning - PASS');
security_pkg.login(v_email,v_password);
v_role := security_pkg.current_role;
if v_role<>'JOB_SEEKER' then
raise_application_error(-20120,'Unexpected authenticated role.');
end if;
dbms_output.put_line('TEST 2: Valid authentication - PASS');
security_pkg.require_role('JOB_SEEKER');
dbms_output.put_line('TEST 3: Authorized role - PASS');
begin
security_pkg.require_role('EMPLOYER');
raise_application_error(-20120,'Unauthorized role was accepted.');
exception
when others then
if sqlcode<>-20108 then
raise;
end if;
dbms_output.put_line('TEST 4: Unauthorized role blocked - PASS');
end;
update users set status='INACTIVE' where user_id=v_user_id;
begin
v_role := security_pkg.current_role;
raise_application_error(-20120,'Inactive account was accepted.');
exception
when others then
if sqlcode<>-20105 then
raise;
end if;
dbms_output.put_line('TEST 5: Inactive account blocked - PASS');
end;
update users set status='ACTIVE' where user_id=v_user_id;
begin
security_pkg.login(v_email,v_password||'wrong');
raise_application_error(-20120,'Invalid password was accepted.');
exception
when others then
if sqlcode<>-20104 then
raise;
end if;
dbms_output.put_line('TEST 6: Invalid password blocked - PASS');
end;
security_pkg.logout;
begin
v_role := security_pkg.current_role;
raise_application_error(-20120,'Unauthenticated access was accepted.');
exception
when others then
if sqlcode<>-20106 then
raise;
end if;
dbms_output.put_line('TEST 7: Unauthenticated access blocked - PASS');
end;
rollback to security_test;
security_pkg.logout;
dbms_output.put_line('----------------------------------------');
dbms_output.put_line('ALL SECURITY TESTS PASSED');
dbms_output.put_line('Temporary test changes rolled back.');
exception
when others then
rollback to security_test;
security_pkg.logout;
raise;
end;
/