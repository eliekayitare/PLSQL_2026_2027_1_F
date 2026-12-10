/* =====================================================================
   AgriTrack Rwanda - 22_pkg_ai.sql
   Package PKG_AI: the database side of "Ask the AI" (requirement 12).

   How "Ask the AI" works (NL-to-SQL, version 2):
     1. anyone types a question in plain words on the public home page
     2. Gemini receives the question and the description of the PUBLIC
        views (V_PUB_*, file 27) and writes ONE SELECT statement
     3. the website checks the SQL (one SELECT, only V_PUB_ views, no
        forbidden words, at most 50 rows) and runs it as AGRITRACK_PUBLIC,
        which can read those views and nothing else
     4. Gemini turns the rows into a plain answer, using only those rows
     5. PKG_AI saves question, SQL, number of rows and answer in
        AI_QUERY_LOG (the website calls it as AGRITRACK_WEB)
   Run as: AGRITRACK on XEPDB1  (F5) - after 12 (version 2: after 27)
   ===================================================================== */

-- ---------------------------------------------------------------------
-- AI_QUERY_LOG, version 2: visitors are not logged in, so user_id may be
-- empty; the generated SQL and the number of rows are kept as proof
-- ---------------------------------------------------------------------
DECLARE
  v_nullable VARCHAR2(1);                      -- variables first, then procedures
  PROCEDURE add_column (p_column IN VARCHAR2, p_type IN VARCHAR2) IS
    v_n PLS_INTEGER;
  BEGIN
    SELECT COUNT(*) INTO v_n FROM user_tab_columns
    WHERE  table_name = 'AI_QUERY_LOG' AND column_name = p_column;
    IF v_n = 0 THEN
      EXECUTE IMMEDIATE 'ALTER TABLE ai_query_log ADD (' || p_column || ' ' || p_type || ')';
    END IF;
  END add_column;
BEGIN
  add_column('SQL_TEXT',  'VARCHAR2(4000)');   -- the SELECT the AI wrote
  add_column('ROW_COUNT', 'NUMBER');           -- how many rows it returned
  add_column('VISITOR',   'VARCHAR2(64)');     -- username, or a code for an anonymous visitor
  SELECT nullable INTO v_nullable FROM user_tab_columns
  WHERE  table_name = 'AI_QUERY_LOG' AND column_name = 'USER_ID';
  IF v_nullable = 'N' THEN
    EXECUTE IMMEDIATE 'ALTER TABLE ai_query_log MODIFY (user_id NULL)';
  END IF;
END;
/

CREATE OR REPLACE PACKAGE pkg_ai AS

  -- version 1 (logged-in users, facts): kept so older pages still work
  FUNCTION log_question (p_question IN VARCHAR2,
                         p_answer   IN CLOB,
                         p_source   IN VARCHAR2) RETURN NUMBER;

  -- version 2 (public, NL-to-SQL): no login needed; the website passes
  -- the visitor (a username, or a short code for an anonymous visitor)
  FUNCTION log_public (p_question IN VARCHAR2,
                       p_sql      IN VARCHAR2,
                       p_rows     IN NUMBER,
                       p_answer   IN CLOB,
                       p_visitor  IN VARCHAR2) RETURN NUMBER;

  -- the last 8 public questions (shown under the Ask box)
  FUNCTION recent_public RETURN SYS_REFCURSOR;

  -- my last 10 questions and answers
  FUNCTION my_questions RETURN SYS_REFCURSOR;

  -- everybody's questions (ADMIN, SUPERVISOR)
  FUNCTION all_questions RETURN SYS_REFCURSOR;

END pkg_ai;
/

CREATE OR REPLACE PACKAGE BODY pkg_ai AS

  PROCEDURE check_question (p_question IN VARCHAR2) IS
  BEGIN
    IF TRIM(p_question) IS NULL THEN
      pkg_errors.raise_error(pkg_errors.c_invalid_value, 'the question is empty');
    END IF;
    IF LENGTH(p_question) > 1000 THEN
      pkg_errors.raise_error(pkg_errors.c_invalid_value, 'the question is too long (1000 characters at most)');
    END IF;
  END check_question;

  -- ------------------------------------------------------------------
  FUNCTION log_question (p_question IN VARCHAR2,
                         p_answer   IN CLOB,
                         p_source   IN VARCHAR2) RETURN NUMBER IS
    v_id ai_query_log.query_id%TYPE;
  BEGIN
    pkg_security.require_login;
    check_question(p_question);
    INSERT INTO ai_query_log (user_id, visitor, question, report_used, answer)
    VALUES (pkg_security.get_user_id, pkg_security.get_username,
            TRIM(p_question), SUBSTR(p_source, 1, 60), p_answer)
    RETURNING query_id INTO v_id;
    COMMIT;
    RETURN v_id;
  END log_question;

  -- ------------------------------------------------------------------
  FUNCTION log_public (p_question IN VARCHAR2,
                       p_sql      IN VARCHAR2,
                       p_rows     IN NUMBER,
                       p_answer   IN CLOB,
                       p_visitor  IN VARCHAR2) RETURN NUMBER IS
    PRAGMA AUTONOMOUS_TRANSACTION;          -- the log is kept whatever happens next
    v_id ai_query_log.query_id%TYPE;
    v_user app_user.user_id%TYPE;
  BEGIN
    check_question(p_question);
    SELECT MAX(user_id) INTO v_user FROM app_user WHERE username = LOWER(TRIM(p_visitor));
    INSERT INTO ai_query_log (user_id, visitor, question, report_used, sql_text, row_count, answer)
    VALUES (v_user, SUBSTR(p_visitor, 1, 64), TRIM(p_question), 'NL-to-SQL',
            SUBSTR(p_sql, 1, 4000), p_rows, p_answer)
    RETURNING query_id INTO v_id;
    COMMIT;
    RETURN v_id;
  END log_public;

  -- ------------------------------------------------------------------
  FUNCTION recent_public RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    OPEN c FOR
      SELECT question, answer, sql_text, row_count,
             TO_CHAR(asked_at, 'DD Mon HH24:MI') AS asked
      FROM   ai_query_log
      WHERE  report_used = 'NL-to-SQL' AND answer IS NOT NULL
      ORDER  BY query_id DESC
      FETCH  FIRST 8 ROWS ONLY;
    RETURN c;
  END recent_public;

  -- ------------------------------------------------------------------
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

  -- ------------------------------------------------------------------
  FUNCTION all_questions RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role('ADMIN,SUPERVISOR', 'see everybody''s AI questions');
    OPEN c FOR
      SELECT q.query_id, NVL(u.username, NVL(q.visitor, 'visitor')) AS username,
             q.question, q.sql_text, q.row_count,
             TO_CHAR(q.asked_at, 'YYYY-MM-DD HH24:MI') AS asked
      FROM   ai_query_log q
      LEFT   JOIN app_user u ON u.user_id = q.user_id
      ORDER  BY q.query_id DESC
      FETCH  FIRST 30 ROWS ONLY;
    RETURN c;
  END all_questions;

END pkg_ai;
/

SHOW ERRORS PACKAGE BODY pkg_ai

GRANT EXECUTE ON pkg_ai TO agritrack_web;