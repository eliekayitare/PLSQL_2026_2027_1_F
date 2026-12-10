-- =====================================================================
-- TechWorth | Step 5, part 2: 2 new tables, sample-size columns,
-- and two helper packages.
-- =====================================================================
-- Table 14: ALERTS (created by triggers) -------------------------------
CREATE TABLE alerts (
    alert_id       NUMBER GENERATED ALWAYS AS IDENTITY,
    created_at     TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    alert_type     VARCHAR2(20)  NOT NULL,
    severity       VARCHAR2(10)  NOT NULL,
    message        VARCHAR2(500) NOT NULL,
    related_table  VARCHAR2(30),
    related_id     NUMBER,
    CONSTRAINT pk_alerts       PRIMARY KEY (alert_id),
    CONSTRAINT ck_alert_type   CHECK (alert_type IN ('RANKED','NOT_ENOUGH_DATA','LOW_OFFER')),
    CONSTRAINT ck_alert_sev    CHECK (severity IN ('INFO','WARNING'))
);

-- Table 15: OFFER_CHECKS (a salary offer checked against the market) ----
-- The market columns are filled by the offer-check procedure (later step).
CREATE TABLE offer_checks (
    offer_id          NUMBER GENERATED ALWAYS AS IDENTITY,
    user_id           NUMBER        NOT NULL,
    role_id           NUMBER        NOT NULL,
    country_id        NUMBER        NOT NULL,
    years_experience  NUMBER(4,1)   NOT NULL,
    offer_usd         NUMBER(12,2)  NOT NULL,
    market_median     NUMBER(12,2),
    market_p25        NUMBER(12,2),
    market_p75        NUMBER(12,2),
    sample_size       NUMBER,
    verdict           VARCHAR2(20),
    checked_at        TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT pk_offer_checks   PRIMARY KEY (offer_id),
    CONSTRAINT fk_oc_user        FOREIGN KEY (user_id)    REFERENCES app_users (user_id),
    CONSTRAINT fk_oc_role        FOREIGN KEY (role_id)    REFERENCES job_role (role_id),
    CONSTRAINT fk_oc_country     FOREIGN KEY (country_id) REFERENCES country (country_id),
    CONSTRAINT ck_oc_offer       CHECK (offer_usd > 0),
    CONSTRAINT ck_oc_verdict     CHECK (verdict IN ('BELOW_MARKET','IN_RANGE','ABOVE_MARKET','NOT_ENOUGH_DATA'))
);

-- Sample-size columns: how many respondents back each country and role ---
ALTER TABLE country ADD (
    respondent_count NUMBER DEFAULT 0 NOT NULL,
    rank_status      VARCHAR2(20) DEFAULT 'NOT_ENOUGH_DATA' NOT NULL
);
ALTER TABLE country ADD CONSTRAINT ck_country_rank
    CHECK (rank_status IN ('RANKED','NOT_ENOUGH_DATA'));

ALTER TABLE job_role ADD (
    respondent_count NUMBER DEFAULT 0 NOT NULL,
    rank_status      VARCHAR2(20) DEFAULT 'NOT_ENOUGH_DATA' NOT NULL
);
ALTER TABLE job_role ADD CONSTRAINT ck_role_rank
    CHECK (rank_status IN ('RANKED','NOT_ENOUGH_DATA'));

-- PKG_CALC: ONE place for the band formulas (used by a trigger and reports)
CREATE OR REPLACE PACKAGE pkg_calc AS
    FUNCTION exp_band (p_years IN NUMBER) RETURN VARCHAR2 DETERMINISTIC;
    FUNCTION pay_band (p_pay   IN NUMBER) RETURN VARCHAR2 DETERMINISTIC;
END pkg_calc;
/
CREATE OR REPLACE PACKAGE BODY pkg_calc AS
    FUNCTION exp_band (p_years IN NUMBER) RETURN VARCHAR2 DETERMINISTIC IS
    BEGIN
        RETURN CASE
                 WHEN p_years IS NULL THEN NULL
                 WHEN p_years < 3     THEN '0-2 yrs'
                 WHEN p_years < 6     THEN '3-5 yrs'
                 WHEN p_years < 11    THEN '6-10 yrs'
                 WHEN p_years < 21    THEN '11-20 yrs'
                 ELSE                      '21+ yrs'
               END;
    END exp_band;

    FUNCTION pay_band (p_pay IN NUMBER) RETURN VARCHAR2 DETERMINISTIC IS
    BEGIN
        RETURN CASE
                 WHEN p_pay IS NULL    THEN NULL
                 WHEN p_pay < 40000    THEN 'LOW'
                 WHEN p_pay < 100000   THEN 'MEDIUM'
                 WHEN p_pay < 200000   THEN 'HIGH'
                 ELSE                       'VERY_HIGH'
               END;
    END pay_band;
END pkg_calc;
/

-- PKG_SAMPLE: counts respondents per country / role and flips the status
-- between RANKED and NOT_ENOUGH_DATA when the count crosses the minimum
-- (pkg_rules.c_min_group_size = 30). Called by a trigger.
CREATE OR REPLACE PACKAGE pkg_sample AS
    PROCEDURE adjust_country (p_country_id IN NUMBER, p_delta IN NUMBER);
    PROCEDURE adjust_role    (p_role_id    IN NUMBER, p_delta IN NUMBER);
END pkg_sample;
/
CREATE OR REPLACE PACKAGE BODY pkg_sample AS

    PROCEDURE add_alert (p_type IN VARCHAR2, p_severity IN VARCHAR2, p_msg IN VARCHAR2,
                         p_table IN VARCHAR2, p_id IN NUMBER) IS
    BEGIN
        INSERT INTO alerts (alert_type, severity, message, related_table, related_id)
        VALUES (p_type, p_severity, p_msg, p_table, p_id);
    END add_alert;

    PROCEDURE adjust_country (p_country_id IN NUMBER, p_delta IN NUMBER) IS
        v_count NUMBER;
        v_name  country.country_name%TYPE;
    BEGIN
        UPDATE country
           SET respondent_count = respondent_count + p_delta
         WHERE country_id = p_country_id
        RETURNING respondent_count, country_name INTO v_count, v_name;

        IF p_delta > 0 AND v_count = pkg_rules.c_min_group_size THEN
            UPDATE country SET rank_status = 'RANKED' WHERE country_id = p_country_id;
            add_alert('RANKED', 'INFO',
                      'Country ' || v_name || ' now has ' || v_count || ' respondents and is ranked.',
                      'COUNTRY', p_country_id);
        ELSIF p_delta < 0 AND v_count = pkg_rules.c_min_group_size - 1 THEN
            UPDATE country SET rank_status = 'NOT_ENOUGH_DATA' WHERE country_id = p_country_id;
            add_alert('NOT_ENOUGH_DATA', 'WARNING',
                      'Country ' || v_name || ' dropped to ' || v_count || ' respondents: not enough data.',
                      'COUNTRY', p_country_id);
        END IF;
    END adjust_country;

    PROCEDURE adjust_role (p_role_id IN NUMBER, p_delta IN NUMBER) IS
        v_count NUMBER;
        v_name  job_role.role_name%TYPE;
    BEGIN
        UPDATE job_role
           SET respondent_count = respondent_count + p_delta
         WHERE role_id = p_role_id
        RETURNING respondent_count, role_name INTO v_count, v_name;

        IF p_delta > 0 AND v_count = pkg_rules.c_min_group_size THEN
            UPDATE job_role SET rank_status = 'RANKED' WHERE role_id = p_role_id;
            add_alert('RANKED', 'INFO',
                      'Role ' || v_name || ' now has ' || v_count || ' respondents and is ranked.',
                      'JOB_ROLE', p_role_id);
        ELSIF p_delta < 0 AND v_count = pkg_rules.c_min_group_size - 1 THEN
            UPDATE job_role SET rank_status = 'NOT_ENOUGH_DATA' WHERE role_id = p_role_id;
            add_alert('NOT_ENOUGH_DATA', 'WARNING',
                      'Role ' || v_name || ' dropped to ' || v_count || ' respondents: not enough data.',
                      'JOB_ROLE', p_role_id);
        END IF;
    END adjust_role;
END pkg_sample;
/
