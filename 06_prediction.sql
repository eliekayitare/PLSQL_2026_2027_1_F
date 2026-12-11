-- ============================================================
-- Rwanda Pharmacy Stock & Reservation System
-- Prediction using PL/SQL (Linear Regression vs Average)
-- ============================================================

SET SERVEROUTPUT ON;

DECLARE
    v_slope NUMBER;
    v_intercept NUMBER;
    v_predicted_qty NUMBER;
    v_avg_qty NUMBER;
BEGIN
    -- 1. Simulated historical data for 5 months
    WITH historical_data AS (
        SELECT 1 as month_num, 10 as qty FROM dual UNION ALL
        SELECT 2, 15 FROM dual UNION ALL
        SELECT 3, 20 FROM dual UNION ALL
        SELECT 4, 25 FROM dual UNION ALL
        SELECT 5, 30 FROM dual
    )
    -- 2. Calculate Linear Regression (Method 2) and Average (Method 1)
    SELECT REGR_SLOPE(qty, month_num), REGR_INTERCEPT(qty, month_num), AVG(qty)
    INTO v_slope, v_intercept, v_avg_qty
    FROM historical_data;

    -- Predict for Month 6: y = mx + c
    v_predicted_qty := (v_slope * 6) + v_intercept;

    DBMS_OUTPUT.PUT_LINE('--- PREDICTION RESULTS ---');
    DBMS_OUTPUT.PUT_LINE('Method 1 (Simple Average): ' || v_avg_qty || ' units');
    DBMS_OUTPUT.PUT_LINE('Method 2 (Linear Regression): ' || v_predicted_qty || ' units');

    -- 3. Save the prediction into the database
    INSERT INTO predictions (medicine_id, prediction_date, predicted_qty, method_used)
    VALUES (1, SYSDATE + 30, v_predicted_qty, 'Linear Regression');
    
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Prediction saved to database successfully.');
END;
/

-- ============================================================
-- AI ("Ask Your System")
-- The AI is implemented in Python (Pharmacy_Project.ipynb) 
-- to connect to the Google Gemini API. 
-- The Python code reads ONLY from the views created in 05_views.sql.
-- ============================================================