SET SERVEROUTPUT ON
/*
 * File:      09_predict.sql
 * Purpose:   Create pkg_predict with package-scoped PL/SQL collection types and
 *            store_predictions to validate risk scores and bulk-insert with FORALL.
 * Run Order: 09 (Run in SQL Developer with F5 connected as AQUATRACK)
 * Author:    Munyurangabo Manzi Sonny (20251SEN186)
 */

CREATE OR REPLACE PACKAGE pkg_predict AS
    TYPE t_num_arr IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    TYPE t_str60_arr IS TABLE OF VARCHAR2(60) INDEX BY PLS_INTEGER;
    TYPE t_str40_arr IS TABLE OF VARCHAR2(40) INDEX BY PLS_INTEGER;

    TYPE t_pred_rec IS RECORD (
        point_id   NUMBER,
        model_name VARCHAR2(60),
        run_id     VARCHAR2(40),
        risk_score NUMBER
    );
    TYPE t_pred_tab IS TABLE OF t_pred_rec INDEX BY PLS_INTEGER;

    PROCEDURE store_predictions(
        p_point_ids   IN t_num_arr,
        p_model_names IN t_str60_arr,
        p_run_ids     IN t_str40_arr,
        p_risk_scores IN t_num_arr
    );

    PROCEDURE store_predictions_batch(p_predictions IN t_pred_tab);
END pkg_predict;
/

CREATE OR REPLACE PACKAGE BODY pkg_predict AS
    PROCEDURE store_predictions(
        p_point_ids   IN t_num_arr,
        p_model_names IN t_str60_arr,
        p_run_ids     IN t_str40_arr,
        p_risk_scores IN t_num_arr
    ) IS
        v_point_ids   t_num_arr;
        v_model_names t_str60_arr;
        v_run_ids     t_str40_arr;
        v_scores      t_num_arr;
        v_cnt         PLS_INTEGER := 0;
        v_exists      NUMBER;
    BEGIN
        IF p_point_ids.COUNT = 0 THEN
            RETURN;
        END IF;

        IF p_point_ids.COUNT <> p_model_names.COUNT
           OR p_point_ids.COUNT <> p_run_ids.COUNT
           OR p_point_ids.COUNT <> p_risk_scores.COUNT THEN
            pkg_errors.raise_error(
                pkg_errors.c_invalid_risk_score,
                'Prediction collection lengths must match'
            );
        END IF;

        FOR i IN 1 .. p_point_ids.COUNT LOOP
            IF p_risk_scores(i) IS NULL
               OR p_risk_scores(i) < 0
               OR p_risk_scores(i) > 1 THEN
                pkg_errors.raise_error(pkg_errors.c_invalid_risk_score);
            END IF;

            SELECT COUNT(*)
              INTO v_exists
              FROM water_point
             WHERE point_id = p_point_ids(i);

            IF v_exists = 0 THEN
                pkg_errors.raise_error(
                    pkg_errors.c_point_not_found,
                    'point_id=' || p_point_ids(i)
                );
            END IF;

            v_cnt := v_cnt + 1;
            v_point_ids(v_cnt)   := p_point_ids(i);
            v_model_names(v_cnt) := SUBSTR(TRIM(p_model_names(i)), 1, 60);
            v_run_ids(v_cnt)     := SUBSTR(TRIM(p_run_ids(i)), 1, 40);
            v_scores(v_cnt)      := ROUND(p_risk_scores(i), 4);
        END LOOP;

        FORALL j IN 1 .. v_cnt
            INSERT INTO prediction (point_id, model_name, run_id, risk_score)
            VALUES (v_point_ids(j), v_model_names(j), v_run_ids(j), v_scores(j));
    END store_predictions;

    PROCEDURE store_predictions_batch(p_predictions IN t_pred_tab) IS
        v_point_ids   t_num_arr;
        v_model_names t_str60_arr;
        v_run_ids     t_str40_arr;
        v_scores      t_num_arr;
        v_idx         PLS_INTEGER;
        v_cnt         PLS_INTEGER := 0;
    BEGIN
        IF p_predictions.COUNT = 0 THEN
            RETURN;
        END IF;

        v_idx := p_predictions.FIRST;
        WHILE v_idx IS NOT NULL LOOP
            v_cnt := v_cnt + 1;
            v_point_ids(v_cnt)   := p_predictions(v_idx).point_id;
            v_model_names(v_cnt) := p_predictions(v_idx).model_name;
            v_run_ids(v_cnt)     := p_predictions(v_idx).run_id;
            v_scores(v_cnt)      := p_predictions(v_idx).risk_score;
            v_idx := p_predictions.NEXT(v_idx);
        END LOOP;

        store_predictions(v_point_ids, v_model_names, v_run_ids, v_scores);
    END store_predictions_batch;
END pkg_predict;
/

GRANT EXECUTE ON pkg_predict TO aquatrack_app;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'PKG_PREDICT'
ORDER BY object_type;
