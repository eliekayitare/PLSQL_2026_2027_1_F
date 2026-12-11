-- 02_reference_data.sql
-- Reference/lookup data for Household Service-Access Equity Monitor
-- Student: Mpole Qketzia (29027)

SET DEFINE OFF;

-- Zones
INSERT INTO ref_zones VALUES (1,'North Central');
INSERT INTO ref_zones VALUES (2,'North East');
INSERT INTO ref_zones VALUES (3,'North West');
INSERT INTO ref_zones VALUES (4,'South East');
INSERT INTO ref_zones VALUES (5,'South South');
INSERT INTO ref_zones VALUES (6,'South West');

-- States (Nigeria MICS HH7 codes)
INSERT INTO ref_states VALUES (1,'ABIA',4);
INSERT INTO ref_states VALUES (2,'ADAMAWA',2);
INSERT INTO ref_states VALUES (3,'AKWA IBOM',5);
INSERT INTO ref_states VALUES (4,'ANAMBRA',4);
INSERT INTO ref_states VALUES (5,'BAUCHI',2);
INSERT INTO ref_states VALUES (6,'BAYELSA',5);
INSERT INTO ref_states VALUES (7,'BENUE',1);
INSERT INTO ref_states VALUES (8,'BORNO',2);
INSERT INTO ref_states VALUES (9,'CROSS RIVER',5);
INSERT INTO ref_states VALUES (10,'DELTA',5);
INSERT INTO ref_states VALUES (11,'EBONYI',4);
INSERT INTO ref_states VALUES (12,'EDO',5);
INSERT INTO ref_states VALUES (13,'EKITI',6);
INSERT INTO ref_states VALUES (14,'ENUGU',4);
INSERT INTO ref_states VALUES (15,'GOMBE',2);
INSERT INTO ref_states VALUES (16,'IMO',4);
INSERT INTO ref_states VALUES (17,'JIGAWA',3);
INSERT INTO ref_states VALUES (18,'KADUNA',3);
INSERT INTO ref_states VALUES (19,'KANO',3);
INSERT INTO ref_states VALUES (20,'KATSINA',3);
INSERT INTO ref_states VALUES (21,'KEBBI',3);
INSERT INTO ref_states VALUES (22,'KOGI',1);
INSERT INTO ref_states VALUES (23,'KWARA',1);
INSERT INTO ref_states VALUES (24,'LAGOS',6);
INSERT INTO ref_states VALUES (25,'NASARAWA',1);
INSERT INTO ref_states VALUES (26,'NIGER',1);
INSERT INTO ref_states VALUES (27,'OGUN',6);
INSERT INTO ref_states VALUES (28,'ONDO',6);
INSERT INTO ref_states VALUES (29,'OSUN',6);
INSERT INTO ref_states VALUES (30,'OYO',6);
INSERT INTO ref_states VALUES (31,'PLATEAU',1);
INSERT INTO ref_states VALUES (32,'RIVERS',5);
INSERT INTO ref_states VALUES (33,'SOKOTO',3);
INSERT INTO ref_states VALUES (34,'TARABA',2);
INSERT INTO ref_states VALUES (35,'YOBE',2);
INSERT INTO ref_states VALUES (36,'ZAMFARA',3);
INSERT INTO ref_states VALUES (37,'FCT',1);

-- Areas (HH6)
INSERT INTO ref_areas VALUES (1,'URBAN');
INSERT INTO ref_areas VALUES (2,'RURAL');

-- Survey period
INSERT INTO ref_survey_periods VALUES (2021,2021,'MICS6','Nigeria MICS 2021 (Round 6) - UNICEF/NBS');

-- Indicator codes: WATER (WS1)
INSERT INTO ref_indicator_codes VALUES (10011,'WATER','11','Piped into dwelling','Y','Y');
INSERT INTO ref_indicator_codes VALUES (10012,'WATER','12','Piped to yard/plot','Y','Y');
INSERT INTO ref_indicator_codes VALUES (10013,'WATER','13','Piped to neighbour','Y','Y');
INSERT INTO ref_indicator_codes VALUES (10014,'WATER','14','Public tap/standpipe','Y','Y');
INSERT INTO ref_indicator_codes VALUES (10021,'WATER','21','Tube well/borehole','Y','Y');
INSERT INTO ref_indicator_codes VALUES (10031,'WATER','31','Protected well','Y','Y');
INSERT INTO ref_indicator_codes VALUES (10032,'WATER','32','Unprotected well','N','Y');
INSERT INTO ref_indicator_codes VALUES (10041,'WATER','41','Protected spring','Y','Y');
INSERT INTO ref_indicator_codes VALUES (10042,'WATER','42','Unprotected spring','N','Y');
INSERT INTO ref_indicator_codes VALUES (10051,'WATER','51','Rainwater','Y','Y');
INSERT INTO ref_indicator_codes VALUES (10061,'WATER','61','Tanker-truck','Y','Y');
INSERT INTO ref_indicator_codes VALUES (10071,'WATER','71','Cart with small tank','Y','Y');
INSERT INTO ref_indicator_codes VALUES (10072,'WATER','72','Water kiosk','Y','Y');
INSERT INTO ref_indicator_codes VALUES (10081,'WATER','81','Surface water','N','Y');
INSERT INTO ref_indicator_codes VALUES (10091,'WATER','91','Bottled water','Y','Y');
INSERT INTO ref_indicator_codes VALUES (10092,'WATER','92','Sachet water','Y','Y');
INSERT INTO ref_indicator_codes VALUES (10096,'WATER','96','Other','N','Y');
INSERT INTO ref_indicator_codes VALUES (10099,'WATER','99','No response','N','N');

-- SANITATION (WS11)
INSERT INTO ref_indicator_codes VALUES (11011,'SANITATION','11','Flush to piped sewer','Y','Y');
INSERT INTO ref_indicator_codes VALUES (11012,'SANITATION','12','Flush to septic tank','Y','Y');
INSERT INTO ref_indicator_codes VALUES (11013,'SANITATION','13','Flush to pit latrine','Y','Y');
INSERT INTO ref_indicator_codes VALUES (11014,'SANITATION','14','Flush to open drain','N','Y');
INSERT INTO ref_indicator_codes VALUES (11018,'SANITATION','18','Flush to DK where','Y','Y');
INSERT INTO ref_indicator_codes VALUES (11021,'SANITATION','21','VIP latrine','Y','Y');
INSERT INTO ref_indicator_codes VALUES (11022,'SANITATION','22','Pit latrine with slab','Y','Y');
INSERT INTO ref_indicator_codes VALUES (11023,'SANITATION','23','Pit latrine without slab/open pit','N','Y');
INSERT INTO ref_indicator_codes VALUES (11031,'SANITATION','31','Composting toilet','Y','Y');
INSERT INTO ref_indicator_codes VALUES (11041,'SANITATION','41','Bucket','N','Y');
INSERT INTO ref_indicator_codes VALUES (11051,'SANITATION','51','Hanging toilet/latrine','N','Y');
INSERT INTO ref_indicator_codes VALUES (11095,'SANITATION','95','No facility/bush/field','N','Y');
INSERT INTO ref_indicator_codes VALUES (11096,'SANITATION','96','Other','N','Y');
INSERT INTO ref_indicator_codes VALUES (11099,'SANITATION','99','No response','N','N');

-- ELECTRICITY (HC8)
INSERT INTO ref_indicator_codes VALUES (12001,'ELECTRICITY','1','Interconnected grid','Y','Y');
INSERT INTO ref_indicator_codes VALUES (12002,'ELECTRICITY','2','Off-grid (generator/inverter/solar)','Y','Y');
INSERT INTO ref_indicator_codes VALUES (12003,'ELECTRICITY','3','No electricity','N','Y');
INSERT INTO ref_indicator_codes VALUES (12009,'ELECTRICITY','9','No response','N','N');

-- COOKING (EU1)
INSERT INTO ref_indicator_codes VALUES (13001,'COOKING','1','Electric stove','Y','Y');
INSERT INTO ref_indicator_codes VALUES (13002,'COOKING','2','Solar cooker','Y','Y');
INSERT INTO ref_indicator_codes VALUES (13003,'COOKING','3','LPG/cooking gas stove','Y','Y');
INSERT INTO ref_indicator_codes VALUES (13004,'COOKING','4','Piped natural gas stove','Y','Y');
INSERT INTO ref_indicator_codes VALUES (13005,'COOKING','5','Biogas stove','Y','Y');
INSERT INTO ref_indicator_codes VALUES (13006,'COOKING','6','Liquid fuel stove','N','Y');
INSERT INTO ref_indicator_codes VALUES (13007,'COOKING','7','Manufactured solid fuel stove','N','Y');
INSERT INTO ref_indicator_codes VALUES (13008,'COOKING','8','Traditional solid fuel stove','N','Y');
INSERT INTO ref_indicator_codes VALUES (13009,'COOKING','9','Three stone stove/open fire','N','Y');
INSERT INTO ref_indicator_codes VALUES (13096,'COOKING','96','Other','N','Y');
INSERT INTO ref_indicator_codes VALUES (13097,'COOKING','97','No food cooked in household','N','N');
INSERT INTO ref_indicator_codes VALUES (13099,'COOKING','99','No response','N','N');

-- HANDWASH PLACE (HW1)
INSERT INTO ref_indicator_codes VALUES (14001,'HANDWASH','1','Fixed facility in dwelling','Y','Y');
INSERT INTO ref_indicator_codes VALUES (14002,'HANDWASH','2','Fixed facility in yard/plot','Y','Y');
INSERT INTO ref_indicator_codes VALUES (14003,'HANDWASH','3','Mobile object observed','Y','Y');
INSERT INTO ref_indicator_codes VALUES (14004,'HANDWASH','4','No handwashing place observed','N','Y');
INSERT INTO ref_indicator_codes VALUES (14005,'HANDWASH','5','No permission to see','N','N');
INSERT INTO ref_indicator_codes VALUES (14006,'HANDWASH','6','Other reason','N','N');

-- Roles
INSERT INTO app_roles VALUES ('DATA_OFFICER','Data/Survey Officer','Loads staging data, validates/cleans records, reviews rejected rows, submits corrections.');
INSERT INTO app_roles VALUES ('PLANNER','Planner/Analyst','Queries indicators, computes equity metrics, compares regions/groups, generates reports.');
INSERT INTO app_roles VALUES ('ADMIN','System Administrator','Manages users/roles and status, configures reference/rules/thresholds, reviews audit logs.');

-- Sample users
INSERT INTO app_users (user_id, username, full_name, role_code, status) VALUES (seq_user.NEXTVAL,'qmpole','Mpole Qketzia','ADMIN','ACTIVE');
INSERT INTO app_users (user_id, username, full_name, role_code, status) VALUES (seq_user.NEXTVAL,'dofficier','Amina Yusuf','DATA_OFFICER','ACTIVE');
INSERT INTO app_users (user_id, username, full_name, role_code, status) VALUES (seq_user.NEXTVAL,'planner1','Chinedu Okafor','PLANNER','ACTIVE');
INSERT INTO app_users (user_id, username, full_name, role_code, status) VALUES (seq_user.NEXTVAL,'inactive_user','Test Inactive','PLANNER','INACTIVE');

COMMIT;
