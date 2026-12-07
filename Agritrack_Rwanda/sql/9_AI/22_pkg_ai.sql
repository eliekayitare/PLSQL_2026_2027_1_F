/* =====================================================================
   AgriTrack Rwanda - 22_pkg_ai.sql
   Package PKG_AI: the database side of "Ask the AI" (requirement 12).

   How "Ask the AI" works:
     1. the user types a question in plain words
     2. the website reads the FACTS from the database (PKG_REPORTS,
        PKG_FORECAST) - the AI never touches a table
     3. the website sends the question + the facts to Gemini, which
        answers in plain words, using only those facts
     4. PKG_AI saves the question and the answer in AI_QUERY_LOG
        (who asked what, and when)
   Run as: AGRITRACK on XEPDB1  (F5) - after 12
   ===================================================================== */

CREATE OR REPLACE PACKAGE pkg_ai AS

  -- keep one question and its answer; returns the query_id
  FUNCTION log_question (p_question IN VARCHAR2,
                         p_answer   IN CLOB,
                         p_source   IN VARCHAR2) RETURN NUMBER;

  -- my last 10 questions and answers
  FUNCTION my_questions RETURN SYS_REFCURSOR;

  -- everybody's last 30 questions (SUPERVISOR, ADMIN)
  FUNCTION all_questions RETURN SYS_REFCURSOR;

END pkg_ai;
/

CREATE OR REPLACE PACKAGE BODY pkg_ai AS

  FUNCTION log_question (p_question IN VARCHAR2,
                         p_answer   IN CLOB,
                         p_source   IN VARCHAR2) RETURN NUMBER IS
    v_id ai_query_log.query_id%TYPE;
  BEGIN
    pkg_security.require_login;
    IF TRIM(p_question) IS NULL THEN
      pkg_errors.raise_error(pkg_errors.c_invalid_value, 'the question is empty');
    END IF;
    IF LENGTH(p_question) > 1000 THEN
      pkg_errors.raise_error(pkg_errors.c_invalid_value, 'the question is too long (1000 characters at most)');
    END IF;

    INSERT INTO ai_query_log (user_id, question, report_used, answer)
    VALUES (pkg_security.get_user_id, TRIM(p_question), SUBSTR(p_source, 1, 60), p_answer)
    RETURNING query_id INTO v_id;
    COMMIT;
    RETURN v_id;
  END log_question;

  FUNCTION my_questions RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_login;
    OPEN c FOR
      SELECT query_id, question, answer,
             TO_CHAR(asked_at, 'YYYY-MM-DD HH24:MI') AS asked
      FROM   ai_query_log
      WHERE  user_id = pkg_security.get_user_id
      ORDER  BY query_id DESC
      FETCH  FIRST 10 ROWS ONLY;
    RETURN c;
  END my_questions;

  FUNCTION all_questions RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role('ADMIN,SUPERVISOR', 'see everybody''s AI questions');
    OPEN c FOR
      SELECT q.query_id, u.username, q.question,
             TO_CHAR(q.asked_at, 'YYYY-MM-DD HH24:MI') AS asked
      FROM   ai_query_log q
      JOIN   app_user u ON u.user_id = q.user_id
      ORDER  BY q.query_id DESC
      FETCH  FIRST 30 ROWS ONLY;
    RETURN c;
  END all_questions;

END pkg_ai;
/

SHOW ERRORS PACKAGE BODY pkg_ai

GRANT EXECUTE ON pkg_ai TO agritrack_web;