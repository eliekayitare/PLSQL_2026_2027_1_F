-- =====================================================
-- FILE   : 07_carbonwatch_package.sql
-- Project: CarbonWatch RW (INSY 8311 Final Project)
-- Author : Nurssah Ufitinema | ID: 29584
-- Purpose: Main PL/SQL API package PKG_CARBONWATCH used by
--          Streamlit (Option A) and SQL Developer.
--          Every procedure checks user status & role via PKG_SECURITY.
-- Run as : LECTURER (after 06_triggers.sql)
-- =====================================================

SET DEFINE OFF;

CREATE OR REPLACE PACKAGE pkg_carbonwatch AS

    -- Citizen / Read actions (requires ACTIVE account with CITIZEN, ANALYST, or ADMIN)
    PROCEDURE get_user_profile(
        p_username  IN  VARCHAR2,
        p_user_id   OUT NUMBER,
        p_full_name OUT VARCHAR2,
        p_role_name OUT VARCHAR2,
        p_status    OUT VARCHAR2
    );

    PROCEDURE get_east_africa_summary(
        p_username IN  VARCHAR2,
        p_cur      OUT SYS_REFCURSOR
    );

    PROCEDURE get_country_trend(
        p_username IN  VARCHAR2,
        p_iso_code IN  VARCHAR2,
        p_cur      OUT SYS_REFCURSOR
    );

    PROCEDURE get_alerts(
        p_username         IN  VARCHAR2,
        p_east_africa_only IN  CHAR DEFAULT 'Y',
        p_cur              OUT SYS_REFCURSOR
    );

    PROCEDURE get_predictions(
        p_username IN  VARCHAR2,
        p_cur      OUT SYS_REFCURSOR
    );

    PROCEDURE print_citizen_dashboard(p_username IN VARCHAR2);

    -- Analyst actions (requires ACTIVE account with ANALYST role)
    PROCEDURE run_cleaning_load(
        p_username         IN  VARCHAR2,
        p_loaded_countries OUT NUMBER,
        p_loaded_regions   OUT NUMBER,
        p_rejected_count   OUT NUMBER,
        p_outliers_flagged OUT NUMBER,
        p_alerts_created   OUT NUMBER
    );

    PROCEDURE add_emission(
        p_username       IN VARCHAR2,
        p_iso_code       IN VARCHAR2,
        p_data_year      IN NUMBER,
        p_co2            IN NUMBER,
        p_co2_per_capita IN NUMBER DEFAULT NULL,
        p_population     IN NUMBER DEFAULT NULL,
        p_gdp            IN NUMBER DEFAULT NULL,
        p_oil_co2        IN NUMBER DEFAULT NULL,
        p_gas_co2        IN NUMBER DEFAULT NULL,
        p_cement_co2     IN NUMBER DEFAULT NULL,
        p_methane        IN NUMBER DEFAULT NULL,
        p_total_ghg      IN NUMBER DEFAULT NULL
    );

    PROCEDURE update_emission(
        p_username       IN VARCHAR2,
        p_iso_code       IN VARCHAR2,
        p_data_year      IN NUMBER,
        p_co2            IN NUMBER,
        p_co2_per_capita IN NUMBER DEFAULT NULL,
        p_oil_co2        IN NUMBER DEFAULT NULL,
        p_gas_co2        IN NUMBER DEFAULT NULL,
        p_cement_co2     IN NUMBER DEFAULT NULL
    );

    PROCEDURE review_outlier(
        p_username IN VARCHAR2,
        p_flag_id  IN NUMBER,
        p_decision IN VARCHAR2,
        p_note     IN VARCHAR2 DEFAULT NULL
    );

    PROCEDURE run_predictions(
        p_username    IN VARCHAR2,
        p_target_year IN NUMBER DEFAULT NULL
    );

    -- Admin actions (requires ACTIVE account with ADMIN role)
    PROCEDURE create_app_user(
        p_admin_username IN VARCHAR2,
        p_new_username   IN VARCHAR2,
        p_full_name      IN VARCHAR2,
        p_role_name      IN VARCHAR2
    );

    PROCEDURE change_user_role(
        p_admin_username  IN VARCHAR2,
        p_target_username IN VARCHAR2,
        p_new_role_name   IN VARCHAR2
    );

    PROCEDURE set_user_status(
        p_admin_username  IN VARCHAR2,
        p_target_username IN VARCHAR2,
        p_new_status      IN VARCHAR2
    );

    PROCEDURE update_setting(
        p_admin_username IN VARCHAR2,
        p_setting_name   IN VARCHAR2,
        p_new_value      IN NUMBER
    );

    PROCEDURE get_audit_log(
        p_admin_username IN  VARCHAR2,
        p_limit          IN  NUMBER DEFAULT 100,
        p_cur            OUT SYS_REFCURSOR
    );

END pkg_carbonwatch;
/

CREATE OR REPLACE PACKAGE BODY pkg_carbonwatch AS

    -- Helper function to forecast CO2 per capita for one country and target year
    FUNCTION fn_predict_linear(
        p_iso_code    IN VARCHAR2,
        p_cutoff_year IN NUMBER,
        p_target_year IN NUMBER
    ) RETURN NUMBER IS
        v_slope     NUMBER;
        v_intercept NUMBER;
        v_pred      NUMBER;
    BEGIN
        SELECT REGR_SLOPE(co2_per_capita, data_year),
               REGR_INTERCEPT(co2_per_capita, data_year)
        INTO v_slope, v_intercept
        FROM (
            SELECT data_year, co2_per_capita
            FROM country_yearly_data
            WHERE iso_code = p_iso_code
              AND data_year <= p_cutoff_year
              AND data_status = 'VALID'
              AND co2_per_capita IS NOT NULL
            ORDER BY data_year DESC
            FETCH FIRST 15 ROWS ONLY
        );

        IF v_slope IS NULL OR v_intercept IS NULL THEN
            RETURN NULL;
        END IF;

        v_pred := v_intercept + v_slope * p_target_year;
        RETURN GREATEST(0, ROUND(v_pred, 6));
    END fn_predict_linear;

    FUNCTION fn_predict_avg_growth(
        p_iso_code    IN VARCHAR2,
        p_cutoff_year IN NUMBER,
        p_target_year IN NUMBER
    ) RETURN NUMBER IS
        v_avg_growth NUMBER := 0;
        v_last_pc    NUMBER := 0;
        v_last_yr    NUMBER := 0;
        v_steps      NUMBER := 1;
        v_pred       NUMBER;
    BEGIN
        SELECT co2_per_capita, data_year
        INTO v_last_pc, v_last_yr
        FROM (
            SELECT co2_per_capita, data_year
            FROM country_yearly_data
            WHERE iso_code = p_iso_code
              AND data_year <= p_cutoff_year
              AND data_status = 'VALID'
              AND co2_per_capita IS NOT NULL
            ORDER BY data_year DESC
        )
        WHERE ROWNUM = 1;

        SELECT NVL(AVG((co2_per_capita - prev_pc) / prev_pc), 0)
        INTO v_avg_growth
        FROM (
            SELECT data_year,
                   co2_per_capita,
                   LAG(co2_per_capita) OVER (ORDER BY data_year) AS prev_pc
            FROM (
                SELECT data_year, co2_per_capita
                FROM country_yearly_data
                WHERE iso_code = p_iso_code
                  AND data_year <= p_cutoff_year
                  AND data_status = 'VALID'
                  AND co2_per_capita IS NOT NULL
                ORDER BY data_year DESC
                FETCH FIRST 15 ROWS ONLY
            )
        )
        WHERE prev_pc IS NOT NULL AND prev_pc > 0;

        v_steps := GREATEST(1, p_target_year - v_last_yr);
        v_pred  := v_last_pc * POWER(1 + v_avg_growth, v_steps);
        RETURN GREATEST(0, ROUND(v_pred, 6));
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END fn_predict_avg_growth;

    -- -------------------------------------------------
    -- Citizen / Read Procedures
    -- -------------------------------------------------
    PROCEDURE get_user_profile(
        p_username  IN  VARCHAR2,
        p_user_id   OUT NUMBER,
        p_full_name OUT VARCHAR2,
        p_role_name OUT VARCHAR2,
        p_status    OUT VARCHAR2
    ) IS
        v_uid NUMBER;
    BEGIN
        pkg_security.validate_user_access(p_username, 'CITIZEN,ANALYST,ADMIN', v_uid);

        SELECT u.user_id, u.full_name, r.role_name, u.account_status
        INTO p_user_id, p_full_name, p_role_name, p_status
        FROM app_users u
        JOIN roles r ON r.role_id = u.role_id
        WHERE u.user_id = v_uid;
    END get_user_profile;

    PROCEDURE get_east_africa_summary(
        p_username IN  VARCHAR2,
        p_cur      OUT SYS_REFCURSOR
    ) IS
        v_uid NUMBER;
    BEGIN
        pkg_security.validate_user_access(p_username, 'CITIZEN,ANALYST,ADMIN', v_uid);

        OPEN p_cur FOR
            SELECT c.iso_code, c.country_name, d.data_year, d.population, d.gdp,
                   d.co2, d.co2_per_capita, d.oil_co2, d.gas_co2, d.cement_co2,
                   d.methane, d.total_ghg
            FROM country_yearly_data d
            JOIN countries c ON c.iso_code = d.iso_code
            WHERE c.is_east_africa = 'Y'
              AND d.data_status = 'VALID'
            ORDER BY c.country_name, d.data_year;
    END get_east_africa_summary;

    PROCEDURE get_country_trend(
        p_username IN  VARCHAR2,
        p_iso_code IN  VARCHAR2,
        p_cur      OUT SYS_REFCURSOR
    ) IS
        v_uid NUMBER;
    BEGIN
        pkg_security.validate_user_access(p_username, 'CITIZEN,ANALYST,ADMIN', v_uid);

        OPEN p_cur FOR
            SELECT d.iso_code, c.country_name, d.data_year, d.co2, d.co2_per_capita,
                   d.oil_co2, d.gas_co2, d.cement_co2, d.methane, d.total_ghg
            FROM country_yearly_data d
            JOIN countries c ON c.iso_code = d.iso_code
            WHERE d.iso_code = UPPER(TRIM(p_iso_code))
              AND d.data_status = 'VALID'
            ORDER BY d.data_year;
    END get_country_trend;

    PROCEDURE get_alerts(
        p_username         IN  VARCHAR2,
        p_east_africa_only IN  CHAR DEFAULT 'Y',
        p_cur              OUT SYS_REFCURSOR
    ) IS
        v_uid NUMBER;
    BEGIN
        pkg_security.validate_user_access(p_username, 'CITIZEN,ANALYST,ADMIN', v_uid);

        OPEN p_cur FOR
            SELECT a.alert_id, a.iso_code, c.country_name, c.is_east_africa,
                   a.data_year, a.previous_value, a.current_value,
                   a.change_percent, a.limit_used, a.created_at
            FROM alerts a
            JOIN countries c ON c.iso_code = a.iso_code
            WHERE (UPPER(NVL(p_east_africa_only, 'Y')) <> 'Y' OR c.is_east_africa = 'Y')
            ORDER BY a.data_year DESC, a.change_percent DESC;
    END get_alerts;

    PROCEDURE get_predictions(
        p_username IN  VARCHAR2,
        p_cur      OUT SYS_REFCURSOR
    ) IS
        v_uid NUMBER;
    BEGIN
        pkg_security.validate_user_access(p_username, 'CITIZEN,ANALYST,ADMIN', v_uid);

        OPEN p_cur FOR
            SELECT p.prediction_id, p.iso_code, c.country_name, p.target_year,
                   p.method_name, ROUND(p.predicted_value, 5) AS predicted_value,
                   ROUND(p.test_error, 5) AS test_error, p.is_chosen, p.created_at
            FROM predictions p
            JOIN countries c ON c.iso_code = p.iso_code
            ORDER BY p.target_year DESC, c.country_name, p.is_chosen DESC;
    END get_predictions;

    PROCEDURE print_citizen_dashboard(p_username IN VARCHAR2) IS
        v_uid NUMBER;
    BEGIN
        pkg_security.validate_user_access(p_username, 'CITIZEN,ANALYST,ADMIN', v_uid);

        DBMS_OUTPUT.PUT_LINE('=== CARBONWATCH RW: EAST AFRICA LATEST SNAPSHOT ===');
        FOR rec IN (
            SELECT c.country_name, d.iso_code, d.data_year,
                   ROUND(d.co2, 3) AS co2, ROUND(d.co2_per_capita, 4) AS pc
            FROM country_yearly_data d
            JOIN countries c ON c.iso_code = d.iso_code
            WHERE c.is_east_africa = 'Y'
              AND d.data_status = 'VALID'
              AND d.data_year = (SELECT MAX(data_year) FROM country_yearly_data WHERE iso_code = c.iso_code AND data_status = 'VALID')
            ORDER BY d.co2_per_capita DESC NULLS LAST
        ) LOOP
            DBMS_OUTPUT.PUT_LINE(
                RPAD(rec.country_name, 30) || ' (' || rec.iso_code || ', ' || rec.data_year ||
                ') -> CO2=' || rec.co2 || ' Mt | Per Capita=' || rec.pc || ' t'
            );
        END LOOP;
    END print_citizen_dashboard;

    -- -------------------------------------------------
    -- Analyst Procedures
    -- -------------------------------------------------
    PROCEDURE run_cleaning_load(
        p_username         IN  VARCHAR2,
        p_loaded_countries OUT NUMBER,
        p_loaded_regions   OUT NUMBER,
        p_rejected_count   OUT NUMBER,
        p_outliers_flagged OUT NUMBER,
        p_alerts_created   OUT NUMBER
    ) IS
        v_uid NUMBER;
    BEGIN
        pkg_security.validate_user_access(p_username, 'ANALYST,ADMIN', v_uid);

        pkg_security.g_bulk_load_mode := TRUE;
        pkg_cleaning.run_cleaning(
            p_loaded_countries,
            p_loaded_regions,
            p_rejected_count,
            p_outliers_flagged,
            p_alerts_created
        );
        pkg_security.g_bulk_load_mode := FALSE;
    EXCEPTION
        WHEN OTHERS THEN
            pkg_security.g_bulk_load_mode := FALSE;
            RAISE;
    END run_cleaning_load;

    PROCEDURE add_emission(
        p_username       IN VARCHAR2,
        p_iso_code       IN VARCHAR2,
        p_data_year      IN NUMBER,
        p_co2            IN NUMBER,
        p_co2_per_capita IN NUMBER DEFAULT NULL,
        p_population     IN NUMBER DEFAULT NULL,
        p_gdp            IN NUMBER DEFAULT NULL,
        p_oil_co2        IN NUMBER DEFAULT NULL,
        p_gas_co2        IN NUMBER DEFAULT NULL,
        p_cement_co2     IN NUMBER DEFAULT NULL,
        p_methane        IN NUMBER DEFAULT NULL,
        p_total_ghg      IN NUMBER DEFAULT NULL
    ) IS
        v_uid      NUMBER;
        v_iso      VARCHAR2(3);
        v_exists   NUMBER;
        v_country  NUMBER;
    BEGIN
        pkg_security.validate_user_access(p_username, 'ANALYST,ADMIN', v_uid);

        v_iso := UPPER(TRIM(p_iso_code));
        IF v_iso IS NULL OR LENGTH(v_iso) <> 3 THEN
            RAISE_APPLICATION_ERROR(-20010, 'Invalid ISO code: must be a 3-letter country code.');
        END IF;

        SELECT COUNT(*) INTO v_country FROM countries WHERE iso_code = v_iso;
        IF v_country = 0 THEN
            RAISE_APPLICATION_ERROR(-20010, 'Country ISO code "' || v_iso || '" was not found in COUNTRIES.');
        END IF;

        IF p_data_year IS NULL OR p_data_year < 1750 OR p_data_year > 2100 THEN
            RAISE_APPLICATION_ERROR(-20005, 'Invalid year: must be between 1750 and 2100.');
        END IF;

        IF p_co2 IS NULL OR p_co2 < 0 THEN
            RAISE_APPLICATION_ERROR(-20004, 'Invalid CO2: CO2 cannot be NULL or negative.');
        END IF;

        SELECT COUNT(*) INTO v_exists
        FROM country_yearly_data
        WHERE iso_code = v_iso AND data_year = p_data_year;

        IF v_exists > 0 THEN
            RAISE_APPLICATION_ERROR(
                -20007,
                'Duplicate record: emission data for ' || v_iso || ' in year ' || p_data_year || ' already exists.'
            );
        END IF;

        INSERT INTO country_yearly_data (
            iso_code, data_year, population, gdp, co2, co2_per_capita,
            oil_co2, gas_co2, cement_co2, methane, total_ghg, data_status
        ) VALUES (
            v_iso, p_data_year, p_population, p_gdp, p_co2, p_co2_per_capita,
            p_oil_co2, p_gas_co2, p_cement_co2, p_methane, p_total_ghg, 'VALID'
        );

        COMMIT;
    END add_emission;

    PROCEDURE update_emission(
        p_username       IN VARCHAR2,
        p_iso_code       IN VARCHAR2,
        p_data_year      IN NUMBER,
        p_co2            IN NUMBER,
        p_co2_per_capita IN NUMBER DEFAULT NULL,
        p_oil_co2        IN NUMBER DEFAULT NULL,
        p_gas_co2        IN NUMBER DEFAULT NULL,
        p_cement_co2     IN NUMBER DEFAULT NULL
    ) IS
        v_uid NUMBER;
        v_iso VARCHAR2(3);
    BEGIN
        pkg_security.validate_user_access(p_username, 'ANALYST,ADMIN', v_uid);
        v_iso := UPPER(TRIM(p_iso_code));

        IF p_co2 IS NULL OR p_co2 < 0 THEN
            RAISE_APPLICATION_ERROR(-20004, 'Invalid CO2: CO2 cannot be NULL or negative.');
        END IF;

        UPDATE country_yearly_data
        SET co2            = p_co2,
            co2_per_capita = NVL(p_co2_per_capita, co2_per_capita),
            oil_co2        = NVL(p_oil_co2, oil_co2),
            gas_co2        = NVL(p_gas_co2, gas_co2),
            cement_co2     = NVL(p_cement_co2, cement_co2)
        WHERE iso_code = v_iso
          AND data_year = p_data_year;

        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20010, 'No record found for ' || v_iso || ' in year ' || p_data_year || '.');
        END IF;

        COMMIT;
    END update_emission;

    PROCEDURE review_outlier(
        p_username IN VARCHAR2,
        p_flag_id  IN NUMBER,
        p_decision IN VARCHAR2,
        p_note     IN VARCHAR2 DEFAULT NULL
    ) IS
        v_uid      NUMBER;
        v_decision VARCHAR2(10);
    BEGIN
        pkg_security.validate_user_access(p_username, 'ANALYST,ADMIN', v_uid);

        v_decision := UPPER(TRIM(p_decision));
        IF v_decision NOT IN ('APPROVED', 'REJECTED') THEN
            RAISE_APPLICATION_ERROR(-20009, 'Decision must be APPROVED or REJECTED.');
        END IF;

        UPDATE outlier_flags
        SET review_status = v_decision,
            reviewed_by   = v_uid,
            decision_note = SUBSTR(p_note, 1, 200)
        WHERE flag_id = p_flag_id;

        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20010, 'Outlier flag ID ' || p_flag_id || ' was not found.');
        END IF;

        COMMIT;
    END review_outlier;

    PROCEDURE run_predictions(
        p_username    IN VARCHAR2,
        p_target_year IN NUMBER DEFAULT NULL
    ) IS
        v_uid NUMBER;

        -- Explicit cursor for Rwanda and 4 neighbouring East African countries
        CURSOR c_target_countries IS
            SELECT iso_code, country_name
            FROM countries
            WHERE iso_code IN ('RWA', 'UGA', 'KEN', 'TZA', 'BDI')
            ORDER BY iso_code;

        v_latest_year NUMBER;
        v_target_year NUMBER;

        v_bt_lin      NUMBER;
        v_bt_avg      NUMBER;
        v_actual      NUMBER;
        v_err_lin_sum NUMBER;
        v_err_avg_sum NUMBER;
        v_bt_cnt      NUMBER;

        v_mae_lin     NUMBER;
        v_mae_avg     NUMBER;
        v_pred_lin    NUMBER;
        v_pred_avg    NUMBER;
        v_chosen_lin  CHAR(1);
        v_chosen_avg  CHAR(1);
    BEGIN
        pkg_security.validate_user_access(p_username, 'ANALYST,ADMIN', v_uid);

        FOR c_rec IN c_target_countries LOOP
            SELECT MAX(data_year)
            INTO v_latest_year
            FROM country_yearly_data
            WHERE iso_code = c_rec.iso_code
              AND data_status = 'VALID'
              AND co2_per_capita IS NOT NULL;

            IF v_latest_year IS NULL THEN
                CONTINUE;
            END IF;

            v_target_year := NVL(p_target_year, v_latest_year + 1);

            -- Backtest both methods across the last 5 historical years
            v_err_lin_sum := 0;
            v_err_avg_sum := 0;
            v_bt_cnt      := 0;

            FOR yr IN (v_latest_year - 4) .. v_latest_year LOOP
                BEGIN
                    SELECT co2_per_capita INTO v_actual
                    FROM country_yearly_data
                    WHERE iso_code = c_rec.iso_code
                      AND data_year = yr
                      AND data_status = 'VALID'
                      AND co2_per_capita IS NOT NULL;

                    v_bt_lin := fn_predict_linear(c_rec.iso_code, yr - 1, yr);
                    v_bt_avg := fn_predict_avg_growth(c_rec.iso_code, yr - 1, yr);

                    IF v_bt_lin IS NOT NULL AND v_bt_avg IS NOT NULL THEN
                        v_err_lin_sum := v_err_lin_sum + ABS(v_bt_lin - v_actual);
                        v_err_avg_sum := v_err_avg_sum + ABS(v_bt_avg - v_actual);
                        v_bt_cnt      := v_bt_cnt + 1;
                    END IF;
                EXCEPTION
                    WHEN NO_DATA_FOUND THEN
                        NULL;
                END;
            END LOOP;

            IF v_bt_cnt > 0 THEN
                v_mae_lin := ROUND(v_err_lin_sum / v_bt_cnt, 6);
                v_mae_avg := ROUND(v_err_avg_sum / v_bt_cnt, 6);
            ELSE
                v_mae_lin := 0;
                v_mae_avg := 0;
            END IF;

            v_pred_lin := fn_predict_linear(c_rec.iso_code, v_latest_year, v_target_year);
            v_pred_avg := fn_predict_avg_growth(c_rec.iso_code, v_latest_year, v_target_year);

            IF v_mae_lin <= v_mae_avg THEN
                v_chosen_lin := 'Y';
                v_chosen_avg := 'N';
            ELSE
                v_chosen_lin := 'N';
                v_chosen_avg := 'Y';
            END IF;

            IF v_pred_lin IS NOT NULL THEN
                MERGE INTO predictions p
                USING (SELECT c_rec.iso_code AS iso_code, v_target_year AS target_year, 'LINEAR_TREND' AS method_name FROM dual) s
                ON (p.iso_code = s.iso_code AND p.target_year = s.target_year AND p.method_name = s.method_name)
                WHEN MATCHED THEN
                    UPDATE SET p.predicted_value = v_pred_lin,
                               p.test_error      = v_mae_lin,
                               p.is_chosen       = v_chosen_lin,
                               p.created_at      = SYSDATE
                WHEN NOT MATCHED THEN
                    INSERT (iso_code, target_year, method_name, predicted_value, test_error, is_chosen)
                    VALUES (c_rec.iso_code, v_target_year, 'LINEAR_TREND', v_pred_lin, v_mae_lin, v_chosen_lin);
            END IF;

            IF v_pred_avg IS NOT NULL THEN
                MERGE INTO predictions p
                USING (SELECT c_rec.iso_code AS iso_code, v_target_year AS target_year, 'AVG_GROWTH' AS method_name FROM dual) s
                ON (p.iso_code = s.iso_code AND p.target_year = s.target_year AND p.method_name = s.method_name)
                WHEN MATCHED THEN
                    UPDATE SET p.predicted_value = v_pred_avg,
                               p.test_error      = v_mae_avg,
                               p.is_chosen       = v_chosen_avg,
                               p.created_at      = SYSDATE
                WHEN NOT MATCHED THEN
                    INSERT (iso_code, target_year, method_name, predicted_value, test_error, is_chosen)
                    VALUES (c_rec.iso_code, v_target_year, 'AVG_GROWTH', v_pred_avg, v_mae_avg, v_chosen_avg);
            END IF;
        END LOOP;

        INSERT INTO audit_log (table_name, action_type, record_id, old_value, new_value, done_by)
        VALUES ('PREDICTIONS', 'INSERT', 'EAST_AFRICA_5', NULL,
                'Generated LINEAR_TREND and AVG_GROWTH predictions (5-year backtest)', pkg_security.fn_get_actor);

        COMMIT;
    END run_predictions;

    -- -------------------------------------------------
    -- Admin Procedures
    -- -------------------------------------------------
    PROCEDURE create_app_user(
        p_admin_username IN VARCHAR2,
        p_new_username   IN VARCHAR2,
        p_full_name      IN VARCHAR2,
        p_role_name      IN VARCHAR2
    ) IS
        v_uid     NUMBER;
        v_role_id NUMBER;
        v_uname   VARCHAR2(50);
    BEGIN
        pkg_security.validate_user_access(p_admin_username, 'ADMIN', v_uid);

        v_uname := UPPER(TRIM(p_new_username));
        IF v_uname IS NULL OR TRIM(p_full_name) IS NULL THEN
            RAISE_APPLICATION_ERROR(-20010, 'New username and full name are required.');
        END IF;

        BEGIN
            SELECT role_id INTO v_role_id
            FROM roles
            WHERE UPPER(role_name) = UPPER(TRIM(p_role_name));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20010, 'Invalid role "' || p_role_name || '". Choose CITIZEN, ANALYST, or ADMIN.');
        END;

        INSERT INTO app_users (db_username, full_name, role_id, account_status)
        VALUES (v_uname, TRIM(p_full_name), v_role_id, 'ACTIVE');

        COMMIT;
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            RAISE_APPLICATION_ERROR(-20007, 'User "' || v_uname || '" already exists.');
    END create_app_user;

    PROCEDURE change_user_role(
        p_admin_username  IN VARCHAR2,
        p_target_username IN VARCHAR2,
        p_new_role_name   IN VARCHAR2
    ) IS
        v_uid     NUMBER;
        v_role_id NUMBER;
    BEGIN
        pkg_security.validate_user_access(p_admin_username, 'ADMIN', v_uid);

        BEGIN
            SELECT role_id INTO v_role_id
            FROM roles
            WHERE UPPER(role_name) = UPPER(TRIM(p_new_role_name));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20010, 'Invalid role "' || p_new_role_name || '". Choose CITIZEN, ANALYST, or ADMIN.');
        END;

        UPDATE app_users
        SET role_id = v_role_id
        WHERE UPPER(db_username) = UPPER(TRIM(p_target_username));

        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20003, 'Target user "' || p_target_username || '" was not found.');
        END IF;

        COMMIT;
    END change_user_role;

    PROCEDURE set_user_status(
        p_admin_username  IN VARCHAR2,
        p_target_username IN VARCHAR2,
        p_new_status      IN VARCHAR2
    ) IS
        v_uid    NUMBER;
        v_status VARCHAR2(10);
    BEGIN
        pkg_security.validate_user_access(p_admin_username, 'ADMIN', v_uid);

        v_status := UPPER(TRIM(p_new_status));
        IF v_status NOT IN ('ACTIVE', 'INACTIVE') THEN
            RAISE_APPLICATION_ERROR(-20010, 'Account status must be ACTIVE or INACTIVE.');
        END IF;

        UPDATE app_users
        SET account_status = v_status
        WHERE UPPER(db_username) = UPPER(TRIM(p_target_username));

        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20003, 'Target user "' || p_target_username || '" was not found.');
        END IF;

        COMMIT;
    END set_user_status;

    PROCEDURE update_setting(
        p_admin_username IN VARCHAR2,
        p_setting_name   IN VARCHAR2,
        p_new_value      IN NUMBER
    ) IS
        v_uid NUMBER;
    BEGIN
        pkg_security.validate_user_access(p_admin_username, 'ANALYST,ADMIN', v_uid);

        IF p_new_value IS NULL OR p_new_value <= 0 THEN
            RAISE_APPLICATION_ERROR(-20006, 'Setting value must be greater than 0.');
        END IF;

        UPDATE settings
        SET setting_value = p_new_value,
            updated_by    = v_uid,
            updated_at    = SYSDATE
        WHERE UPPER(setting_name) = UPPER(TRIM(p_setting_name));

        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20010, 'Setting "' || p_setting_name || '" was not found.');
        END IF;

        COMMIT;
    END update_setting;

    PROCEDURE get_audit_log(
        p_admin_username IN  VARCHAR2,
        p_limit          IN  NUMBER DEFAULT 100,
        p_cur            OUT SYS_REFCURSOR
    ) IS
        v_uid NUMBER;
    BEGIN
        pkg_security.validate_user_access(p_admin_username, 'ADMIN', v_uid);

        OPEN p_cur FOR
            SELECT log_id, table_name, action_type, record_id,
                   old_value, new_value, done_by, done_at
            FROM audit_log
            ORDER BY log_id DESC
            FETCH FIRST NVL(p_limit, 100) ROWS ONLY;
    END get_audit_log;

END pkg_carbonwatch;
/
