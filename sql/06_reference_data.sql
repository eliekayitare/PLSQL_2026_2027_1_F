-- Project: AgriScope Rwanda
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- Course: INSY 8311
-- Purpose: Populate agricultural reference tables

set serveroutput on;
set define off;
set feedback on;
set heading on;

prompt === INSERTING PROVINCES ===

insert into provinces values (1, 'Kigali City');
insert into provinces values (2, 'Southern');
insert into provinces values (3, 'Western');
insert into provinces values (4, 'Northern');
insert into provinces values (5, 'Eastern');

prompt === INSERTING DISTRICTS ===

insert into districts values (11, 'Nyarugenge', 1);
insert into districts values (12, 'Gasabo', 1);
insert into districts values (13, 'Kicukiro', 1);

insert into districts values (21, 'Nyanza', 2);
insert into districts values (22, 'Gisagara', 2);
insert into districts values (23, 'Nyaruguru', 2);
insert into districts values (24, 'Huye', 2);
insert into districts values (25, 'Nyamagabe', 2);
insert into districts values (26, 'Ruhango', 2);
insert into districts values (27, 'Muhanga', 2);
insert into districts values (28, 'Kamonyi', 2);

insert into districts values (31, 'Karongi', 3);
insert into districts values (32, 'Rutsiro', 3);
insert into districts values (33, 'Rubavu', 3);
insert into districts values (34, 'Nyabihu', 3);
insert into districts values (35, 'Ngororero', 3);
insert into districts values (36, 'Rusizi', 3);
insert into districts values (37, 'Nyamasheke', 3);

insert into districts values (41, 'Rulindo', 4);
insert into districts values (42, 'Gakenke', 4);
insert into districts values (43, 'Musanze', 4);
insert into districts values (44, 'Burera', 4);
insert into districts values (45, 'Gicumbi', 4);

insert into districts values (51, 'Rwamagana', 5);
insert into districts values (52, 'Nyagatare', 5);
insert into districts values (53, 'Gatsibo', 5);
insert into districts values (54, 'Kayonza', 5);
insert into districts values (55, 'Kirehe', 5);
insert into districts values (56, 'Ngoma', 5);
insert into districts values (57, 'Bugesera', 5);

prompt === INSERTING AGRICULTURAL SEASONS ===

insert into agricultural_seasons (survey_year, season_name)
values (2022, 'B');

insert into agricultural_seasons (survey_year, season_name)
values (2024, 'B');

prompt === INSERTING CROP CATEGORIES ===

insert into crop_categories (category_name) values ('Maize');
insert into crop_categories (category_name) values ('Sorghum');
insert into crop_categories (category_name) values ('Paddy rice');
insert into crop_categories (category_name) values ('Wheat');
insert into crop_categories (category_name) values ('Other cereals');
insert into crop_categories (category_name) values ('Sweet potato');
insert into crop_categories (category_name) values ('Irish potato');
insert into crop_categories (category_name) values ('Taro & Yams');
insert into crop_categories (category_name) values ('Cassava');
insert into crop_categories (category_name) values ('Bush bean');
insert into crop_categories (category_name) values ('Climbing bean');
insert into crop_categories (category_name) values ('Pea');
insert into crop_categories (category_name) values ('Groundnut');
insert into crop_categories (category_name) values ('Soybean');
insert into crop_categories (category_name) values ('Cooking banana');
insert into crop_categories (category_name) values ('Dessert banana');
insert into crop_categories (category_name) values ('Banana for beer');
insert into crop_categories (category_name) values ('Vegetables');
insert into crop_categories (category_name) values ('Fruits');
insert into crop_categories (category_name) values ('Fodder crops');
insert into crop_categories (category_name) values ('Other crops');

prompt === INSERTING MEASUREMENT UNITS ===

insert into measurement_units (unit_name, unit_symbol)
values ('Kg', 'kg');

insert into measurement_units (unit_name, unit_symbol)
values ('Stems/leaves', 'stems');

insert into measurement_units (unit_name, unit_symbol)
values ('Bundle/Bulk', 'bundle');

insert into measurement_units (unit_name, unit_symbol)
values ('Pieces/Numbers', 'pcs');

prompt === INSERTING SYSTEM ROLES ===

insert into roles (role_name, description)
values ('Farmer', 'View agricultural information and reports');

insert into roles (role_name, description)
values ('Officer', 'Review agricultural production and losses');

insert into roles (role_name, description)
values ('Admin', 'Manage users, reference data and audit records');

commit;

prompt === REFERENCE DATA VERIFICATION ===

column table_name format a25;

select 'PROVINCES' as table_name, count(*) as total_records from provinces
union all
select 'DISTRICTS', count(*) from districts
union all
select 'AGRICULTURAL_SEASONS', count(*) from agricultural_seasons
union all
select 'CROP_CATEGORIES', count(*) from crop_categories
union all
select 'MEASUREMENT_UNITS', count(*) from measurement_units
union all
select 'ROLES', count(*) from roles;

prompt === DISTRICTS PER PROVINCE ===

select p.province_name, count(d.district_id) as total_districts
from provinces p
join districts d on p.province_id = d.province_id
group by p.province_name
order by p.province_name;

prompt === REFERENCE DATA SETUP COMPLETE ===

set define on;
