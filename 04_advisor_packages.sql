-- ============================================================================
-- INSY 8311: Database Development with PL/SQL - Final Project
-- Project: Rwanda Farm Rainfall Risk Advisor
-- Author: IRADUKUNDA Diane (20251SEN123) 
-- File: 04_advisor_packages.sql
-- Purpose: Modular PL/SQL packages for Security, Extension Officer Outreach
--          & Farmer Q&A, and Historical Rainfall Analytics (Questions 1-5).
-- ============================================================================

-- ============================================================================
-- PACKAGE 1: PKG_ADVISOR_SECURITY (Enforces Business Rules 1, 2, and 3)
-- ============================================================================
CREATE OR REPLACE PACKAGE pkg_advisor_security IS
    FUNCTION fn_is_user_active(p_user_id IN NUMBER) RETURN BOOLEAN;
    FUNCTION fn_get_user_role(p_user_id IN NUMBER) RETURN VARCHAR2;
    FUNCTION fn_is_officer_assigned(p_officer_id IN NUMBER, p_district_id IN NUMBER) RETURN BOOLEAN;
    FUNCTION fn_can_farmer_view_district(p_user_id IN NUMBER, p_district_id IN NUMBER) RETURN BOOLEAN;
END pkg_advisor_security;
/

CREATE OR REPLACE PACKAGE BODY pkg_advisor_security IS

    FUNCTION fn_is_user_active(p_user_id IN NUMBER) RETURN BOOLEAN IS
        v_active users.is_active%TYPE;
    BEGIN
        SELECT is_active INTO v_active
        FROM users
        WHERE user_id = p_user_id;

        RETURN (v_active = 'Y');
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN FALSE;
    END fn_is_user_active;

    FUNCTION fn_get_user_role(p_user_id IN NUMBER) RETURN VARCHAR2 IS
        v_role roles.role_name%TYPE;
    BEGIN
        SELECT r.role_name INTO v_role
        FROM users u
        JOIN roles r ON u.role_id = r.role_id
        WHERE u.user_id = p_user_id;

        RETURN v_role;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'UNKNOWN';
    END fn_get_user_role;

    FUNCTION fn_is_officer_assigned(p_officer_id IN NUMBER, p_district_id IN NUMBER) RETURN BOOLEAN IS
        v_cnt NUMBER;
    BEGIN
        IF NOT fn_is_user_active(p_officer_id) THEN
            RETURN FALSE;
        END IF;

        IF fn_get_user_role(p_officer_id) != 'EXTENSION_OFFICER' THEN
            RETURN FALSE;
        END IF;

        SELECT COUNT(*) INTO v_cnt
        FROM officer_districts
        WHERE officer_id  = p_officer_id
          AND district_id = p_district_id;

        RETURN (v_cnt > 0);
    END fn_is_officer_assigned;

    FUNCTION fn_can_farmer_view_district(p_user_id IN NUMBER, p_district_id IN NUMBER) RETURN BOOLEAN IS
        v_role    VARCHAR2(30);
        v_dist_id users.district_id%TYPE;
    BEGIN
        IF NOT fn_is_user_active(p_user_id) THEN
            RETURN FALSE;
        END IF;

        v_role := fn_get_user_role(p_user_id);

        IF v_role = 'ADMIN' THEN
            RETURN TRUE;
        ELSIF v_role = 'EXTENSION_OFFICER' THEN
            RETURN fn_is_officer_assigned(p_user_id, p_district_id);
        ELSIF v_role = 'FARMER' THEN
            SELECT district_id INTO v_dist_id
            FROM users
            WHERE user_id = p_user_id;

            RETURN (NVL(v_dist_id, -1) = p_district_id);
        ELSE
            RETURN FALSE;
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN FALSE;
    END fn_can_farmer_view_district;

END pkg_advisor_security;
/

-- ============================================================================
-- PACKAGE 2: PKG_OUTREACH_ADVISOR
-- Bridges the digital divide via Extension Officers (Cooperatives, Meetings,
-- Radio, SMS Broadcast Queue) and supports "Ask Your System" Q&A.
-- ============================================================================
CREATE OR REPLACE PACKAGE pkg_outreach_advisor IS
    PROCEDURE pr_get_officer_alerts(
        p_officer_id IN NUMBER,
        p_limit      IN NUMBER DEFAULT 10
    );

    PROCEDURE pr_publish_advisory(
        p_officer_id        IN NUMBER,
        p_district_id       IN NUMBER,
        p_alert_id          IN NUMBER,
        p_title             IN VARCHAR2,
        p_action            IN VARCHAR2,
        p_channel           IN VARCHAR2 DEFAULT 'COOPERATIVE_MEETING',
        p_farmers_reached   IN NUMBER   DEFAULT 0,
        p_out_advisory_id   OUT NUMBER
    );

    PROCEDURE pr_ask_system(
        p_user_id       IN NUMBER,
        p_district_id   IN NUMBER,
        p_question_text IN VARCHAR2,
        p_answer_out    OUT VARCHAR2
    );
END pkg_outreach_advisor;
/

CREATE OR REPLACE PACKAGE BODY pkg_outreach_advisor IS

    PROCEDURE pr_get_officer_alerts(
        p_officer_id IN NUMBER,
        p_limit      IN NUMBER DEFAULT 10
    ) IS
        v_count NUMBER := 0;
    BEGIN
        IF NOT pkg_advisor_security.fn_is_user_active(p_officer_id) THEN
            RAISE_APPLICATION_ERROR(-20010, 'Inactive or unknown user account.');
        END IF;

        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE('OPEN ALERTS FOR EXTENSION OFFICER ID: ' || p_officer_id);
        DBMS_OUTPUT.PUT_LINE('====================================================================');

        FOR rec IN (
            SELECT a.alert_id, d.district_name, d.district_pcode, a.period_date,
                   a.alert_type, a.severity, a.alert_message
            FROM alerts a
            JOIN districts d ON a.district_id = d.district_id
            JOIN officer_districts od ON d.district_id = od.district_id
            WHERE od.officer_id = p_officer_id
              AND a.status = 'OPEN'
            ORDER BY a.period_date DESC, a.alert_id DESC
        ) LOOP
            v_count := v_count + 1;
            EXIT WHEN v_count > p_limit;

            DBMS_OUTPUT.PUT_LINE(
                'Alert #' || rec.alert_id || ' [' || TO_CHAR(rec.period_date, 'YYYY-MM-DD') || '] ' ||
                rec.district_name || ' (' || rec.district_pcode || ') | ' ||
                rec.alert_type || ' (' || rec.severity || ')'
            );
            DBMS_OUTPUT.PUT_LINE('   -> ' || rec.alert_message);
        END LOOP;

        IF v_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No open alerts found for your assigned districts.');
        END IF;
    END pr_get_officer_alerts;

    PROCEDURE pr_publish_advisory(
        p_officer_id        IN NUMBER,
        p_district_id       IN NUMBER,
        p_alert_id          IN NUMBER,
        p_title             IN VARCHAR2,
        p_action            IN VARCHAR2,
        p_channel           IN VARCHAR2 DEFAULT 'COOPERATIVE_MEETING',
        p_farmers_reached   IN NUMBER   DEFAULT 0,
        p_out_advisory_id   OUT NUMBER
    ) IS
        v_offline_farmers NUMBER;
    BEGIN
        -- Security check (also reinforced by trigger trg_enforce_advisory_security)
        IF NOT pkg_advisor_security.fn_is_officer_assigned(p_officer_id, p_district_id) THEN
            RAISE_APPLICATION_ERROR(-20011, 'Officer ' || p_officer_id || ' is not active or not assigned to district ' || p_district_id);
        END IF;

        SELECT seq_advisory_id.NEXTVAL INTO p_out_advisory_id FROM dual;

        INSERT INTO advisories (
            advisory_id, alert_id, district_id, officer_id,
            advisory_title, recommended_action, dissemination_channel, estimated_farmers_reached
        ) VALUES (
            p_out_advisory_id, p_alert_id, p_district_id, p_officer_id,
            p_title, p_action, p_channel, p_farmers_reached
        );

        -- Check registered non-smartphone farmers in that district
        SELECT COUNT(*) INTO v_offline_farmers
        FROM users u
        JOIN roles r ON u.role_id = r.role_id
        WHERE u.district_id = p_district_id
          AND r.role_name = 'FARMER'
          AND u.has_smartphone = 'N'
          AND u.is_active = 'Y';

        DBMS_OUTPUT.PUT_LINE('Advisory #' || p_out_advisory_id || ' published via ' || p_channel ||
                             ' (Estimated farmers reached: ' || p_farmers_reached ||
                             '; Registered non-smartphone farmers in district: ' || v_offline_farmers || ').');
    END pr_publish_advisory;

    PROCEDURE pr_ask_system(
        p_user_id       IN NUMBER,
        p_district_id   IN NUMBER,
        p_question_text IN VARCHAR2,
        p_answer_out    OUT VARCHAR2
    ) IS
        v_dist_name     districts.district_name%TYPE;
        v_latest_date   DATE;
        v_rfh           NUMBER;
        v_rfh_avg       NUMBER;
        v_rfq           NUMBER;
        v_ndvi          NUMBER;
        v_viq           NUMBER;
        v_open_alerts   NUMBER;
        v_latest_adv    VARCHAR2(400);
    BEGIN
        -- Enforce Rule 1 & Rule 2
        IF NOT pkg_advisor_security.fn_can_farmer_view_district(p_user_id, p_district_id) THEN
            RAISE_APPLICATION_ERROR(-20012, 'Access denied: User ' || p_user_id || ' cannot query district ' || p_district_id);
        END IF;

        SELECT district_name INTO v_dist_name
        FROM districts
        WHERE district_id = p_district_id;

        -- Get latest rainfall period for district
        SELECT period_date, rainfall_mm, long_term_avg_mm, anomaly_pct
        INTO v_latest_date, v_rfh, v_rfh_avg, v_rfq
        FROM (
            SELECT period_date, rainfall_mm, long_term_avg_mm, anomaly_pct
            FROM rainfall_records
            WHERE district_id = p_district_id
            ORDER BY period_date DESC
        )
        WHERE ROWNUM = 1;

        -- Get latest NDVI reading if available
        BEGIN
            SELECT ndvi_value, ndvi_anomaly
            INTO v_ndvi, v_viq
            FROM (
                SELECT ndvi_value, ndvi_anomaly
                FROM vegetation_readings
                WHERE district_id = p_district_id
                ORDER BY period_date DESC
            )
            WHERE ROWNUM = 1;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                v_ndvi := NULL;
                v_viq  := NULL;
        END;

        SELECT COUNT(*) INTO v_open_alerts
        FROM alerts
        WHERE district_id = p_district_id
          AND status = 'OPEN';

        -- Get most recent extension officer advisory
        BEGIN
            SELECT advisory_title || ' (' || dissemination_channel || ')'
            INTO v_latest_adv
            FROM (
                SELECT advisory_title, dissemination_channel
                FROM advisories
                WHERE district_id = p_district_id
                ORDER BY published_at DESC
            )
            WHERE ROWNUM = 1;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                v_latest_adv := 'None issued yet';
        END;

        p_answer_out :=
            v_dist_name || ' District Status (Latest dekad ' || TO_CHAR(v_latest_date, 'YYYY-MM-DD') || '): ' ||
            'Rainfall = ' || ROUND(v_rfh, 1) || ' mm (Normal: ' || ROUND(v_rfh_avg, 1) || ' mm, Anomaly: ' || ROUND(v_rfq, 1) || '%). ' ||
            CASE WHEN v_ndvi IS NOT NULL
                 THEN 'Vegetation NDVI = ' || ROUND(v_ndvi, 3) || ' (' || ROUND(v_viq, 1) || '% of normal). '
                 ELSE ''
            END ||
            'Open Risk Alerts: ' || v_open_alerts || '. Latest Officer Advisory: ' || v_latest_adv || '.';

        INSERT INTO farmer_questions (
            question_id, user_id, district_id, question_text, system_answer
        ) VALUES (
            seq_question_id.NEXTVAL, p_user_id, p_district_id, p_question_text, p_answer_out
        );

        DBMS_OUTPUT.PUT_LINE('Q: ' || p_question_text);
        DBMS_OUTPUT.PUT_LINE('A: ' || p_answer_out);
    END pr_ask_system;

END pkg_outreach_advisor;
/

-- ============================================================================
-- PACKAGE 3: PKG_RAINFALL_ANALYTICS
-- Answers all 5 analytical questions from the approved proposal.
-- ============================================================================
CREATE OR REPLACE PACKAGE pkg_rainfall_analytics IS
    -- Q1: Which districts had the most drought-alert periods in the last 10 years?
    PROCEDURE pr_top_drought_districts_10yr(p_top_n IN NUMBER DEFAULT 10);

    -- Q2: Which months are driest and wettest in each province?
    PROCEDURE pr_province_wet_dry_months;

    -- Q3: Has the start of the main rainy season shifted over the past decades?
    PROCEDURE pr_rainy_season_onset_shift;

    -- Q4: Which districts have the most flood-risk alerts in the latest season?
    PROCEDURE pr_latest_season_flood_hotspots(p_top_n IN NUMBER DEFAULT 10);

    -- Q5: What is the expected rainfall for a district next period, and its risk level?
    --     Compares Method 1 (10-Year Dekadal Moving Avg) vs Method 2 (Long-Term Dekadal Median)
    PROCEDURE pr_predict_next_period(p_district_id IN NUMBER);
END pkg_rainfall_analytics;
/

CREATE OR REPLACE PACKAGE BODY pkg_rainfall_analytics IS

    -- Q1: Top drought-affected districts over the last 10 years
    PROCEDURE pr_top_drought_districts_10yr(p_top_n IN NUMBER DEFAULT 10) IS
        v_max_year NUMBER;
        v_rank     NUMBER := 0;
    BEGIN
        SELECT MAX(EXTRACT(YEAR FROM period_date)) INTO v_max_year FROM alerts;

        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE('Q1: TOP DISTRICTS BY DROUGHT ALERTS (' || (v_max_year - 9) || ' - ' || v_max_year || ')');
        DBMS_OUTPUT.PUT_LINE('====================================================================');

        FOR rec IN (
            SELECT d.district_name, d.province_name,
                   COUNT(*) AS drought_alert_periods,
                   ROUND(AVG(a.trigger_metric), 1) AS avg_anomaly_pct
            FROM alerts a
            JOIN districts d ON a.district_id = d.district_id
            WHERE a.alert_type = 'DROUGHT'
              AND EXTRACT(YEAR FROM a.period_date) >= (v_max_year - 9)
            GROUP BY d.district_name, d.province_name
            ORDER BY drought_alert_periods DESC, d.district_name
        ) LOOP
            v_rank := v_rank + 1;
            EXIT WHEN v_rank > p_top_n;

            DBMS_OUTPUT.PUT_LINE(
                LPAD(v_rank, 2) || '. ' || RPAD(rec.district_name, 14) ||
                ' (' || RPAD(rec.province_name, 11) || ') -> ' ||
                LPAD(rec.drought_alert_periods, 3) || ' drought periods | Avg Anomaly: ' ||
                rec.avg_anomaly_pct || '%'
            );
        END LOOP;
    END pr_top_drought_districts_10yr;

    -- Q2: Driest and wettest months in each province
    PROCEDURE pr_province_wet_dry_months IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE('Q2: DRIEST AND WETTEST MONTHS BY PROVINCE (1981 - 2026)');
        DBMS_OUTPUT.PUT_LINE('====================================================================');

        FOR rec IN (
            WITH monthly_prov AS (
                SELECT d.province_name,
                       r.record_month,
                       TO_CHAR(TO_DATE(r.record_month, 'MM'), 'Month') AS month_name,
                       ROUND(AVG(r.rainfall_mm) * 3, 1) AS avg_monthly_mm
                FROM rainfall_records r
                JOIN districts d ON r.district_id = d.district_id
                GROUP BY d.province_name, r.record_month
            ),
            ranked AS (
                SELECT province_name, TRIM(month_name) AS month_name, avg_monthly_mm,
                       RANK() OVER (PARTITION BY province_name ORDER BY avg_monthly_mm ASC) AS dry_rnk,
                       RANK() OVER (PARTITION BY province_name ORDER BY avg_monthly_mm DESC) AS wet_rnk
                FROM monthly_prov
            )
            SELECT province_name,
                   MAX(CASE WHEN dry_rnk = 1 THEN month_name || ' (' || avg_monthly_mm || ' mm)' END) AS driest_month,
                   MAX(CASE WHEN wet_rnk = 1 THEN month_name || ' (' || avg_monthly_mm || ' mm)' END) AS wettest_month
            FROM ranked
            GROUP BY province_name
            ORDER BY province_name
        ) LOOP
            DBMS_OUTPUT.PUT_LINE(
                RPAD(rec.province_name, 13) || ' | Driest: ' || RPAD(rec.driest_month, 22) ||
                ' | Wettest: ' || rec.wettest_month
            );
        END LOOP;
    END pr_province_wet_dry_months;

    -- Q3: Rainy season onset shift across decades (Season B: Feb-May onset >= 35 mm/dekad)
    PROCEDURE pr_rainy_season_onset_shift IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE('Q3: SEASON B ONSET SHIFT ACROSS DECADES (First Dekad >= 35 mm, Feb-Apr)');
        DBMS_OUTPUT.PUT_LINE('====================================================================');

        FOR rec IN (
            WITH yearly_onset AS (
                SELECT FLOOR(record_year / 10) * 10 AS decade_start,
                       record_year,
                       district_id,
                       MIN(dekad_of_year) AS onset_dekad
                FROM rainfall_records
                WHERE record_month BETWEEN 2 AND 4
                  AND rainfall_mm >= 35
                  AND record_year BETWEEN 1981 AND 2025
                GROUP BY FLOOR(record_year / 10) * 10, record_year, district_id
            )
            SELECT decade_start || 's' AS decade_label,
                   ROUND(AVG(onset_dekad), 2) AS avg_onset_dekad,
                   ROUND(MEDIAN(onset_dekad), 1) AS median_onset_dekad,
                   COUNT(*) AS district_years
            FROM yearly_onset
            GROUP BY decade_start
            ORDER BY decade_start
        ) LOOP
            DBMS_OUTPUT.PUT_LINE(
                'Decade: ' || RPAD(rec.decade_label, 7) ||
                ' | Avg Onset Dekad of Year: ' || LPAD(TO_CHAR(rec.avg_onset_dekad, '90.00'), 6) ||
                ' | Median Dekad: ' || LPAD(TO_CHAR(rec.median_onset_dekad, '90.0'), 5) ||
                ' (Sample: ' || rec.district_years || ' district-years)'
            );
        END LOOP;
    END pr_rainy_season_onset_shift;

    -- Q4: Flood-risk hotspots in the latest 12 months / latest season
    PROCEDURE pr_latest_season_flood_hotspots(p_top_n IN NUMBER DEFAULT 10) IS
        v_max_date DATE;
        v_rank     NUMBER := 0;
    BEGIN
        SELECT MAX(period_date) INTO v_max_date FROM rainfall_records;

        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE('Q4: FLOOD-RISK HOTSPOTS IN LATEST SEASON (Last 12 Months up to ' || TO_CHAR(v_max_date, 'YYYY-MM-DD') || ')');
        DBMS_OUTPUT.PUT_LINE('====================================================================');

        FOR rec IN (
            SELECT d.district_name, d.province_name,
                   COUNT(*) AS flood_alerts,
                   ROUND(MAX(a.trigger_metric), 1) AS peak_dekad_mm
            FROM alerts a
            JOIN districts d ON a.district_id = d.district_id
            WHERE a.alert_type = 'FLOOD_RISK'
              AND a.period_date >= ADD_MONTHS(v_max_date, -12)
            GROUP BY d.district_name, d.province_name
            ORDER BY flood_alerts DESC, peak_dekad_mm DESC
        ) LOOP
            v_rank := v_rank + 1;
            EXIT WHEN v_rank > p_top_n;

            DBMS_OUTPUT.PUT_LINE(
                LPAD(v_rank, 2) || '. ' || RPAD(rec.district_name, 14) ||
                ' (' || RPAD(rec.province_name, 11) || ') -> ' ||
                LPAD(rec.flood_alerts, 2) || ' flood alerts | Peak 10-day Rain: ' ||
                rec.peak_dekad_mm || ' mm'
            );
        END LOOP;

        IF v_rank = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No flood-risk alerts recorded in the latest 12-month window.');
        END IF;
    END pr_latest_season_flood_hotspots;

    -- Q5: Next-period expected rainfall comparing two statistical methods
    PROCEDURE pr_predict_next_period(p_district_id IN NUMBER) IS
        v_dist_name     districts.district_name%TYPE;
        v_last_date     DATE;
        v_last_dekad    NUMBER;
        v_next_dekad    NUMBER;
        v_method1_avg   NUMBER; -- Method 1: 10-Year Recent Dekadal Moving Average
        v_method2_med   NUMBER; -- Method 2: Full-History (45-Yr) Dekadal Median
        v_lta_normal    NUMBER;
        v_drought_pct   NUMBER;
        v_heavy_mm      NUMBER;
        v_blended_est   NUMBER;
        v_risk_label    VARCHAR2(40);
    BEGIN
        SELECT district_name INTO v_dist_name
        FROM districts
        WHERE district_id = p_district_id;

        SELECT MAX(period_date) INTO v_last_date
        FROM rainfall_records
        WHERE district_id = p_district_id;

        SELECT dekad_of_year INTO v_last_dekad
        FROM rainfall_records
        WHERE district_id = p_district_id
          AND period_date = v_last_date;

        v_next_dekad := CASE WHEN v_last_dekad = 36 THEN 1 ELSE v_last_dekad + 1 END;

        -- Method 1: 10-Year Recent Moving Average for v_next_dekad
        SELECT ROUND(AVG(rainfall_mm), 2) INTO v_method1_avg
        FROM (
            SELECT rainfall_mm
            FROM rainfall_records
            WHERE district_id = p_district_id
              AND dekad_of_year = v_next_dekad
            ORDER BY record_year DESC
        )
        WHERE ROWNUM <= 10;

        -- Method 2: Long-Term Historical Median for v_next_dekad
        SELECT ROUND(MEDIAN(rainfall_mm), 2), ROUND(AVG(long_term_avg_mm), 2)
        INTO v_method2_med, v_lta_normal
        FROM rainfall_records
        WHERE district_id = p_district_id
          AND dekad_of_year = v_next_dekad;

        SELECT drought_anomaly_pct, heavy_rain_mm
        INTO v_drought_pct, v_heavy_mm
        FROM thresholds
        WHERE parameter_name = 'NATIONAL_DEFAULT_THRESHOLDS';

        v_blended_est := ROUND((v_method1_avg + v_method2_med) / 2, 2);

        IF v_blended_est >= v_heavy_mm THEN
            v_risk_label := 'HIGH FLOOD RISK (Heavy Rain Expected)';
        ELSIF v_lta_normal > 0 AND (v_blended_est / v_lta_normal) * 100 <= v_drought_pct THEN
            v_risk_label := 'ELEVATED DRYNESS RISK';
        ELSE
            v_risk_label := 'NORMAL / LOW ANOMALY RISK';
        END IF;

        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE('Q5: NEXT-PERIOD EXPECTED RAINFALL FOR ' || UPPER(v_dist_name) || ' (Dekad #' || v_next_dekad || ')');
        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE('Method 1 (10-Year Dekadal Moving Avg): ' || v_method1_avg || ' mm');
        DBMS_OUTPUT.PUT_LINE('Method 2 (45-Year Dekadal Median):     ' || v_method2_med || ' mm');
        DBMS_OUTPUT.PUT_LINE('Historical Dekad Normal (LTA):         ' || v_lta_normal || ' mm');
        DBMS_OUTPUT.PUT_LINE('Blended Baseline Estimate:             ' || v_blended_est || ' mm');
        DBMS_OUTPUT.PUT_LINE('Rule-Based Risk Classification:        ' || v_risk_label);
        DBMS_OUTPUT.PUT_LINE('Note: Historical baseline decision-support; pair with Meteo Rwanda daily forecasts.');
    END pr_predict_next_period;

END pkg_rainfall_analytics;
/