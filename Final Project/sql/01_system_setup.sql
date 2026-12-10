-- 01_system_setup.sql
-- run this first, connected as system.
-- creates the three database users and the directory the loaders read from.
-- owner holds all the objects and logic, app is the low-privilege website user,
-- ai is a read-only user for the ask-the-data feature.

-- owner: owns every table, view, package and trigger in the project.
create user owner identified by AUCA2026;
grant create session, create table, create view, create procedure, create trigger, create sequence to owner;

alter user owner quota unlimited on users;


-- app: the website connects as this user. it has no table rights of its own,
-- so it can only touch data through owner's packages (security is in the database).
create user app identified by AUCA2026;
grant create session to app;

-- ai: the question answering feature connects as this user. read only.
create user ai identified by AUCA2026;
grant create session to ai;

-- directory the external (staging) tables load the raw csv and txt files from.
create or replace directory data_dir as 'C:\original_air_quality_data';
grant read, write on directory data_dir to owner;


-- select directory_path from all_directories where directory_name='DATA_DIR';
