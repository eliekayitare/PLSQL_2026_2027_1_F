-- TechWorth | test every trigger.

SET SERVEROUTPUT ON

-- 0) After the reload, check the sample-size trigger worked
SELECT COUNT(*) AS respondents FROM respondent;                         -- 23134
SELECT rank_status, COUNT(*) AS countries FROM country  GROUP BY rank_status;  -- RANKED 66
SELECT rank_status, COUNT(*) AS roles     FROM job_role GROUP BY rank_status;  -- RANKED 32
SELECT alert_type, COUNT(*) AS n FROM alerts GROUP BY alert_type;       -- RANKED 98
SELECT exp_band, pay_band, COUNT(*) AS n FROM respondent
 GROUP BY exp_band, pay_band ORDER BY 1, 2 FETCH FIRST 8 ROWS ONLY;     -- bands are filled
SELECT country_name, respondent_count, rank_status FROM country
 WHERE country_name IN ('Rwanda','Kenya');                              -- Rwanda 8 NOT_ENOUGH_DATA | Kenya 56 RANKED

-- 1) PROTECT THE DATA: no login -> blocked
INSERT INTO respondent (source_response_id, survey_year, country_id, role_id, yearly_pay_usd)
SELECT 999999, 2025, c.country_id, r.role_id, 65000
  FROM country c, job_role r WHERE c.country_name = 'Rwanda' AND r.role_name = 'Developer, back-end';
-- Expected: ORA-20030: Only ADMIN can change data. Current role: not logged in.

-- 2) PROTECT THE DATA: a JOB_SEEKER logs in, still blocked
DECLARE v_id NUMBER;
BEGIN
    SELECT user_id INTO v_id FROM app_users WHERE username = 'aline_seeker';
    pkg_access.check_access(v_id, 'VIEW_STATS');
END;
/
UPDATE respondent SET yearly_pay_usd = 70000 WHERE ROWNUM = 1;
-- Expected: ORA-20030: Only ADMIN can change data. Current role: JOB_SEEKER.

-- 3) Log in as ADMIN for the rest of the tests
DECLARE v_id NUMBER;
BEGIN
    SELECT user_id INTO v_id FROM app_users WHERE username = 'admin_user';
    pkg_access.check_access(v_id, 'CHANGE_DATA');
END;
/

-- 4) BLOCK BAD PAY (R1)
INSERT INTO respondent (source_response_id, survey_year, country_id, role_id, years_experience, yearly_pay_usd)
SELECT 999999, 2025, c.country_id, r.role_id, 8, 50
  FROM country c, job_role r WHERE c.country_name = 'Rwanda' AND r.role_name = 'Developer, back-end';
-- Expected: ORA-20001: R1: yearly pay must be between 1000 and 1000000 USD. Got 50.

-- 5) BLOCK BAD EXPERIENCE (R2)
INSERT INTO respondent (source_response_id, survey_year, country_id, role_id, years_experience, yearly_pay_usd)
SELECT 999999, 2025, c.country_id, r.role_id, 70, 65000
  FROM country c, job_role r WHERE c.country_name = 'Rwanda' AND r.role_name = 'Developer, back-end';
-- Expected: ORA-20002: R2: work experience cannot be more than 50 years. Got 70.

-- 6) A GOOD ROW: bands are filled automatically, then change and delete it (history)
INSERT INTO respondent (source_response_id, survey_year, country_id, role_id, years_experience, yearly_pay_usd)
SELECT 999999, 2025, c.country_id, r.role_id, 8, 65000
  FROM country c, job_role r WHERE c.country_name = 'Rwanda' AND r.role_name = 'Developer, back-end';

SELECT source_response_id, years_experience, exp_band, yearly_pay_usd, pay_band
  FROM respondent WHERE source_response_id = 999999;     -- 6-10 yrs | MEDIUM

UPDATE respondent SET yearly_pay_usd = 120000 WHERE source_response_id = 999999;
SELECT pay_band FROM respondent WHERE source_response_id = 999999;   -- HIGH (band updated by the trigger)

DELETE FROM respondent WHERE source_response_id = 999999;
COMMIT;

-- 7) HISTORY: who did what, with old and new values
SELECT changed_by, action, table_name, old_value, new_value
  FROM audit_log
 WHERE table_name = 'RESPONDENT' AND action IN ('INSERT','UPDATE','DELETE')
 ORDER BY audit_id;
-- Expected: 3 rows by admin_user: INSERT, UPDATE (pay 65000 -> 120000), DELETE

-- 8) LOW-OFFER WARNING: offer 20,000 against a market 25th percentile of 50,000
INSERT INTO offer_checks (user_id, role_id, country_id, years_experience, offer_usd,
                          market_median, market_p25, market_p75, sample_size, verdict)
SELECT u.user_id, r.role_id, c.country_id, 5, 20000, 80000, 50000, 110000, 120, 'BELOW_MARKET'
  FROM app_users u, job_role r, country c
 WHERE u.username = 'celestin_employer'
   AND r.role_name = 'Developer, back-end' AND c.country_name = 'Kenya';
COMMIT;
SELECT alert_type, severity, message FROM alerts WHERE alert_type = 'LOW_OFFER';
-- Expected: 1 LOW_OFFER warning

-- 9) HISTORY OF A DECISION: deactivate a user (audit trigger on app_users)
UPDATE app_users SET status = 'INACTIVE' WHERE username = 'celestin_employer';
UPDATE app_users SET status = 'ACTIVE'   WHERE username = 'celestin_employer';
COMMIT;
SELECT changed_by, action, old_value, new_value FROM audit_log WHERE table_name = 'APP_USERS' ORDER BY audit_id;
