-- =====================================================================
-- SokoTrust | 03_seed_reference_data.sql   (run as SOKOTRUST)
-- Roles, the 30 districts of Rwanda, the state->district mapping used for
-- the Olist data, configurable thresholds and violation types.
-- =====================================================================
SET ECHO ON
WHENEVER SQLERROR EXIT FAILURE

-- Roles (Section 2) ----------------------------------------------------
INSERT INTO roles VALUES (1,'CONSUMER','Consumer','Browses, orders, pays, complains, reviews delivered orders, requests refunds');
INSERT INTO roles VALUES (2,'SELLER','Seller','Sells only after RDB licence verification; handles own products, orders and complaints');
INSERT INTO roles VALUES (3,'RDB_OFFICER','RDB Officer','Verifies, rejects and suspends business licences');
INSERT INTO roles VALUES (4,'COMPLIANCE_OFFICER','Compliance Officer','Handles alerts and violations; suspends and reactivates sellers');
INSERT INTO roles VALUES (5,'RICA_INSPECTOR','RICA Inspector','Read-only access to violations, evidence, reports and histories');
INSERT INTO roles VALUES (6,'ADMIN','Administrator','Creates users, assigns roles, (de)activates accounts, manages configuration');

-- Districts of Rwanda (5 provinces, 30 districts) ------------------------
INSERT INTO districts VALUES ( 1,'Gasabo','Kigali City');
INSERT INTO districts VALUES ( 2,'Kicukiro','Kigali City');
INSERT INTO districts VALUES ( 3,'Nyarugenge','Kigali City');
INSERT INTO districts VALUES ( 4,'Burera','Northern');
INSERT INTO districts VALUES ( 5,'Gakenke','Northern');
INSERT INTO districts VALUES ( 6,'Gicumbi','Northern');
INSERT INTO districts VALUES ( 7,'Musanze','Northern');
INSERT INTO districts VALUES ( 8,'Rulindo','Northern');
INSERT INTO districts VALUES ( 9,'Gisagara','Southern');
INSERT INTO districts VALUES (10,'Huye','Southern');
INSERT INTO districts VALUES (11,'Kamonyi','Southern');
INSERT INTO districts VALUES (12,'Muhanga','Southern');
INSERT INTO districts VALUES (13,'Nyamagabe','Southern');
INSERT INTO districts VALUES (14,'Nyanza','Southern');
INSERT INTO districts VALUES (15,'Nyaruguru','Southern');
INSERT INTO districts VALUES (16,'Ruhango','Southern');
INSERT INTO districts VALUES (17,'Bugesera','Eastern');
INSERT INTO districts VALUES (18,'Gatsibo','Eastern');
INSERT INTO districts VALUES (19,'Kayonza','Eastern');
INSERT INTO districts VALUES (20,'Kirehe','Eastern');
INSERT INTO districts VALUES (21,'Ngoma','Eastern');
INSERT INTO districts VALUES (22,'Nyagatare','Eastern');
INSERT INTO districts VALUES (23,'Rwamagana','Eastern');
INSERT INTO districts VALUES (24,'Karongi','Western');
INSERT INTO districts VALUES (25,'Ngororero','Western');
INSERT INTO districts VALUES (26,'Nyabihu','Western');
INSERT INTO districts VALUES (27,'Nyamasheke','Western');
INSERT INTO districts VALUES (28,'Rubavu','Western');
INSERT INTO districts VALUES (29,'Rusizi','Western');
INSERT INTO districts VALUES (30,'Rutsiro','Western');

-- Brazilian state -> Rwandan district (documented in docs/03_data_adaptation.md)
-- Ranked by Olist customer volume: busiest states map to Kigali and the
-- secondary cities so that the regional mix stays realistic.
INSERT INTO region_map VALUES ('SP', 1) /* Gasabo */;
INSERT INTO region_map VALUES ('RJ', 2) /* Kicukiro */;
INSERT INTO region_map VALUES ('MG', 3) /* Nyarugenge */;
INSERT INTO region_map VALUES ('RS', 7) /* Musanze */;
INSERT INTO region_map VALUES ('PR',10) /* Huye */;
INSERT INTO region_map VALUES ('SC',28) /* Rubavu */;
INSERT INTO region_map VALUES ('BA',12) /* Muhanga */;
INSERT INTO region_map VALUES ('DF',23) /* Rwamagana */;
INSERT INTO region_map VALUES ('ES',29) /* Rusizi */;
INSERT INTO region_map VALUES ('GO',22) /* Nyagatare */;
INSERT INTO region_map VALUES ('PE',17) /* Bugesera */;
INSERT INTO region_map VALUES ('CE',19) /* Kayonza */;
INSERT INTO region_map VALUES ('PA',24) /* Karongi */;
INSERT INTO region_map VALUES ('MT',14) /* Nyanza */;
INSERT INTO region_map VALUES ('MA', 6) /* Gicumbi */;
INSERT INTO region_map VALUES ('MS',11) /* Kamonyi */;
INSERT INTO region_map VALUES ('PB', 8) /* Rulindo */;
INSERT INTO region_map VALUES ('PI',21) /* Ngoma */;
INSERT INTO region_map VALUES ('RN',20) /* Kirehe */;
INSERT INTO region_map VALUES ('AL', 5) /* Gakenke */;
INSERT INTO region_map VALUES ('SE',13) /* Nyamagabe */;
INSERT INTO region_map VALUES ('TO',18) /* Gatsibo */;
INSERT INTO region_map VALUES ('RO',16) /* Ruhango */;
INSERT INTO region_map VALUES ('AM',26) /* Nyabihu */;
INSERT INTO region_map VALUES ('AC',15) /* Nyaruguru */;
INSERT INTO region_map VALUES ('AP', 4) /* Burera */;
INSERT INTO region_map VALUES ('RR',30) /* Rutsiro */;

-- Configurable thresholds ------------------------------------------------
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('BRL_TO_RWF', 262.70, 'Exchange rate assumption: RWF per 1 BRL (reference rate of 13-Nov-2026, exchangerate.guru)', 1, 10000);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('ACK_DEADLINE_HOURS', 72, 'Rule 2: hours a seller has to acknowledge a complaint', 1, 720);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('RESPONSE_DEADLINE_DAYS', 15, 'Rule 3: days a seller has to formally respond to a complaint', 1, 90);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('SUSPICIOUS_5STAR_THRESHOLD', 10, 'Rule 5: flag when MORE than this many 5-star reviews for one seller in one day', 1, 1000);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('SUSPENSION_VIOLATION_COUNT', 3, 'Rule 8: number of violations that triggers suspension', 1, 50);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('SUSPENSION_WINDOW_DAYS', 90, 'Rule 8: window in days for counting violations', 1, 730);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('SUSPENSION_SCORE_THRESHOLD', 40, 'Rule 8: suspend when Trust Score falls below this value', 0, 100);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('DEFAULT_DELIVERY_DAYS', 5, 'Promised delivery days for new orders (estimated delivery date)', 0, 60);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('REFUND_WINDOW_DAYS', 30, 'Rule 7: days after a late delivery during which a refund can be requested', 1, 365);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('LICENCE_WARNING_DAYS', 30, 'Raise LICENCE_EXPIRING alert this many days before expiry', 1, 365);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('MAX_FAILED_LOGINS', 5, 'Account is deactivated after this many consecutive failed logins', 1, 20);
-- Trust Score weights (docs/05_trust_score.md)
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('TS_W_LATE', 40, 'Trust Score: maximum points lost for late deliveries (x smoothed late rate)', 0, 100);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('TS_W_ACK', 10, 'Trust Score: maximum points lost for missed 72h acknowledgements (x rate)', 0, 100);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('TS_W_RESP', 20, 'Trust Score: maximum points lost for missed 15-day responses (x rate)', 0, 100);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('TS_SMOOTH_K', 5, 'Trust Score: pseudo-observations used to smooth rates for small sellers', 0, 100);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('TS_PEN_SUSP_DAY', 5, 'Trust Score: points lost per flagged suspicious-review day', 0, 100);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('TS_CAP_SUSP', 15, 'Trust Score: cap on suspicious-review penalty', 0, 100);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('TS_PEN_VIOL', 8, 'Trust Score: points lost per open/confirmed violation', 0, 100);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('TS_CAP_VIOL', 40, 'Trust Score: cap on violation penalty', 0, 100);
-- Prediction
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('PRED_MA_WINDOW', 3, 'Moving average window in months', 1, 12);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('PRED_TEST_MONTHS', 6, 'Months held out for walk-forward MAE evaluation', 1, 12);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('PRED_MIN_MONTH_SHARE', 0.10, 'Months whose order count is below this share of the median month are treated as incomplete', 0, 1);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('PRED_WARN_PCT_ABOVE', 20, 'Forecast warning: warn Compliance Officers when the best forecast is more than this % above the median complete month', 0, 500);
-- Simulation of complaint handling for imported historical complaints.
-- Olist has no seller-side complaint handling data, so acknowledgement and
-- response times are SIMULATED deterministically (ORA_HASH) and flagged
-- handling_simulated = 'Y'. A share of sellers is modelled as 'poor handlers'.
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('SIM_POOR_SELLER_PCT', 15, 'Imported complaints only: % of sellers simulated as poor complaint handlers', 0, 100);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('SIM_ACK_LATE_PCT_GOOD', 3, 'Imported complaints only: % acknowledged after 72h by normal sellers', 0, 100);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('SIM_ACK_LATE_PCT_POOR', 35, 'Imported complaints only: % acknowledged after 72h by poor handlers', 0, 100);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('SIM_RESP_LATE_PCT_GOOD', 1, 'Imported complaints only: % responded after 15 days by normal sellers', 0, 100);
INSERT INTO system_config (config_key, config_value, description, min_value, max_value) VALUES
 ('SIM_RESP_LATE_PCT_POOR', 20, 'Imported complaints only: % responded after 15 days by poor handlers', 0, 100);

-- Violation types -------------------------------------------------------
INSERT INTO violation_types VALUES ('RESPONSE_DEADLINE_MISSED','Formal complaint response not given within the legal deadline','HIGH','Law 011/2026 - 15-day complaint response (Rule 3)');
INSERT INTO violation_types VALUES ('FAKE_REVIEWS','Suspicious review pattern confirmed by a compliance officer','HIGH','Law 011/2026 - no fake reviews (Rule 5)');
INSERT INTO violation_types VALUES ('UNLICENSED_SELLING','Selling or advertising without a verified licence','CRITICAL','Law 011/2026 - valid licence (Rule 1)');
INSERT INTO violation_types VALUES ('REPEATED_ACK_FAILURE','Repeated failure to acknowledge complaints within 72 hours, escalated by an officer','MEDIUM','Law 011/2026 - 72-hour acknowledgement (Rule 2)');
INSERT INTO violation_types VALUES ('REFUND_NOT_HONOURED','Eligible refund for a late delivery not honoured','HIGH','Rule 7');
INSERT INTO violation_types VALUES ('MISLEADING_INFORMATION','Misleading product or price information','MEDIUM','Consumer protection - fair information');
INSERT INTO violation_types VALUES ('OTHER','Other violation recorded by an officer','LOW',NULL);

COMMIT;
PROMPT 03_seed_reference_data.sql completed
