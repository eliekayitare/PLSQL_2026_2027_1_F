-- =====================================================================
-- 02_reference_data.sql
-- Cancer Burden and Health Spending Monitor for Africa
-- Leslie Munana (29638)
--
-- RUN AS: CANCER_MONITOR
-- Fills the reference tables: data sources, the 54 countries, how each
-- source spells each country, cancer types, indicators, roles and the
-- first users.
--
-- Safe to re-run: step 0 empties these tables first.
-- Note: Cote d'Ivoire is written with UNISTR('C\00F4te ...') so the o-circumflex
-- is stored correctly whatever encoding SQL Developer reads the file in.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0. Empty the reference tables (children first)
-- ---------------------------------------------------------------------
DELETE FROM app_users;
DELETE FROM roles;
DELETE FROM indicators;
DELETE FROM cancer_types;
DELETE FROM country_aliases;
DELETE FROM countries;
DELETE FROM data_sources;

-- ---------------------------------------------------------------------
-- 1. Data sources
-- ---------------------------------------------------------------------
INSERT INTO data_sources (source_code, source_name, url, citation) VALUES
  ('GBD', 'IHME Global Burden of Disease Study 2023', 'https://vizhub.healthdata.org/gbd-results/',
   'Global Burden of Disease Collaborative Network. Global Burden of Disease Study 2023 (GBD 2023) Results. Seattle, United States: Institute for Health Metrics and Evaluation (IHME), 2024.');
INSERT INTO data_sources (source_code, source_name, url, citation) VALUES
  ('WB', 'World Bank World Development Indicators', 'https://databank.worldbank.org',
   'World Bank. World Development Indicators. Licence CC BY-4.0.');
INSERT INTO data_sources (source_code, source_name, url, citation) VALUES
  ('GLOBOCAN', 'IARC GLOBOCAN 2024 - Cancer Tomorrow', 'https://gco.iarc.who.int/tomorrow',
   'International Agency for Research on Cancer. Global Cancer Observatory: Cancer Tomorrow. Lyon, France: IARC.');

-- ---------------------------------------------------------------------
-- 2. The 54 African countries (ISO codes, UN regions)
-- ---------------------------------------------------------------------
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('DZA', 12, 'Algeria', 'Northern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('AGO', 24, 'Angola', 'Central');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('BEN', 204, 'Benin', 'Western');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('BWA', 72, 'Botswana', 'Southern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('BFA', 854, 'Burkina Faso', 'Western');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('BDI', 108, 'Burundi', 'Eastern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('CPV', 132, 'Cabo Verde', 'Western');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('CMR', 120, 'Cameroon', 'Central');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('CAF', 140, 'Central African Republic', 'Central');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('TCD', 148, 'Chad', 'Central');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('COM', 174, 'Comoros', 'Eastern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('CIV', 384, UNISTR('C\00F4te d''Ivoire'), 'Western');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('COD', 180, 'Democratic Republic of the Congo', 'Central');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('DJI', 262, 'Djibouti', 'Eastern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('EGY', 818, 'Egypt', 'Northern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('GNQ', 226, 'Equatorial Guinea', 'Central');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('ERI', 232, 'Eritrea', 'Eastern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('SWZ', 748, 'Eswatini', 'Southern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('ETH', 231, 'Ethiopia', 'Eastern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('GAB', 266, 'Gabon', 'Central');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('GMB', 270, 'Gambia', 'Western');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('GHA', 288, 'Ghana', 'Western');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('GIN', 324, 'Guinea', 'Western');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('GNB', 624, 'Guinea-Bissau', 'Western');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('KEN', 404, 'Kenya', 'Eastern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('LSO', 426, 'Lesotho', 'Southern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('LBR', 430, 'Liberia', 'Western');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('LBY', 434, 'Libya', 'Northern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('MDG', 450, 'Madagascar', 'Eastern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('MWI', 454, 'Malawi', 'Eastern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('MLI', 466, 'Mali', 'Western');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('MRT', 478, 'Mauritania', 'Western');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('MUS', 480, 'Mauritius', 'Eastern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('MAR', 504, 'Morocco', 'Northern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('MOZ', 508, 'Mozambique', 'Eastern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('NAM', 516, 'Namibia', 'Southern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('NER', 562, 'Niger', 'Western');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('NGA', 566, 'Nigeria', 'Western');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('COG', 178, 'Republic of the Congo', 'Central');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('RWA', 646, 'Rwanda', 'Eastern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('STP', 678, 'Sao Tome and Principe', 'Central');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('SEN', 686, 'Senegal', 'Western');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('SYC', 690, 'Seychelles', 'Eastern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('SLE', 694, 'Sierra Leone', 'Western');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('SOM', 706, 'Somalia', 'Eastern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('ZAF', 710, 'South Africa', 'Southern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('SSD', 728, 'South Sudan', 'Eastern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('SDN', 729, 'Sudan', 'Northern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('TZA', 834, 'Tanzania', 'Eastern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('TGO', 768, 'Togo', 'Western');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('TUN', 788, 'Tunisia', 'Northern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('UGA', 800, 'Uganda', 'Eastern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('ZMB', 894, 'Zambia', 'Eastern');
INSERT INTO countries (country_code, iso_num, country_name, region) VALUES ('ZWE', 716, 'Zimbabwe', 'Eastern');

-- ---------------------------------------------------------------------
-- 3. How each source spells each country
--    WB: 54 names, GBD: 54 names, GLOBOCAN: 53 names
--    (GLOBOCAN has no Seychelles, and its extra "France, La Reunion"
--     is deliberately NOT listed, so the loader will reject those rows)
-- ---------------------------------------------------------------------
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Algeria', 'DZA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Angola', 'AGO');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Benin', 'BEN');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Botswana', 'BWA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Burkina Faso', 'BFA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Burundi', 'BDI');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Cabo Verde', 'CPV');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Cameroon', 'CMR');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Central African Republic', 'CAF');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Chad', 'TCD');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Comoros', 'COM');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Congo, Dem. Rep.', 'COD');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Congo, Rep.', 'COG');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Cote d''Ivoire', 'CIV');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Djibouti', 'DJI');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Egypt, Arab Rep.', 'EGY');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Equatorial Guinea', 'GNQ');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Eritrea', 'ERI');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Eswatini', 'SWZ');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Ethiopia', 'ETH');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Gabon', 'GAB');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Gambia, The', 'GMB');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Ghana', 'GHA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Guinea', 'GIN');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Guinea-Bissau', 'GNB');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Kenya', 'KEN');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Lesotho', 'LSO');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Liberia', 'LBR');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Libya', 'LBY');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Madagascar', 'MDG');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Malawi', 'MWI');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Mali', 'MLI');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Mauritania', 'MRT');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Mauritius', 'MUS');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Morocco', 'MAR');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Mozambique', 'MOZ');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Namibia', 'NAM');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Niger', 'NER');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Nigeria', 'NGA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Rwanda', 'RWA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Sao Tome and Principe', 'STP');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Senegal', 'SEN');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Seychelles', 'SYC');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Sierra Leone', 'SLE');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Somalia, Fed. Rep.', 'SOM');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'South Africa', 'ZAF');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'South Sudan', 'SSD');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Sudan', 'SDN');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Tanzania', 'TZA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Togo', 'TGO');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Tunisia', 'TUN');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Uganda', 'UGA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Zambia', 'ZMB');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('WB', 'Zimbabwe', 'ZWE');

INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Algeria', 'DZA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Angola', 'AGO');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Benin', 'BEN');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Botswana', 'BWA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Burkina Faso', 'BFA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Burundi', 'BDI');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Cabo Verde', 'CPV');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Cameroon', 'CMR');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Central African Republic', 'CAF');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Chad', 'TCD');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Comoros', 'COM');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Congo', 'COG');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', UNISTR('C\00F4te d''Ivoire'), 'CIV');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Democratic Republic of the Congo', 'COD');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Djibouti', 'DJI');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Egypt', 'EGY');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Equatorial Guinea', 'GNQ');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Eritrea', 'ERI');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Eswatini', 'SWZ');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Ethiopia', 'ETH');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Gabon', 'GAB');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Gambia', 'GMB');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Ghana', 'GHA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Guinea', 'GIN');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Guinea-Bissau', 'GNB');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Kenya', 'KEN');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Lesotho', 'LSO');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Liberia', 'LBR');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Libya', 'LBY');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Madagascar', 'MDG');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Malawi', 'MWI');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Mali', 'MLI');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Mauritania', 'MRT');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Mauritius', 'MUS');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Morocco', 'MAR');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Mozambique', 'MOZ');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Namibia', 'NAM');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Niger', 'NER');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Nigeria', 'NGA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Rwanda', 'RWA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Sao Tome and Principe', 'STP');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Senegal', 'SEN');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Seychelles', 'SYC');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Sierra Leone', 'SLE');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Somalia', 'SOM');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'South Africa', 'ZAF');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'South Sudan', 'SSD');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Sudan', 'SDN');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Togo', 'TGO');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Tunisia', 'TUN');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Uganda', 'UGA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'United Republic of Tanzania', 'TZA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Zambia', 'ZMB');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GBD', 'Zimbabwe', 'ZWE');

INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Algeria', 'DZA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Angola', 'AGO');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Benin', 'BEN');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Botswana', 'BWA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Burkina Faso', 'BFA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Burundi', 'BDI');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Cameroon', 'CMR');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Cape Verde', 'CPV');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Central African Republic', 'CAF');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Chad', 'TCD');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Comoros', 'COM');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Congo, Democratic Republic of', 'COD');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Congo, Republic of', 'COG');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', UNISTR('C\00F4te d''Ivoire'), 'CIV');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Djibouti', 'DJI');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Egypt', 'EGY');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Equatorial Guinea', 'GNQ');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Eritrea', 'ERI');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Eswatini', 'SWZ');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Ethiopia', 'ETH');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Gabon', 'GAB');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Ghana', 'GHA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Guinea', 'GIN');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Guinea-Bissau', 'GNB');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Kenya', 'KEN');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Lesotho', 'LSO');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Liberia', 'LBR');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Libya', 'LBY');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Madagascar', 'MDG');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Malawi', 'MWI');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Mali', 'MLI');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Mauritania', 'MRT');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Mauritius', 'MUS');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Morocco', 'MAR');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Mozambique', 'MOZ');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Namibia', 'NAM');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Niger', 'NER');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Nigeria', 'NGA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Rwanda', 'RWA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Sao Tome and Principe', 'STP');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Senegal', 'SEN');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Sierra Leone', 'SLE');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Somalia', 'SOM');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'South Africa', 'ZAF');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'South Sudan', 'SSD');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Sudan', 'SDN');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Tanzania, United Republic of', 'TZA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'The Republic of the Gambia', 'GMB');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Togo', 'TGO');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Tunisia', 'TUN');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Uganda', 'UGA');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Zambia', 'ZMB');
INSERT INTO country_aliases (source_code, alias_name, country_code) VALUES ('GLOBOCAN', 'Zimbabwe', 'ZWE');

-- ---------------------------------------------------------------------
-- 4. Cancer types (globocan_id = the "Cancer id" in the GLOBOCAN files)
-- ---------------------------------------------------------------------
INSERT INTO cancer_types (cancer_code, cancer_name, gbd_name, globocan_id) VALUES ('BREAST', 'Breast cancer',   'Breast cancer',   20);
INSERT INTO cancer_types (cancer_code, cancer_name, gbd_name, globocan_id) VALUES ('CERVIX', 'Cervical cancer', 'Cervical cancer', 23);

-- ---------------------------------------------------------------------
-- 5. World Bank indicators
-- ---------------------------------------------------------------------
INSERT INTO indicators (indicator_code, indicator_name, unit) VALUES ('SH.XPD.CHEX.PC.CD', 'Current health expenditure per capita', 'current US$');
INSERT INTO indicators (indicator_code, indicator_name, unit) VALUES ('SH.XPD.CHEX.GD.ZS', 'Current health expenditure', '% of GDP');
INSERT INTO indicators (indicator_code, indicator_name, unit) VALUES ('SP.DYN.LE00.IN',    'Life expectancy at birth, total', 'years');
INSERT INTO indicators (indicator_code, indicator_name, unit) VALUES ('SP.DYN.LE00.FE.IN', 'Life expectancy at birth, female', 'years');
INSERT INTO indicators (indicator_code, indicator_name, unit) VALUES ('SP.POP.TOTL',       'Population, total', 'people');
INSERT INTO indicators (indicator_code, indicator_name, unit) VALUES ('SH.DYN.MORT',       'Mortality rate, under-5', 'per 1,000 live births');
INSERT INTO indicators (indicator_code, indicator_name, unit) VALUES ('SP.POP.TOTL.FE.IN', 'Population, female', 'people');

-- ---------------------------------------------------------------------
-- 6. Roles
-- ---------------------------------------------------------------------
INSERT INTO roles (role_code, role_name, description) VALUES
  ('ANALYST', 'Ministry analyst', 'Loads and approves data, runs trend reports and predictions, sets alert limits.');
INSERT INTO roles (role_code, role_name, description) VALUES
  ('OFFICER', 'Health officer', 'Views approved reports and alerts for their own country only; can acknowledge or close alerts.');
INSERT INTO roles (role_code, role_name, description) VALUES
  ('ADMIN',   'Administrator', 'Creates and deactivates users, assigns roles, reviews the audit history.');

-- ---------------------------------------------------------------------
-- 7. First users (test accounts for the demo)
--    officer_old is INACTIVE, to show that inactive users are blocked.
-- ---------------------------------------------------------------------
INSERT INTO app_users (username, full_name, role_code, country_code, is_active) VALUES ('admin',       'System Administrator', 'ADMIN',   NULL,  'Y');
INSERT INTO app_users (username, full_name, role_code, country_code, is_active) VALUES ('analyst',     'Ministry Analyst',     'ANALYST', NULL,  'Y');
INSERT INTO app_users (username, full_name, role_code, country_code, is_active) VALUES ('officer_rwa', 'Health Officer Rwanda','OFFICER', 'RWA', 'Y');
INSERT INTO app_users (username, full_name, role_code, country_code, is_active) VALUES ('officer_ken', 'Health Officer Kenya', 'OFFICER', 'KEN', 'Y');
INSERT INTO app_users (username, full_name, role_code, country_code, is_active) VALUES ('officer_old', 'Former Health Officer','OFFICER', 'NGA', 'N');

COMMIT;

-- ---------------------------------------------------------------------
-- Check: expected 3, 54, 161, 2, 7, 3, 5
-- ---------------------------------------------------------------------
SELECT 'data_sources'    AS table_name, COUNT(*) AS row_count FROM data_sources    UNION ALL
SELECT 'countries',        COUNT(*) FROM countries        UNION ALL
SELECT 'country_aliases',  COUNT(*) FROM country_aliases  UNION ALL
SELECT 'cancer_types',     COUNT(*) FROM cancer_types     UNION ALL
SELECT 'indicators',       COUNT(*) FROM indicators       UNION ALL
SELECT 'roles',            COUNT(*) FROM roles            UNION ALL
SELECT 'app_users',        COUNT(*) FROM app_users;
