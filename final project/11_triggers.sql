-- =====================================================================
-- TechWorth | Step 5 + 6: automatic actions (triggers) and history
-- =====================================================================

-- ---- TRIGGER 1: Block bad pay and bad experience (rules R1, R2) -------
CREATE OR REPLACE TRIGGER trg_resp_block_bad_data
BEFORE INSERT OR UPDATE OF yearly_pay_usd, years_experience ON respondent
FOR EACH ROW
BEGIN
    IF :NEW.yearly_pay_usd < pkg_rules.c_min_pay_usd
       OR :NEW.yearly_pay_usd > pkg_rules.c_max_pay_usd THEN
        RAISE_APPLICATION_ERROR(-20001,
            'R1: yearly pay must be between ' || pkg_rules.c_min_pay_usd || ' and ' ||
            pkg_rules.c_max_pay_usd || ' USD. Got ' || :NEW.yearly_pay_usd || '.');
    END IF;
    IF :NEW.years_experience > pkg_rules.c_max_experience THEN
        RAISE_APPLICATION_ERROR(-20002,
            'R2: work experience cannot be more than ' || pkg_rules.c_max_experience ||
            ' years. Got ' || :NEW.years_experience || '.');
    END IF;
END;
/

-- ---- TRIGGER 2: Fill the calculated bands -----------------------------
CREATE OR REPLACE TRIGGER trg_resp_fill_bands
BEFORE INSERT OR UPDATE OF yearly_pay_usd, years_experience ON respondent
FOR EACH ROW
BEGIN
    :NEW.exp_band := pkg_calc.exp_band(:NEW.years_experience);
    :NEW.pay_band := pkg_calc.pay_band(:NEW.yearly_pay_usd);
END;
/

-- ---- TRIGGER 3: Sample-size status and alert (rule R3, minimum 30) ----
CREATE OR REPLACE TRIGGER trg_resp_sample_size
AFTER INSERT OR DELETE OR UPDATE OF country_id, role_id ON respondent
FOR EACH ROW
BEGIN
    IF INSERTING THEN
        pkg_sample.adjust_country(:NEW.country_id,  1);
        pkg_sample.adjust_role   (:NEW.role_id,     1);
    ELSIF DELETING THEN
        pkg_sample.adjust_country(:OLD.country_id, -1);
        pkg_sample.adjust_role   (:OLD.role_id,    -1);
    ELSE   -- UPDATING: a respondent moved to another country or role
        IF :OLD.country_id <> :NEW.country_id THEN
            pkg_sample.adjust_country(:OLD.country_id, -1);
            pkg_sample.adjust_country(:NEW.country_id,  1);
        END IF;
        IF :OLD.role_id <> :NEW.role_id THEN
            pkg_sample.adjust_role(:OLD.role_id, -1);
            pkg_sample.adjust_role(:NEW.role_id,  1);
        END IF;
    END IF;
END;
/

-- ---- TRIGGER 4: Protect the data (only ADMIN may change data tables) --
-- One short trigger per data table. Each calls the same check.
CREATE OR REPLACE TRIGGER trg_protect_respondent
BEFORE INSERT OR UPDATE OR DELETE ON respondent
BEGIN pkg_access.require_admin; END;
/
CREATE OR REPLACE TRIGGER trg_protect_respondent_skill
BEFORE INSERT OR UPDATE OR DELETE ON respondent_skill
BEGIN pkg_access.require_admin; END;
/
CREATE OR REPLACE TRIGGER trg_protect_skill
BEFORE INSERT OR UPDATE OR DELETE ON skill
BEGIN pkg_access.require_admin; END;
/
CREATE OR REPLACE TRIGGER trg_protect_country
BEFORE INSERT OR UPDATE OR DELETE ON country
BEGIN pkg_access.require_admin; END;
/
CREATE OR REPLACE TRIGGER trg_protect_job_role
BEFORE INSERT OR UPDATE OR DELETE ON job_role
BEGIN pkg_access.require_admin; END;
/
CREATE OR REPLACE TRIGGER trg_protect_education
BEFORE INSERT OR UPDATE OR DELETE ON education_level
BEGIN pkg_access.require_admin; END;
/

-- ---- TRIGGER 5: Low-offer warning -------------------------------------
-- Fires only when an offer is below the 25th percentile of the market.
CREATE OR REPLACE TRIGGER trg_offer_low_warning
AFTER INSERT ON offer_checks
FOR EACH ROW
WHEN (NEW.market_p25 IS NOT NULL AND NEW.offer_usd < NEW.market_p25)
BEGIN
    INSERT INTO alerts (alert_type, severity, message, related_table, related_id)
    VALUES ('LOW_OFFER', 'WARNING',
            'Offer of ' || :NEW.offer_usd || ' USD is below the market 25th percentile (' ||
            :NEW.market_p25 || ' USD).',
            'OFFER_CHECKS', :NEW.offer_id);
END;
/

-- ---- HISTORY: audit triggers (who, what, when, old and new values) ----
-- A bulk load is audited ONCE per run by the load package, so these row
-- triggers skip rows while the action is RUN_LOAD.
CREATE OR REPLACE TRIGGER trg_audit_respondent
AFTER INSERT OR UPDATE OR DELETE ON respondent
FOR EACH ROW
DECLARE
    v_action VARCHAR2(10);
    v_old    VARCHAR2(4000);
    v_new    VARCHAR2(4000);
    v_id     NUMBER;
BEGIN
    IF pkg_access.current_action = 'RUN_LOAD' THEN
        RETURN;
    END IF;

    IF INSERTING THEN
        v_action := 'INSERT';
        v_id     := :NEW.respondent_id;
    ELSIF UPDATING THEN
        v_action := 'UPDATE';
        v_id     := :NEW.respondent_id;
    ELSE
        v_action := 'DELETE';
        v_id     := :OLD.respondent_id;
    END IF;

    IF NOT INSERTING THEN
        v_old := 'country_id=' || :OLD.country_id || '; role_id=' || :OLD.role_id ||
                 '; years=' || :OLD.years_experience || '; pay=' || :OLD.yearly_pay_usd;
    END IF;
    IF NOT DELETING THEN
        v_new := 'country_id=' || :NEW.country_id || '; role_id=' || :NEW.role_id ||
                 '; years=' || :NEW.years_experience || '; pay=' || :NEW.yearly_pay_usd;
    END IF;

    INSERT INTO audit_log (changed_by, action, table_name, record_id, old_value, new_value)
    VALUES (pkg_access.current_username, v_action, 'RESPONDENT', TO_CHAR(v_id), v_old, v_new);
END;
/

CREATE OR REPLACE TRIGGER trg_audit_app_users
AFTER INSERT OR UPDATE OR DELETE ON app_users
FOR EACH ROW
DECLARE
    v_action VARCHAR2(10);
    v_old    VARCHAR2(4000);
    v_new    VARCHAR2(4000);
    v_id     NUMBER;
BEGIN
    IF INSERTING THEN
        v_action := 'INSERT';  v_id := :NEW.user_id;
    ELSIF UPDATING THEN
        v_action := 'UPDATE';  v_id := :NEW.user_id;
    ELSE
        v_action := 'DELETE';  v_id := :OLD.user_id;
    END IF;

    IF NOT INSERTING THEN
        v_old := 'username=' || :OLD.username || '; role_id=' || :OLD.role_id || '; status=' || :OLD.status;
    END IF;
    IF NOT DELETING THEN
        v_new := 'username=' || :NEW.username || '; role_id=' || :NEW.role_id || '; status=' || :NEW.status;
    END IF;

    INSERT INTO audit_log (changed_by, action, table_name, record_id, old_value, new_value)
    VALUES (pkg_access.current_username, v_action, 'APP_USERS', TO_CHAR(v_id), v_old, v_new);
END;
/

-- List the triggers (expect 12, all ENABLED, none INVALID):
-- SELECT trigger_name, status FROM user_triggers ORDER BY trigger_name;
