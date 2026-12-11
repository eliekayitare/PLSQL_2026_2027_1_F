-- Project: AgriScope Rwanda
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- Course: INSY 8311
-- Purpose: Profile crops and populate verified crop mappings
-- Source: https://microdata.statistics.gov.rw/index.php/catalog/103/datafile/F25/V910
-- 2022 labels from NISR; category codes from staging data.
-- Code 510: trailing period removed to match the 2024 label.
-- Run once after script 06, with both staging datasets loaded.

set serveroutput on;
set feedback on;
set heading on;
set define off;
set linesize 200;
set pagesize 200;
whenever sqlerror exit sql.sqlcode rollback;
column crop_code format a15;
column crop_name format a40;
column category format a25;

prompt === 2022 CROP CODES AND CATEGORIES ===
select trim(s2q4) as crop_code, trim(cropcategory) as category, count(*) as total_records
from stg_production_2022 group by trim(s2q4), trim(cropcategory) order by category, crop_code;

prompt === 2024 CROP NAMES AND CATEGORIES ===
select trim(s2q4) as crop_name, trim(cropcategory) as category, count(*) as total_records
from stg_production_2024 group by trim(s2q4), trim(cropcategory) order by category, crop_name;

prompt === TOTAL DISTINCT CROPS ===
select '2022' as survey_year, count(distinct trim(s2q4)) as total_crops from stg_production_2022
union all select '2024', count(distinct trim(s2q4)) from stg_production_2024;

prompt === CREATING 2022 CROP CODE MAPPING TABLE ===
create table crop_code_map (
    source_code varchar2(15) primary key,
    crop_name varchar2(100) not null unique,
    category_id number not null references crop_categories(category_id)
);

prompt === INSERTING VERIFIED 2022 CROP CODES ===
insert into crop_code_map (source_code, crop_name, category_id) values ('101', 'Maize', 1);
insert into crop_code_map (source_code, crop_name, category_id) values ('102', 'Paddy rice', 3);
insert into crop_code_map (source_code, crop_name, category_id) values ('103', 'Sorghum', 2);
insert into crop_code_map (source_code, crop_name, category_id) values ('104', 'Wheat', 4);
insert into crop_code_map (source_code, crop_name, category_id) values ('106', 'Bush bean', 10);
insert into crop_code_map (source_code, crop_name, category_id) values ('107', 'Climbing bean', 11);
insert into crop_code_map (source_code, crop_name, category_id) values ('108', 'Pea', 12);
insert into crop_code_map (source_code, crop_name, category_id) values ('110', 'Irish potato', 7);
insert into crop_code_map (source_code, crop_name, category_id) values ('111', 'Sweet potato', 6);
insert into crop_code_map (source_code, crop_name, category_id) values ('112', 'Taro', 8);
insert into crop_code_map (source_code, crop_name, category_id) values ('113', 'Yams', 8);
insert into crop_code_map (source_code, crop_name, category_id) values ('114', 'Other tubers(specify)', 21);
insert into crop_code_map (source_code, crop_name, category_id) values ('115', 'Tomato', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('116', 'Cabbage', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('117', 'Cauliflower', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('118', 'Onion', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('119', 'Carrot', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('120', 'Eggplant', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('121', 'Other seasonal vegetables(specify)', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('122', 'Soybean', 14);
insert into crop_code_map (source_code, crop_name, category_id) values ('123', 'Groundnut', 13);
insert into crop_code_map (source_code, crop_name, category_id) values ('124', 'Sun flower', 5);
insert into crop_code_map (source_code, crop_name, category_id) values ('125', 'Black eggplant', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('126', 'Sweet pepper', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('127', 'Amaranth', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('128', 'Celery', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('129', 'Spinach', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('130', 'Small red bean', 10);
insert into crop_code_map (source_code, crop_name, category_id) values ('131', 'Beet root', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('132', 'Garlic', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('134', 'Leek', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('135', 'French beans', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('136', 'Letus', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('137', 'Brocolli', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('138', 'Millet', 5);
insert into crop_code_map (source_code, crop_name, category_id) values ('139', 'Cucumber', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('140', 'Chia seeds', 5);
insert into crop_code_map (source_code, crop_name, category_id) values ('141', 'Other seasonal crops(specify).', 21);
insert into crop_code_map (source_code, crop_name, category_id) values ('142', 'Levendine', 21);
insert into crop_code_map (source_code, crop_name, category_id) values ('143', 'Rosemary', 21);
insert into crop_code_map (source_code, crop_name, category_id) values ('144', 'Lemongrass', 21);
insert into crop_code_map (source_code, crop_name, category_id) values ('145', 'Geranium', 21);
insert into crop_code_map (source_code, crop_name, category_id) values ('146', 'Vetiver', 21);
insert into crop_code_map (source_code, crop_name, category_id) values ('147', 'Patchouli', 21);
insert into crop_code_map (source_code, crop_name, category_id) values ('149', 'Mint', 21);
insert into crop_code_map (source_code, crop_name, category_id) values ('201', 'Pyrethrum', 21);
insert into crop_code_map (source_code, crop_name, category_id) values ('202', 'Pepper', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('203', 'Pumpkin', 18);
insert into crop_code_map (source_code, crop_name, category_id) values ('204', 'Napia grass', 21);
insert into crop_code_map (source_code, crop_name, category_id) values ('205', 'Sugar cane', 21);
insert into crop_code_map (source_code, crop_name, category_id) values ('206', 'Tobacco', 21);
insert into crop_code_map (source_code, crop_name, category_id) values ('207', 'Other annual crops (specify).', 21);
insert into crop_code_map (source_code, crop_name, category_id) values ('301', 'Cooking banana', 15);
insert into crop_code_map (source_code, crop_name, category_id) values ('302', 'Dessert banana', 16);
insert into crop_code_map (source_code, crop_name, category_id) values ('303', 'Banana for beer', 17);
insert into crop_code_map (source_code, crop_name, category_id) values ('304', 'Coffee', 21);
insert into crop_code_map (source_code, crop_name, category_id) values ('305', 'Cassava', 9);
insert into crop_code_map (source_code, crop_name, category_id) values ('309', 'Macadamia', 21);
insert into crop_code_map (source_code, crop_name, category_id) values ('310', 'Tea', 21);
insert into crop_code_map (source_code, crop_name, category_id) values ('311', 'Other perennial crop (Specify).', 21);
insert into crop_code_map (source_code, crop_name, category_id) values ('401', 'Tree tomato', 19);
insert into crop_code_map (source_code, crop_name, category_id) values ('402', 'Pineapple', 19);
insert into crop_code_map (source_code, crop_name, category_id) values ('403', 'Avocado', 19);
insert into crop_code_map (source_code, crop_name, category_id) values ('404', 'Passion fruits', 19);
insert into crop_code_map (source_code, crop_name, category_id) values ('405', 'Palm', 19);
insert into crop_code_map (source_code, crop_name, category_id) values ('406', 'Mango', 19);
insert into crop_code_map (source_code, crop_name, category_id) values ('408', 'Papaya', 19);
insert into crop_code_map (source_code, crop_name, category_id) values ('409', 'Orange', 19);
insert into crop_code_map (source_code, crop_name, category_id) values ('410', 'Lemon', 19);
insert into crop_code_map (source_code, crop_name, category_id) values ('411', 'Guava', 19);
insert into crop_code_map (source_code, crop_name, category_id) values ('413', 'Water melon', 19);
insert into crop_code_map (source_code, crop_name, category_id) values ('414', 'Mandoline', 19);
insert into crop_code_map (source_code, crop_name, category_id) values ('501', 'Napia grass for fodder', 20);
insert into crop_code_map (source_code, crop_name, category_id) values ('502', 'Maize for fodder', 20);
insert into crop_code_map (source_code, crop_name, category_id) values ('503', 'Soybean for fodder', 20);
insert into crop_code_map (source_code, crop_name, category_id) values ('505', 'Desmodium', 20);
insert into crop_code_map (source_code, crop_name, category_id) values ('506', 'Mucuna', 20);
insert into crop_code_map (source_code, crop_name, category_id) values ('508', 'Tripsacum', 20);
insert into crop_code_map (source_code, crop_name, category_id) values ('510', 'Other fodder crop (specify)', 20);

prompt === POPULATING CROPS FROM BOTH SURVEYS ===
insert into crops (crop_name, category_id)
select crop_name, category_id from crop_code_map
union
select distinct trim(s.s2q4), c.category_id
from stg_production_2024 s
join crop_categories c on trim(s.cropcategory) = c.category_name;

prompt === VERIFYING CROP COVERAGE ===
select count(*) as mapped_2022_codes from crop_code_map;
select count(*) as total_standardized_crops from crops;

select count(*) as unmapped_2022_records
from stg_production_2022 s
where not exists (
    select 1 from crop_code_map m join crops c
      on c.crop_name = m.crop_name and c.category_id = m.category_id
    where m.source_code = trim(s.s2q4)
      and to_char(m.category_id) = trim(s.cropcategory)
);

select count(*) as unmapped_2024_records
from stg_production_2024 s
where not exists (
    select 1 from crops c join crop_categories cc on c.category_id = cc.category_id
    where c.crop_name = trim(s.s2q4) and cc.category_name = trim(s.cropcategory)
);

select cc.category_name, count(c.crop_id) as total_crops
from crop_categories cc left join crops c on c.category_id = cc.category_id
 group by cc.category_name order by cc.category_name;

commit;
prompt === CROP MAPPING COMPLETE ===
set define on;
whenever sqlerror continue;
