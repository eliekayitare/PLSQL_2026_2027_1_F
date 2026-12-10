set verify off
set define on
accept ai_pwd char prompt 'Choose a password for ai_reader: ' hide

declare
  l_exists number;
begin
  if user not in ('SYS', 'SYSTEM') then
    raise_application_error(-20001, 'connected as ' || user || ' - connect as SYS or SYSTEM in freepdb1 to run this script');
  end if;
  select count(*) into l_exists from all_users where username = 'AI_READER';
  if l_exists = 0 then
    execute immediate 'create user ai_reader identified by "&ai_pwd" default tablespace users temporary tablespace temp quota 0 on users';
  else
    execute immediate 'alter user ai_reader identified by "&ai_pwd" account unlock';
  end if;
  execute immediate 'grant create session to ai_reader';
end;
/

select username, account_status from dba_users where username = 'AI_READER';
select grantee, privilege from dba_sys_privs where grantee = 'AI_READER';
