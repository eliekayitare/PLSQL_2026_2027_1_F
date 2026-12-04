create user owner identified by AUCA2026;
grant create session, create table, create view, create procedure, create trigger, create sequence to owner;

alter user owner quota unlimited on users;


create user app identified by AUCA2026;
grant create session to app;

create user ai identified by AUCA2026;
grant create session to ai;

create or replace directory data_dir as 'C:\original_air_quality_data';
grant read, write on directory data_dir to owner;


-- select directory_path from all_directories where directory_name='DATA_DIR';