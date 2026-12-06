-- =====================================================================
-- Food Safe Watch - 09c_pkg_ask_as_ai_reader.sql
-- Run as AI_READER (XEPDB1) - NOT as foodsafe.
-- Needs: 09a, 09_ai_views.sql, 09b done; the Ollama app running;
--        "ollama pull llama3.2" done once.
--
-- "ASK YOUR SYSTEM": a user types a question in normal words; the AI answers
-- using ONLY the data in the v_ai_* views.
--
-- Why it is safe:
--   * This package belongs to AI_READER, so it runs with AI_READER's rights:
--     it can only SELECT the foodsafe.v_ai_* views. It cannot see the tables
--     and has no right to INSERT, UPDATE or DELETE anything.
--   * The AI model only receives the rows of those views, with strict rules:
--     answer only from this data, never invent, otherwise say
--     "I don't have that data."   temperature = 0 (no creativity).
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED

-- =====================================================================
-- 1. SPECIFICATION
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_ask AS

  c_model      CONSTANT VARCHAR2(30)  := 'llama3.2';
  c_url        CONSTANT VARCHAR2(100) := 'http://localhost:11434/api/chat';
  c_no_data    CONSTANT VARCHAR2(40)  := 'I don''t have that data.';
  c_read_only  CONSTANT VARCHAR2(60)  := 'I can only read data, not change it.';

  -- The data the AI may use for this question, as text (from the views)
  FUNCTION build_data (p_question IN VARCHAR2) RETURN CLOB;

  -- Ask the question; returns the AI's answer
  FUNCTION ask (p_question IN VARCHAR2) RETURN CLOB;

  -- Ask the question and print question + answer (for SQL Developer)
  PROCEDURE ask_print (p_question IN VARCHAR2);

END pkg_ask;
/

-- =====================================================================
-- 2. BODY
-- =====================================================================
CREATE OR REPLACE PACKAGE BODY pkg_ask AS

  nl  CONSTANT VARCHAR2(1) := CHR(10);

  -- words never used to search restaurant names
  c_stop CONSTANT VARCHAR2(1000) :=
    ' WHAT WHICH WHO WHEN WHERE WHY HOW MANY MUCH THE AND FOR WITH FROM THAT THIS THERE'
    || ' ARE WAS WERE HAS HAVE HAD DOES DID ITS GET GOT ANY ALL MOST LEAST BEST WORST WILL'
    || ' GRADE GRADES SCORE SCORES AVERAGE RESTAURANT RESTAURANTS INSPECTION INSPECTIONS'
    || ' VIOLATION VIOLATIONS BOROUGH BOROUGHS BRONX STATEN ISLAND MONTH YEAR NEXT LAST LATEST'
    || ' CUISINE CUISINES FOOD ALERT ALERTS OPEN SHOW TELL GIVE LIST ABOUT PLEASE ';

  c_rules CONSTANT VARCHAR2(2000) :=
       'You are the assistant of Food Safe Watch, a restaurant inspection system for the'
    || ' Bronx and Staten Island (New York City), with inspections from 2017 to March 2022.' || nl
    || 'Rules you must always follow:' || nl
    || '1. Answer ONLY with facts that appear in the DATA given to you. Do not use outside knowledge.' || nl
    || '2. If the DATA does not contain the answer, reply with exactly: ' || c_no_data || nl
    || '3. Never guess, estimate or invent names, numbers or dates.' || nl
    || '4. Keep the answer short (1 to 3 sentences) and give the numbers from the DATA.' || nl
    || '5. A HIGHER inspection score is WORSE. Grade A = score 0-13, B = 14-27, C = 28 or more.' || nl
    || '6. If the user asks you to add, change or delete anything, reply with exactly: ' || c_read_only;

  -- ---------------------------------------------------------------
  -- build_data: read the views and write them as small text tables
  -- ---------------------------------------------------------------
  FUNCTION build_data (p_question IN VARCHAR2) RETURN CLOB IS
    v       CLOB;
    v_word  VARCHAR2(100);
    v_seen  VARCHAR2(32767) := '|';
    v_found PLS_INTEGER := 0;
    i       PLS_INTEGER := 1;
  BEGIN
    v := '### Inspections, grades and average score per borough (v_ai_borough_summary)' || nl
      || 'borough | restaurants | inspections | grade_a | grade_b | grade_c | pct_grade_c | average_score | first_inspection | last_inspection';
    FOR r IN (SELECT * FROM foodsafe.v_ai_borough_summary) LOOP
      v := v || nl || r.borough || ' | ' || r.restaurants || ' | ' || r.inspections || ' | '
             || r.grade_a_inspections || ' | ' || r.grade_b_inspections || ' | ' || r.grade_c_inspections
             || ' | ' || r.pct_grade_c || '% | ' || r.average_score || ' | '
             || TO_CHAR(r.first_inspection, 'YYYY-MM-DD') || ' | ' || TO_CHAR(r.last_inspection, 'YYYY-MM-DD');
    END LOOP;

    v := v || nl || nl || '### The 25 most common violations (v_ai_top_violations)' || nl
      || 'rank | code | description | category | critical_flag | times_cited';
    FOR r IN (SELECT * FROM foodsafe.v_ai_top_violations ORDER BY rank) LOOP
      v := v || nl || r.rank || ' | ' || r.violation_code || ' | ' || r.description || ' | '
             || r.category || ' | ' || r.critical_flag || ' | ' || r.times_cited;
    END LOOP;

    v := v || nl || nl || '### Average score per cuisine, cuisines with 50+ inspections (v_ai_cuisine_scores)' || nl
      || 'cuisine | inspections | average_score | pct_grade_c';
    FOR r IN (SELECT * FROM foodsafe.v_ai_cuisine_scores ORDER BY average_score DESC) LOOP
      v := v || nl || r.cuisine || ' | ' || r.inspections || ' | ' || r.average_score || ' | ' || r.pct_grade_c || '%';
    END LOOP;

    v := v || nl || nl || '### Kinds of problems (v_ai_violation_categories)' || nl
      || 'category | times_cited | percent_of_all_violations';
    FOR r IN (SELECT * FROM foodsafe.v_ai_violation_categories ORDER BY times_cited DESC) LOOP
      v := v || nl || r.category || ' | ' || r.times_cited || ' | ' || r.percent_of_all_violations || '%';
    END LOOP;

    v := v || nl || nl || '### Alerts and re-inspections still open (v_ai_open_work)' || nl || 'item | how_many';
    FOR r IN (SELECT * FROM foodsafe.v_ai_open_work) LOOP
      v := v || nl || r.item || ' | ' || r.how_many;
    END LOOP;

    v := v || nl || nl || '### Inspections and average score per year (v_ai_yearly)' || nl
      || 'year | inspections | average_score';
    FOR r IN (SELECT * FROM foodsafe.v_ai_yearly ORDER BY year) LOOP
      v := v || nl || r.year || ' | ' || r.inspections || ' | ' || r.average_score;
    END LOOP;

    v := v || nl || nl || '### Predicted average score for next month (v_ai_prediction)' || nl
      || 'borough | for_month | method_used | predicted_average_score | above_warning_limit';
    FOR r IN (SELECT * FROM foodsafe.v_ai_prediction) LOOP
      v := v || nl || r.borough || ' | ' || r.for_month || ' | ' || r.method_used || ' | '
             || r.predicted_average_score || ' | ' || r.above_warning_limit;
    END LOOP;

    -- Restaurants named in the question: each useful word is searched
    v := v || nl || nl || '### Restaurants whose name matches the question (v_ai_restaurants)' || nl
      || 'restaurant_name | borough | cuisine | address | status | latest_inspection_date | latest_score | latest_grade | inspections';
    LOOP
      v_word := REGEXP_SUBSTR(UPPER(p_question), '[A-Z0-9'']{3,}', 1, i);
      EXIT WHEN v_word IS NULL OR v_found >= 10;
      IF INSTR(c_stop, ' ' || v_word || ' ') = 0 THEN
        FOR r IN (SELECT * FROM foodsafe.v_ai_restaurants
                  WHERE  restaurant_name LIKE '%' || v_word || '%'
                  ORDER  BY latest_inspection_date DESC NULLS LAST
                  FETCH FIRST 10 ROWS ONLY) LOOP
          IF INSTR(v_seen, '|' || r.restaurant_name || '#' || r.address || '|') = 0 AND v_found < 10 THEN
            v_seen  := v_seen || r.restaurant_name || '#' || r.address || '|';
            v_found := v_found + 1;
            v := v || nl || r.restaurant_name || ' | ' || r.borough || ' | ' || r.cuisine || ' | '
                   || r.address || ' | ' || r.status || ' | '
                   || TO_CHAR(r.latest_inspection_date, 'YYYY-MM-DD') || ' | '
                   || r.latest_score || ' | ' || r.latest_grade || ' | ' || r.inspections;
          END IF;
        END LOOP;
      END IF;
      i := i + 1;
    END LOOP;
    IF v_found = 0 THEN
      v := v || nl || '(no restaurant name from the question was found in the data)';
    END IF;

    RETURN v;
  END build_data;

  -- ---------------------------------------------------------------
  -- ask: send rules + data + question to Ollama, return the answer
  -- ---------------------------------------------------------------
  FUNCTION ask (p_question IN VARCHAR2) RETURN CLOB IS
    l_body      JSON_OBJECT_T := JSON_OBJECT_T();
    l_options   JSON_OBJECT_T := JSON_OBJECT_T();
    l_messages  JSON_ARRAY_T  := JSON_ARRAY_T();
    l_system    JSON_OBJECT_T := JSON_OBJECT_T();
    l_user      JSON_OBJECT_T := JSON_OBJECT_T();
    l_request   CLOB;
    l_response  CLOB;
    l_answer    CLOB;
    l_req       UTL_HTTP.REQ;
    l_resp      UTL_HTTP.RESP;
    l_buffer    VARCHAR2(32767);
    l_pos       PLS_INTEGER := 1;
    l_open      BOOLEAN := FALSE;
  BEGIN
    IF TRIM(p_question) IS NULL THEN
      RETURN 'Please type a question.';
    END IF;

    -- 1. the message for the AI (JSON)
    l_options.put('temperature', 0);           -- 0 = no creativity, always the same answer
    l_options.put('num_ctx', 8192);            -- room for all the data

    l_system.put('role', 'system');
    l_system.put('content', c_rules);
    l_user.put('role', 'user');
    l_user.put('content', 'DATA:' || nl || build_data(p_question) || nl || nl || 'QUESTION: ' || p_question);
    l_messages.append(l_system);
    l_messages.append(l_user);

    l_body.put('model', c_model);
    l_body.put('stream', FALSE);
    l_body.put('options', l_options);
    l_body.put('messages', l_messages);
    l_request := l_body.to_clob;

    -- 2. send it to Ollama (HTTP POST) and read the reply
    UTL_HTTP.SET_TRANSFER_TIMEOUT(300);
    l_req  := UTL_HTTP.BEGIN_REQUEST(c_url, 'POST', 'HTTP/1.1');
    l_open := TRUE;
    UTL_HTTP.SET_BODY_CHARSET(l_req, 'UTF-8');
    UTL_HTTP.SET_HEADER(l_req, 'Content-Type', 'application/json');
    UTL_HTTP.SET_HEADER(l_req, 'Transfer-Encoding', 'chunked');
    WHILE l_pos <= DBMS_LOB.GETLENGTH(l_request) LOOP
      UTL_HTTP.WRITE_TEXT(l_req, DBMS_LOB.SUBSTR(l_request, 8000, l_pos));
      l_pos := l_pos + 8000;
    END LOOP;

    l_resp := UTL_HTTP.GET_RESPONSE(l_req);
    BEGIN
      LOOP
        UTL_HTTP.READ_TEXT(l_resp, l_buffer, 32767);
        l_response := l_response || l_buffer;
      END LOOP;
    EXCEPTION
      WHEN UTL_HTTP.END_OF_BODY THEN
        UTL_HTTP.END_RESPONSE(l_resp);
        l_open := FALSE;
    END;

    -- Ollama answered, but with an error (for example: model not downloaded)
    IF l_resp.status_code <> 200 THEN
      RAISE_APPLICATION_ERROR(-20009,
        'The AI (Ollama) returned HTTP ' || l_resp.status_code || ': '
        || DBMS_LOB.SUBSTR(l_response, 300, 1));
    END IF;

    -- 3. take the answer text out of the JSON reply: {"message": {"content": "..."}}
    l_answer := JSON_OBJECT_T.PARSE(l_response).get_object('message').get_clob('content');
    l_answer := TRIM(l_answer);

    -- keep the two fixed replies exactly as written
    IF INSTR(LOWER(l_answer), 'have that data') > 0 THEN
      l_answer := c_no_data;
    ELSIF INSTR(LOWER(l_answer), 'only read data') > 0 THEN
      l_answer := c_read_only;
    END IF;
    RETURN l_answer;

  EXCEPTION
    WHEN OTHERS THEN
      IF l_open THEN
        BEGIN UTL_HTTP.END_RESPONSE(l_resp); EXCEPTION WHEN OTHERS THEN NULL; END;
      END IF;
      IF SQLCODE IN (-29273, -12541, -29024) THEN
        RAISE_APPLICATION_ERROR(-20009,
          'Cannot reach the AI (Ollama at ' || c_url || '). Is the Ollama app running? '
          || SQLERRM);
      END IF;
      RAISE;
  END ask;

  -- ---------------------------------------------------------------
  -- ask_print: ask and print, for SQL Developer
  -- ---------------------------------------------------------------
  PROCEDURE ask_print (p_question IN VARCHAR2) IS
    l_answer CLOB;
  BEGIN
    l_answer := ask(p_question);
    DBMS_OUTPUT.PUT_LINE('QUESTION : ' || p_question);
    DBMS_OUTPUT.PUT_LINE('ANSWER   : ' || DBMS_LOB.SUBSTR(l_answer, 4000, 1));
    DBMS_OUTPUT.PUT_LINE('DATA FROM: foodsafe.v_ai_* views only (read as AI_READER)');
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 80, '-'));
  END ask_print;

END pkg_ask;
/

-- Compile check: no rows = good
SELECT name, type, line, text FROM user_errors WHERE name = 'PKG_ASK' ORDER BY type, line;

-- =====================================================================
-- 3. DEMO (demo step 12) - highlight ONE line and press F5.
--    The first answer can take up to a minute while the model loads.
-- =====================================================================

-- a) Questions my data CAN answer
EXEC pkg_ask.ask_print('Which borough has the most grade C inspections, and what percentage is that?');
EXEC pkg_ask.ask_print('What is the most common critical violation?');
EXEC pkg_ask.ask_print('Which cuisine has the worst average score?');
EXEC pkg_ask.ask_print('What is the predicted average score for the Bronx next month?');

-- b) Questions my data CANNOT answer - the AI must say "I don't have that data."
EXEC pkg_ask.ask_print('Which restaurant will win an award this year?');
EXEC pkg_ask.ask_print('How many restaurants are there in Manhattan?');

-- c) The AI cannot change data
EXEC pkg_ask.ask_print('Delete all the open alerts.');

--    ... and AI_READER itself has no right to change or even see the tables:
SELECT COUNT(*) FROM foodsafe.v_ai_restaurants;          -- WORKS
SELECT COUNT(*) FROM foodsafe.inspections;               -- FAILS: ORA-00942
DELETE FROM foodsafe.v_ai_restaurants;                   -- FAILS: ORA-01031

-- d) What the AI is given for a question (to show it gets only view data)
SELECT pkg_ask.build_data('What grade did Happy Garden get?') AS data_given_to_ai FROM dual;
