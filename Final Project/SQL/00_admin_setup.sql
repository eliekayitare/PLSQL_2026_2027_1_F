accept ncd_pwd char prompt 'Choose a password for ncd_care: ' hide

begin
  execute immediate 'create user ncd_care identified by "&ncd_pwd" default tablespace users temporary tablespace temp quota unlimited on users';
exception
  when others then
    if sqlcode != -1920 then raise; end if;
end;
/

alter user ncd_care identified by "&ncd_pwd" account unlock quota unlimited on users;

grant create session, create table, create view, create sequence, create procedure, create trigger, create type, create synonym, create materialized view, create job to ncd_care;

create or replace directory ncd_csv_dir as '/opt/oracle/csv';
grant read on directory ncd_csv_dir to ncd_care;

select username, account_status from dba_users where username = 'NCD_CARE';
select directory_name, directory_path from dba_directories where directory_name = 'NCD_CSV_DIR';
select grantee, privilege from dba_tab_privs where table_name = 'NCD_CSV_DIR';
