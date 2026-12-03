SET SERVEROUTPUT ON
/*
 * File:      09_predict.sql
 * Purpose:   Create SQL collection types and pkg_predict.store_predictions to validate
 *            and bulk-insert ML risk scores with FORALL.
 * Run Order: 09 (Run in SQL Developer with F5 connected as AQUATRACK)
 * Author:    Munyurangabo Manzi Sonny (20251SEN186)
 */

DECLARE
    ex_type_missing EXCEPTION;
    PRAGMA EXCEPTION_INIT(ex_type_missing, -4043);
BEGIN
    EXECUTE IMMEDIATE 'DROP TYPE t_pred_tab FORCE';
EXCEPTION
    WHEN ex_type_missing THEN NULL;
END;
/

CREATE OR REPLACE TYPE t_pred_rec AS OBJECT (
    point_id   NUMBER,
    model_name VARCHAR2(60),
    run_id     VARCHAR2(40),
    risk_score NUMBER
);
/

CREATE OR REPLACE TYPE t_pred_tab AS TABLE OF t_pred_rec;
/

CREATE OR REPLACE PACKAGE pkg_predict AS
    PROCEDURE store_predictions(p_predictions IN t_pred_tab);
END pkg_predict;
/

CREATE OR REPLACE PACKAGE BODY pkg_predict AS
    TYPE t_num_arr IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    TYPE t_str60_arr IS TABLE OF VARCHAR2(60) INDEX BY PLS_INTEGER;
    TYPE t_str40_arr IS TABLE OF VARCHAR2(40) INDEX BY PLS_INTEGER;

    PROCEDURE store_predictions(p_predictions IN t_pred_tab) IS
        v_point_ids   t_num_arr;
        v_model_names t_str60_arr;
        v_run_ids     t_str40_arr;
        v_scores      t_num_arr;
        v_cnt         PLS_INTEGER := 0;
        v_exists      NUMBER;
    BEGIN
        IF p_predictions IS NULL OR p_predictions.COUNT = 0 THEN
            RETURN;
        END IF;

        FOR i IN 1 .. p_predictions.COUNT LOOP
            IF p_predictions(i).risk_score IS NULL
               OR p_predictions(i).risk_score < 0
               OR p_predictions(i).risk_score > 1 THEN
                pkg_errors.raise_error(pkg_errors.c_invalid_risk_score);
            END IF;

            SELECT COUNT(*)
              INTO v_exists
              FROM water_point
             WHERE point_id = p_predictions(i).point_id;

            IF v_exists = 0 THEN
                pkg_errors.raise_error(
                    pkg_errors.c_point_not_found,
                    'point_id=' || p_predictions(i).point_id
                );
            END IF;

            v_cnt := v_cnt + 1;
            v_point_ids(v_cnt)   := p_predictions(i).point_id;
            v_model_names(v_cnt) := SUBSTR(TRIM(p_predictions(i).model_name), 1, 60);
            v_run_ids(v_cnt)     := SUBSTR(TRIM(p_predictions(i).run_id), 1, 40);
            v_scores(v_cnt)      := ROUND(p_predictions(i).risk_score, 4);
        END LOOP;

        FORALL j IN 1 .. v_cnt
            INSERT INTO prediction (point_id, model_name, run_id, risk_score)
            VALUES (v_point_ids(j), v_model_names(j), v_run_ids(j), v_scores(j));
    END store_predictions;
END pkg_predict;
/

GRANT EXECUTE ON t_pred_rec TO aquatrack_app;
GRANT EXECUTE ON t_pred_tab TO aquatrack_app;
GRANT EXECUTE ON pkg_predict TO aquatrack_app;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN ('T_PRED_REC', 'T_PRED_TAB', 'PKG_PREDICT')
ORDER BY object_name, object_type;
