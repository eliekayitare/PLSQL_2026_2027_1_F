
SET DEFINE OFF

-- ---------------------------------------------------------------------
-- 0. Empty the reference tables first (children before parents),
--    so this script can be re-run. Only works while no survey data
--    has been loaded yet.
-- ---------------------------------------------------------------------
DELETE FROM user_role;
DELETE FROM app_user;
DELETE FROM app_role;
DELETE FROM crop;
DELETE FROM animal_type;
DELETE FROM season;
DELETE FROM district;
DELETE FROM province;

-- ---------------------------------------------------------------------
-- 1. PROVINCE (5) - NISR codes
-- ---------------------------------------------------------------------
INSERT INTO province (province_id, province_name) VALUES (1, 'City of Kigali');
INSERT INTO province (province_id, province_name) VALUES (2, 'Southern');
INSERT INTO province (province_id, province_name) VALUES (3, 'Western');
INSERT INTO province (province_id, province_name) VALUES (4, 'Northern');
INSERT INTO province (province_id, province_name) VALUES (5, 'Eastern');

-- ---------------------------------------------------------------------
-- 2. DISTRICT (30) - NISR codes; the first digit is the province
-- ---------------------------------------------------------------------
INSERT INTO district (district_id, district_name, province_id) VALUES (11, 'Nyarugenge', 1);
INSERT INTO district (district_id, district_name, province_id) VALUES (12, 'Gasabo', 1);
INSERT INTO district (district_id, district_name, province_id) VALUES (13, 'Kicukiro', 1);
INSERT INTO district (district_id, district_name, province_id) VALUES (21, 'Nyanza', 2);
INSERT INTO district (district_id, district_name, province_id) VALUES (22, 'Gisagara', 2);
INSERT INTO district (district_id, district_name, province_id) VALUES (23, 'Nyaruguru', 2);
INSERT INTO district (district_id, district_name, province_id) VALUES (24, 'Huye', 2);
INSERT INTO district (district_id, district_name, province_id) VALUES (25, 'Nyamagabe', 2);
INSERT INTO district (district_id, district_name, province_id) VALUES (26, 'Ruhango', 2);
INSERT INTO district (district_id, district_name, province_id) VALUES (27, 'Muhanga', 2);
INSERT INTO district (district_id, district_name, province_id) VALUES (28, 'Kamonyi', 2);
INSERT INTO district (district_id, district_name, province_id) VALUES (31, 'Karongi', 3);
INSERT INTO district (district_id, district_name, province_id) VALUES (32, 'Rutsiro', 3);
INSERT INTO district (district_id, district_name, province_id) VALUES (33, 'Rubavu', 3);
INSERT INTO district (district_id, district_name, province_id) VALUES (34, 'Nyabihu', 3);
INSERT INTO district (district_id, district_name, province_id) VALUES (35, 'Ngororero', 3);
INSERT INTO district (district_id, district_name, province_id) VALUES (36, 'Rusizi', 3);
INSERT INTO district (district_id, district_name, province_id) VALUES (37, 'Nyamasheke', 3);
INSERT INTO district (district_id, district_name, province_id) VALUES (41, 'Rulindo', 4);
INSERT INTO district (district_id, district_name, province_id) VALUES (42, 'Gakenke', 4);
INSERT INTO district (district_id, district_name, province_id) VALUES (43, 'Musanze', 4);
INSERT INTO district (district_id, district_name, province_id) VALUES (44, 'Burera', 4);
INSERT INTO district (district_id, district_name, province_id) VALUES (45, 'Gicumbi', 4);
INSERT INTO district (district_id, district_name, province_id) VALUES (51, 'Rwamagana', 5);
INSERT INTO district (district_id, district_name, province_id) VALUES (52, 'Nyagatare', 5);
INSERT INTO district (district_id, district_name, province_id) VALUES (53, 'Gatsibo', 5);
INSERT INTO district (district_id, district_name, province_id) VALUES (54, 'Kayonza', 5);
INSERT INTO district (district_id, district_name, province_id) VALUES (55, 'Kirehe', 5);
INSERT INTO district (district_id, district_name, province_id) VALUES (56, 'Ngoma', 5);
INSERT INTO district (district_id, district_name, province_id) VALUES (57, 'Bugesera', 5);

-- ---------------------------------------------------------------------
-- 3. SEASON (1) - Season A 2024 runs Sep 2023 to Feb 2024
-- ---------------------------------------------------------------------
INSERT INTO season (season_id, season_code, season_letter, season_year, start_date, end_date, status)
VALUES (1, 'A-2024', 'A', 2024, DATE '2023-09-01', DATE '2024-02-29', 'OPEN');

-- ---------------------------------------------------------------------
-- 4. ANIMAL_TYPE (23) - NISR codes, name split into species + breed
-- ---------------------------------------------------------------------
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (1, 'Cattle', 'Exotic');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (2, 'Cattle', 'Cross');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (3, 'Cattle', 'Local');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (4, 'Goat', 'Exotic');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (5, 'Goat', 'Cross');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (6, 'Goat', 'Local');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (7, 'Sheep', 'Exotic');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (8, 'Sheep', 'Cross');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (9, 'Sheep', 'Local');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (10, 'Pig', 'Exotic');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (11, 'Pig', 'Cross');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (12, 'Pig', 'Local');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (13, 'Chicken', 'Broiler');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (14, 'Chicken', 'Layers');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (15, 'Chicken', 'Dual purpose');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (16, 'Chicken', 'Local');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (17, 'Duck', 'Local');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (18, 'Turkey', 'Local');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (19, 'Rabbit', 'Exotic');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (20, 'Rabbit', 'Cross');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (21, 'Rabbit', 'Local');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (22, 'Guinea pig', 'Local');
INSERT INTO animal_type (animal_type_id, species, breed) VALUES (23, 'Other', 'Other');

-- ---------------------------------------------------------------------
-- 5. CROP (79) - SAS crop names and groups.
--    max_yield_t_ha (rule 5) = yield reached by only the top 1% of real
--    Season A 2024 harvests of that crop. Crops with fewer than 30
--    harvests measured in kg get no limit (NULL = never flagged).
-- ---------------------------------------------------------------------
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (1, 'Amaranth', 'Vegetables', 20.6);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (2, 'Apple', 'Fruits', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (3, 'Artemesia', 'Other crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (4, 'Avocado', 'Fruits', 38.9);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (5, 'Banana for beer', 'Banana for beer', 8.3);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (6, 'Beet root', 'Vegetables', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (7, 'Black eggplant', 'Vegetables', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (8, 'Brocolli', 'Vegetables', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (9, 'Bush bean', 'Bush bean', 1.4);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (10, 'Cabbage', 'Vegetables', 19.9);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (11, 'Carrot', 'Vegetables', 20.2);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (12, 'Cassava', 'Cassava', 18.1);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (13, 'Cauliflower', 'Vegetables', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (14, 'Chia seeds', 'Other cereals', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (15, 'Climbing bean', 'Climbing bean', 1.9);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (16, 'Coffee', 'Other crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (17, 'Cooking banana', 'Cooking banana', 10.2);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (18, 'Cucumber', 'Vegetables', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (19, 'Desmodium', 'Fodder crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (20, 'Dessert banana', 'Dessert banana', 4.8);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (21, 'Eggplant', 'Vegetables', 21.9);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (22, 'French beans   ', 'Vegetables', 21.6);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (23, 'Garlic', 'Vegetables', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (24, 'Geranium', 'Other crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (25, 'Groundnut', 'Groundnut', 1.1);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (26, 'Irish potato', 'Irish potato', 21.1);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (27, 'Jack Fruits', 'Fruits', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (28, 'Leek', 'Vegetables', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (29, 'Lemon', 'Fruits', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (30, 'Lemongrass', 'Other crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (31, 'Levendine', 'Other crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (32, 'Macadamia', 'Other crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (33, 'Maize', 'Maize', 5.3);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (34, 'Maize for fodder', 'Fodder crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (35, 'Mango', 'Fruits', 43.4);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (36, 'Millet ', 'Other cereals', 2.1);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (37, 'Mucuna', 'Fodder crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (38, 'Napia grass', 'Other crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (39, 'Napia grass for fodder', 'Fodder crops', 69.3);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (40, 'Onion', 'Vegetables', 41.8);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (41, 'Orange', 'Fruits', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (42, 'Other annual crops (specify).', 'Other crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (43, 'Other cereal(specify)', 'Other cereals', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (44, 'Other fodder crop (specify)', 'Fodder crops', 32.1);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (45, 'Other perennial crop (Specify).', 'Other crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (46, 'Other seasonal crops(specify).', 'Other crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (47, 'Other seasonal vegetables(specify)', 'Vegetables', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (48, 'Other tubers(specify)', 'Other crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (49, 'Paddy rice', 'Paddy rice', 6.0);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (50, 'Palm', 'Fruits', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (51, 'Papaya', 'Fruits', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (52, 'Passion fruits', 'Fruits', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (53, 'Patchouli', 'Other crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (54, 'Pea', 'Pea', 0.9);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (55, 'Pepper', 'Vegetables', 32.1);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (56, 'Pineapple', 'Fruits', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (57, 'Pumpkin', 'Vegetables', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (58, 'Pyrethrum', 'Other crops', 0.7);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (59, 'Rosemary', 'Other crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (60, 'Setaria', 'Fodder crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (61, 'Small red bean', 'Bush bean', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (62, 'Sorghum', 'Sorghum', 3.0);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (63, 'Soybean', 'Soybean', 1.4);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (64, 'Soybean for fodder', 'Fodder crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (65, 'Spinach', 'Vegetables', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (66, 'Stevia', 'Other crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (67, 'Strawberry', 'Fruits', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (68, 'Sugar cane', 'Other crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (69, 'Sun flower', 'Other cereals', 0.6);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (70, 'Sweet pepper', 'Vegetables', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (71, 'Sweet potato', 'Sweet potato', 16.1);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (72, 'Taro', 'Taro & Yams', 14.6);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (73, 'Tobacco', 'Other crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (74, 'Tomato', 'Vegetables', 81.1);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (75, 'Tree tomato', 'Fruits', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (76, 'Tripsacum', 'Fodder crops', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (77, 'Water melon', 'Fruits', NULL);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (78, 'Wheat', 'Wheat', 3.1);
INSERT INTO crop (crop_id, crop_name, crop_group, max_yield_t_ha) VALUES (79, 'Yams', 'Taro & Yams', NULL);

-- ---------------------------------------------------------------------
-- 6. APP_ROLE (4)
-- ---------------------------------------------------------------------
INSERT INTO app_role (role_id, role_name, description) VALUES (1, 'ADMIN',      'Manages users and seasons; changes locked records with a reason');
INSERT INTO app_role (role_id, role_name, description) VALUES (2, 'DATA_ENTRY', 'Enters data for their own district only');
INSERT INTO app_role (role_id, role_name, description) VALUES (3, 'SUPERVISOR', 'Reviews flagged records; approves and locks them');
INSERT INTO app_role (role_id, role_name, description) VALUES (4, 'ANALYST',    'Reads reports and graphs, asks the AI; cannot change data');

-- ---------------------------------------------------------------------
-- 7. APP_USER (8 demo users)
--    Passwords are stored as a SHA-256 hash of  username:password,
--    never as plain text. Demo passwords (for the demo only):
--      patrick   Admin#2026      claudine/jean/divine   Entry#2026
--      eric/grace  Super#2026    aline/lecturer         Analyst#2026
--    DATA_ENTRY users are tied to a district (rule 7):
--      Claudine = Musanze (43), Jean = Huye (24), Divine = Nyagatare (52)
-- ---------------------------------------------------------------------
INSERT INTO app_user (user_id, username, full_name, password_hash, district_id)
VALUES (1, 'patrick', 'Patrick Mugisha', RAWTOHEX(STANDARD_HASH('patrick:Admin#2026', 'SHA256')), NULL);
INSERT INTO app_user (user_id, username, full_name, password_hash, district_id)
VALUES (2, 'claudine', 'Claudine Uwase', RAWTOHEX(STANDARD_HASH('claudine:Entry#2026', 'SHA256')), 43);
INSERT INTO app_user (user_id, username, full_name, password_hash, district_id)
VALUES (3, 'jean', 'Jean Niyonzima', RAWTOHEX(STANDARD_HASH('jean:Entry#2026', 'SHA256')), 24);
INSERT INTO app_user (user_id, username, full_name, password_hash, district_id)
VALUES (4, 'divine', 'Divine Ingabire', RAWTOHEX(STANDARD_HASH('divine:Entry#2026', 'SHA256')), 52);
INSERT INTO app_user (user_id, username, full_name, password_hash, district_id)
VALUES (5, 'eric', 'Eric Nshimiyimana', RAWTOHEX(STANDARD_HASH('eric:Super#2026', 'SHA256')), NULL);
INSERT INTO app_user (user_id, username, full_name, password_hash, district_id)
VALUES (6, 'grace', 'Grace Mukamana', RAWTOHEX(STANDARD_HASH('grace:Super#2026', 'SHA256')), NULL);
INSERT INTO app_user (user_id, username, full_name, password_hash, district_id)
VALUES (7, 'aline', 'Aline Uwera', RAWTOHEX(STANDARD_HASH('aline:Analyst#2026', 'SHA256')), NULL);
INSERT INTO app_user (user_id, username, full_name, password_hash, district_id)
VALUES (8, 'lecturer', 'Lecturer (read-only)', RAWTOHEX(STANDARD_HASH('lecturer:Analyst#2026', 'SHA256')), NULL);

-- ---------------------------------------------------------------------
-- 8. USER_ROLE (8) - who holds which role
-- ---------------------------------------------------------------------
INSERT INTO user_role (user_id, role_id) VALUES (1, 1);
INSERT INTO user_role (user_id, role_id) VALUES (2, 2);
INSERT INTO user_role (user_id, role_id) VALUES (3, 2);
INSERT INTO user_role (user_id, role_id) VALUES (4, 2);
INSERT INTO user_role (user_id, role_id) VALUES (5, 3);
INSERT INTO user_role (user_id, role_id) VALUES (6, 3);
INSERT INTO user_role (user_id, role_id) VALUES (7, 4);
INSERT INTO user_role (user_id, role_id) VALUES (8, 4);

COMMIT;

-- ---------------------------------------------------------------------
-- 9. Reset the automatic numbering. We set the IDs above by hand, so
--    Oracle's counter is still at 1; this moves it past the highest ID
--    so the next automatic ID does not clash.
-- ---------------------------------------------------------------------
ALTER TABLE season   MODIFY season_id GENERATED BY DEFAULT AS IDENTITY (START WITH LIMIT VALUE);
ALTER TABLE crop     MODIFY crop_id   GENERATED BY DEFAULT AS IDENTITY (START WITH LIMIT VALUE);
ALTER TABLE app_role MODIFY role_id   GENERATED BY DEFAULT AS IDENTITY (START WITH LIMIT VALUE);
ALTER TABLE app_user MODIFY user_id   GENERATED BY DEFAULT AS IDENTITY (START WITH LIMIT VALUE);

-- ---------------------------------------------------------------------
-- 10. Check - expected: 5, 30, 1, 23, 79, 4, 8, 8
-- ---------------------------------------------------------------------
SELECT 'PROVINCE'    AS table_name, COUNT(*) AS row_count FROM province    UNION ALL
SELECT 'DISTRICT',    COUNT(*) FROM district    UNION ALL
SELECT 'SEASON',      COUNT(*) FROM season      UNION ALL
SELECT 'ANIMAL_TYPE', COUNT(*) FROM animal_type UNION ALL
SELECT 'CROP',        COUNT(*) FROM crop        UNION ALL
SELECT 'APP_ROLE',    COUNT(*) FROM app_role    UNION ALL
SELECT 'APP_USER',    COUNT(*) FROM app_user    UNION ALL
SELECT 'USER_ROLE',   COUNT(*) FROM user_role;