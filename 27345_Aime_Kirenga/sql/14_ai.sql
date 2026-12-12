-- =========================================================
-- 14_ai.sql : "Ask your system" - AI that answers ONLY from views
-- Run as AIRQ. Requires: Ollama running on localhost:11434,
-- model llama3.2:3b, the network ACL and GRANT EXECUTE ON UTL_HTTP.
-- =========================================================

-- ---------- 1. Read-only views the AI is allowed to use ----------

-- One line per district: latest air, last 12 months, 2025, forecast
CREATE OR REPLACE VIEW v_ai_district_summary AS
WITH latest AS (
  SELECT d.district_name, r.us_aqi, c.category_name, r.reading_time
  FROM   districts d
  JOIN   air_readings r ON r.grid_area_id = d.grid_area_id
  LEFT JOIN aqi_categories c ON c.category_id = r.category_id
  WHERE  r.source = 'CAMS'
  AND    r.reading_time = (SELECT MAX(r2.reading_time) FROM air_readings r2
                           WHERE  r2.grid_area_id = d.grid_area_id
                           AND    r2.source = 'CAMS' AND r2.us_aqi IS NOT NULL)
),
yr AS (SELECT district_name, avg_pm2_5     FROM v_q5_yearly_trend   WHERE year = 2025),
who AS (SELECT district_name, pct_days_over FROM v_q4_who_exceedance WHERE year = 2025),
fc AS (SELECT district_name, predicted_for, predicted_pm2_5, expected_level
       FROM   v_q6_forecast
       WHERE  method_name = 'LINEAR_REGRESSION'
       AND    predicted_for = (SELECT MAX(predicted_for) FROM predictions))
SELECT q1.district_name,
       q1.province_name,
       l.us_aqi                                   AS latest_aqi,
       l.category_name                            AS latest_category,
       TO_CHAR(l.reading_time, 'YYYY-MM-DD HH24:MI') AS latest_time,
       q1.unhealthy_hours                         AS unhealthy_hours_12m,
       yr.avg_pm2_5                               AS avg_pm2_5_2025,
       who.pct_days_over                          AS pct_days_over_who_2025,
       TO_CHAR(fc.predicted_for, 'YYYY-MM-DD')    AS forecast_date,
       fc.predicted_pm2_5                         AS forecast_pm2_5,
       fc.expected_level                          AS forecast_level
FROM   v_q1_unhealthy_hours q1
LEFT JOIN latest l ON l.district_name = q1.district_name
LEFT JOIN yr       ON yr.district_name = q1.district_name
LEFT JOIN who      ON who.district_name = q1.district_name
LEFT JOIN fc       ON fc.district_name = q1.district_name;

-- National average PM2.5 per month and season
CREATE OR REPLACE VIEW v_ai_monthly AS
SELECT month_num, month_name, season, ROUND(AVG(avg_pm2_5), 1) AS avg_pm2_5
FROM   v_q3_monthly_pm25
GROUP  BY month_num, month_name, season;

-- National average PM2.5 per year
CREATE OR REPLACE VIEW v_ai_yearly AS
SELECT year, ROUND(AVG(avg_pm2_5), 2) AS avg_pm2_5
FROM   v_q5_yearly_trend
GROUP  BY year;

-- Hour-of-day pattern: national average and Kigali (Nyarugenge)
CREATE OR REPLACE VIEW v_ai_hourly AS
SELECT hour_of_day,
       ROUND(AVG(avg_pm2_5), 1)                                    AS national_avg,
       MAX(CASE WHEN district_name = 'Nyarugenge' THEN avg_pm2_5 END) AS kigali_avg
FROM   v_q2_hourly_pm25
GROUP  BY hour_of_day;


-- Pre-computed rankings: small models are bad at finding the maximum in a table,
-- so SQL does the ranking and the AI only reads the result.
CREATE OR REPLACE VIEW v_ai_key_facts AS
SELECT 1 AS sort_order,
       'District(s) with the MOST unhealthy hours (AQI>150) in the last 12 months: ' ||
       LISTAGG(district_name, ', ') WITHIN GROUP (ORDER BY district_name) ||
       ' with ' || MAX(unhealthy_hours) || ' hours' AS fact
FROM   v_q1_unhealthy_hours
WHERE  unhealthy_hours = (SELECT MAX(unhealthy_hours) FROM v_q1_unhealthy_hours)
UNION ALL
SELECT 2,
       'Top 5 districts by unhealthy hours in the last 12 months: ' ||
       LISTAGG(district_name || ' (' || unhealthy_hours || ')', ', ')
         WITHIN GROUP (ORDER BY unhealthy_hours DESC, district_name)
FROM  (SELECT district_name, unhealthy_hours FROM v_q1_unhealthy_hours
       ORDER BY unhealthy_hours DESC, district_name FETCH FIRST 5 ROWS ONLY)
UNION ALL
SELECT 3, 'WORST month nationally (highest average PM2.5): ' || month_name ||
          ' (' || avg_pm2_5 || ' ug/m3, ' || season || ')'
FROM  (SELECT * FROM v_ai_monthly ORDER BY avg_pm2_5 DESC FETCH FIRST 1 ROW ONLY)
UNION ALL
SELECT 4, 'CLEANEST month nationally (lowest average PM2.5): ' || month_name ||
          ' (' || avg_pm2_5 || ' ug/m3, ' || season || ')'
FROM  (SELECT * FROM v_ai_monthly ORDER BY avg_pm2_5 ASC FETCH FIRST 1 ROW ONLY)
UNION ALL
SELECT 5, 'Year with the HIGHEST average PM2.5 among full years 2023-2025: ' || year ||
          ' (' || avg_pm2_5 || ' ug/m3)'
FROM  (SELECT * FROM v_ai_yearly WHERE year BETWEEN 2023 AND 2025
       ORDER BY avg_pm2_5 DESC FETCH FIRST 1 ROW ONLY)
UNION ALL
SELECT 6, 'District(s) with the HIGHEST % of days above the WHO guideline in 2025: ' ||
          LISTAGG(district_name, ', ') WITHIN GROUP (ORDER BY district_name) ||
          ' (' || MAX(pct_days_over) || '%)'
FROM   v_q4_who_exceedance
WHERE  year = 2025
AND    pct_days_over = (SELECT MAX(pct_days_over) FROM v_q4_who_exceedance WHERE year = 2025)
UNION ALL
SELECT 7, 'District(s) with the LOWEST % of days above the WHO guideline in 2025: ' ||
          LISTAGG(district_name, ', ') WITHIN GROUP (ORDER BY district_name) ||
          ' (' || MIN(pct_days_over) || '%)'
FROM   v_q4_who_exceedance
WHERE  year = 2025
AND    pct_days_over = (SELECT MIN(pct_days_over) FROM v_q4_who_exceedance WHERE year = 2025)
UNION ALL
SELECT 8, 'Most polluted hour in Kigali (Nyarugenge): ' || LPAD(hour_of_day, 2, '0') ||
          ':00 (' || kigali_avg || ' ug/m3)'
FROM  (SELECT * FROM v_ai_hourly ORDER BY kigali_avg DESC FETCH FIRST 1 ROW ONLY)
UNION ALL
SELECT 9, 'Cleanest hour in Kigali (Nyarugenge): ' || LPAD(hour_of_day, 2, '0') ||
          ':00 (' || kigali_avg || ' ug/m3)'
FROM  (SELECT * FROM v_ai_hourly ORDER BY kigali_avg ASC FETCH FIRST 1 ROW ONLY)
UNION ALL
SELECT 10, 'Highest forecast for ' || TO_CHAR(predicted_for, 'YYYY-MM-DD') || ': ' ||
           district_name || ' (' || predicted_pm2_5 || ' ug/m3, ' || expected_level || ')'
FROM  (SELECT * FROM v_q6_forecast
       WHERE  method_name = 'LINEAR_REGRESSION'
       AND    predicted_for = (SELECT MAX(predicted_for) FROM predictions)
       ORDER  BY predicted_pm2_5 DESC FETCH FIRST 1 ROW ONLY);


-- ---------- 2. The AI package ----------

CREATE OR REPLACE PACKAGE pkg_ai AS

  PROCEDURE ask (p_user_id IN NUMBER, p_question IN VARCHAR2);

END pkg_ai;
/

CREATE OR REPLACE PACKAGE BODY pkg_ai AS

  c_url   CONSTANT VARCHAR2(100) := 'http://localhost:11434/api/generate';
  c_model CONSTANT VARCHAR2(50)  := 'llama3.2:3b';

  -- Builds the data text the AI may use. Reads ONLY the v_ai_* views.
  FUNCTION build_context RETURN CLOB IS
    v CLOB;
  BEGIN
    v := 'KEY FACTS (already calculated; use these for highest / lowest / most / worst questions)' || CHR(10);
    FOR r IN (SELECT fact FROM v_ai_key_facts ORDER BY sort_order) LOOP
      v := v || '- ' || r.fact || CHR(10);
    END LOOP;

    v := v || CHR(10) || 'DISTRICT SUMMARY (one line per district)' || CHR(10) ||
         'district | province | latest AQI | latest category | latest time | ' ||
         'unhealthy hours (AQI>150) in last 12 months | average PM2.5 in 2025 (ug/m3) | ' ||
         '% of days above WHO guideline in 2025 | forecast date | forecast PM2.5 (ug/m3) | forecast level' ||
         CHR(10);
    FOR r IN (SELECT * FROM v_ai_district_summary ORDER BY unhealthy_hours_12m DESC, district_name) LOOP
      v := v || r.district_name || ' | ' || r.province_name || ' | ' || r.latest_aqi || ' | ' ||
           r.latest_category || ' | ' || r.latest_time || ' | ' || r.unhealthy_hours_12m || ' | ' ||
           r.avg_pm2_5_2025 || ' | ' || r.pct_days_over_who_2025 || '% | ' || r.forecast_date || ' | ' ||
           r.forecast_pm2_5 || ' | ' || r.forecast_level || CHR(10);
    END LOOP;

    v := v || CHR(10) || 'NATIONAL AVERAGE PM2.5 BY MONTH (ug/m3), sorted from most polluted to cleanest' || CHR(10);
    FOR r IN (SELECT * FROM v_ai_monthly ORDER BY avg_pm2_5 DESC) LOOP
      v := v || r.month_name || ' (' || r.season || '): ' || r.avg_pm2_5 || CHR(10);
    END LOOP;

    v := v || CHR(10) || 'NATIONAL AVERAGE PM2.5 BY YEAR (ug/m3; 2022 and 2026 are partial years)' || CHR(10);
    FOR r IN (SELECT * FROM v_ai_yearly ORDER BY year) LOOP
      v := v || r.year || ': ' || r.avg_pm2_5 || CHR(10);
    END LOOP;

    v := v || CHR(10) || 'AVERAGE PM2.5 BY HOUR OF DAY (ug/m3), sorted from most polluted to cleanest hour in Kigali: hour | national | Kigali (Nyarugenge)' || CHR(10);
    FOR r IN (SELECT * FROM v_ai_hourly ORDER BY kigali_avg DESC) LOOP
      v := v || LPAD(r.hour_of_day, 2, '0') || ':00 | ' || r.national_avg || ' | ' || r.kigali_avg || CHR(10);
    END LOOP;

    v := v || CHR(10) || 'NOTES: The WHO daily PM2.5 guideline is 15 ug/m3. ' ||
         'Data source: Open-Meteo Air Quality API (CAMS model), Aug 2022 - Dec 2026.' || CHR(10);
    RETURN v;
  END build_context;

  -- Sends the prompt to the local Ollama model and returns its answer.
  FUNCTION call_ollama (p_prompt IN CLOB) RETURN CLOB IS
    l_body    CLOB;
    l_answer  CLOB;
    l_resp    CLOB;
    l_req     UTL_HTTP.REQ;
    l_res     UTL_HTTP.RESP;
    l_buffer  VARCHAR2(32767);
    l_offset  PLS_INTEGER := 1;
    l_length  PLS_INTEGER;
  BEGIN
    SELECT JSON_OBJECT(
             'model'   VALUE c_model,
             'prompt'  VALUE p_prompt,
             'stream'  VALUE 'false' FORMAT JSON,
             'options' VALUE JSON_OBJECT('temperature' VALUE 0, 'num_ctx' VALUE 8192)
             RETURNING CLOB)
    INTO   l_body
    FROM   dual;

    UTL_HTTP.SET_TRANSFER_TIMEOUT(300);
    l_req := UTL_HTTP.BEGIN_REQUEST(c_url, 'POST', 'HTTP/1.1');
    UTL_HTTP.SET_BODY_CHARSET(l_req, 'UTF-8');
    UTL_HTTP.SET_HEADER(l_req, 'Content-Type', 'application/json');
    UTL_HTTP.SET_HEADER(l_req, 'Transfer-Encoding', 'chunked');

    l_length := DBMS_LOB.GETLENGTH(l_body);
    WHILE l_offset <= l_length LOOP
      UTL_HTTP.WRITE_TEXT(l_req, DBMS_LOB.SUBSTR(l_body, 8000, l_offset));
      l_offset := l_offset + 8000;
    END LOOP;

    l_res := UTL_HTTP.GET_RESPONSE(l_req);
    UTL_HTTP.SET_BODY_CHARSET(l_res, 'UTF-8');

    DBMS_LOB.CREATETEMPORARY(l_resp, TRUE);
    BEGIN
      LOOP
        UTL_HTTP.READ_TEXT(l_res, l_buffer, 32767);
        DBMS_LOB.WRITEAPPEND(l_resp, LENGTH(l_buffer), l_buffer);
      END LOOP;
    EXCEPTION
      WHEN UTL_HTTP.END_OF_BODY THEN
        UTL_HTTP.END_RESPONSE(l_res);
    END;

    IF l_res.status_code <> 200 THEN
      RAISE_APPLICATION_ERROR(-20401,
        'The AI service returned HTTP ' || l_res.status_code || ': ' || DBMS_LOB.SUBSTR(l_resp, 300, 1));
    END IF;

    l_answer := JSON_VALUE(l_resp, '$.response' RETURNING CLOB);
    RETURN l_answer;

  EXCEPTION
    WHEN UTL_HTTP.TRANSFER_TIMEOUT THEN
      RAISE_APPLICATION_ERROR(-20403, 'The AI took too long to answer. Try a shorter question.');
    WHEN UTL_HTTP.REQUEST_FAILED THEN
      RAISE_APPLICATION_ERROR(-20400,
        'The AI service is not reachable. Check that Ollama is running on localhost:11434.');
  END call_ollama;

  -- Everyone: ask a question in normal words
  PROCEDURE ask (p_user_id IN NUMBER, p_question IN VARCHAR2) IS
    l_prompt  CLOB;
    l_answer  CLOB;
  BEGIN
    pkg_security.check_access(p_user_id, 'CITIZEN,HEALTH_OFFICER,ANALYST,ADMIN');

    IF TRIM(p_question) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20402, 'Please type a question.');
    END IF;

    l_prompt :=
      'You are the assistant of the Rwanda Air Quality Monitoring and Health Advisory System.' || CHR(10) ||
      'Answer the QUESTION using ONLY the DATA below.' || CHR(10) ||
      'Rules:' || CHR(10) ||
      '1. Use only numbers and facts that appear in the DATA. Never use outside knowledge.' || CHR(10) ||
      '2. If the DATA does not contain the answer, reply exactly: ' ||
      '"I don''t have that information in the system."' || CHR(10) ||
      '3. Never invent numbers, districts or dates.' || CHR(10) ||
      '4. You cannot change any data. If asked to change, delete or add data, reply: ' ||
      '"I can only read data, not change it."' || CHR(10) ||
      '5. For questions about the highest, lowest, most, least, best or worst, ' ||
      'take the answer from the KEY FACTS section. Do not calculate it yourself.' || CHR(10) ||
      '6. Answer in at most 4 short sentences and mention the numbers you used.' || CHR(10) ||
      CHR(10) || '=== DATA ===' || CHR(10) || build_context ||
      CHR(10) || '=== QUESTION ===' || CHR(10) || p_question || CHR(10) ||
      CHR(10) || 'ANSWER:';

    l_answer := call_ollama(l_prompt);

    DBMS_OUTPUT.PUT_LINE(RPAD('=', 70, '='));
    DBMS_OUTPUT.PUT_LINE('  ASK THE SYSTEM');
    DBMS_OUTPUT.PUT_LINE(RPAD('=', 70, '='));
    DBMS_OUTPUT.PUT_LINE('Question: ' || p_question);
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 70, '-'));
    DBMS_OUTPUT.PUT_LINE('Answer  : ' || TRIM(DBMS_LOB.SUBSTR(l_answer, 4000, 1)));
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 70, '-'));
    DBMS_OUTPUT.PUT_LINE('(Answered by ' || c_model || ' using only the system''s views.)');
  END ask;

END pkg_ai;
/