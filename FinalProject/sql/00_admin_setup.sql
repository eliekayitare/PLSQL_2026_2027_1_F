-- run this once as sysdba inside xepdb1 (sqlplus / as sysdba, then: alter session set container = xepdb1;)
-- it creates the project user and the link to the data folder

create user vaxgap identified by VaxGap2026 default tablespace users quota unlimited on users;

grant create session, create table, create view, create sequence, create procedure, create trigger, create type, create job to vaxgap;

create or replace directory vax_dir as 'C:\vaxgap_data';
grant read, write on directory vax_dir to vaxgap;

-- check
select username from dba_users where username = 'VAXGAP';
select directory_name, directory_path from dba_directories where directory_name = 'VAX_DIR';
