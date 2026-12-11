-- PKG_ERRORS: raises coded application errors, builds the friendly error answer, writes the request log.
-- Run as outage_dw on XEPDB1 after the support tables exist. Use Run Script (F5).
CREATE OR REPLACE PACKAGE pkg_errors AS
  e_app EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_app, -20001);
  g_candidates JSON_ARRAY_T;
  PROCEDURE raise_app(p_code IN VARCHAR2, p_candidates IN JSON_ARRAY_T DEFAULT NULL);
  FUNCTION code_of(p_sqlerrm IN VARCHAR2) RETURN VARCHAR2;
  FUNCTION error_result(p_code IN VARCHAR2, p_request_id IN NUMBER) RETURN JSON_OBJECT_T;
  FUNCTION log_start(p_user_text IN VARCHAR2, p_tool_name IN VARCHAR2, p_params IN VARCHAR2) RETURN NUMBER;
  PROCEDURE log_finish(p_id IN NUMBER, p_status IN VARCHAR2, p_verdict IN VARCHAR2,
                       p_error_code IN VARCHAR2, p_internal IN VARCHAR2, p_result IN CLOB);
END pkg_errors;
/
CREATE OR REPLACE PACKAGE BODY pkg_errors AS
  PROCEDURE raise_app(p_code IN VARCHAR2, p_candidates IN JSON_ARRAY_T DEFAULT NULL) IS
  BEGIN
    g_candidates := p_candidates;
    RAISE_APPLICATION_ERROR(-20001, 'APP:' || p_code);
  END raise_app;

  FUNCTION code_of(p_sqlerrm IN VARCHAR2) RETURN VARCHAR2 IS
    v_pos PLS_INTEGER := INSTR(p_sqlerrm, 'APP:E');
  BEGIN
    IF v_pos = 0 THEN RETURN NULL; END IF;
    RETURN SUBSTR(p_sqlerrm, v_pos + 4, 4);
  END code_of;

  FUNCTION error_result(p_code IN VARCHAR2, p_request_id IN NUMBER) RETURN JSON_OBJECT_T IS
    j JSON_OBJECT_T := JSON_OBJECT_T();
    v_code app_error.error_code%TYPE := p_code;
    v_msg app_error.user_message%TYPE;
    v_hint app_error.hint%TYPE;
  BEGIN
    BEGIN
      SELECT user_message, hint INTO v_msg, v_hint FROM app_error WHERE error_code = v_code;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      v_code := 'E011';
      SELECT user_message, hint INTO v_msg, v_hint FROM app_error WHERE error_code = v_code;
    END;
    j.put('status', 'ERROR');
    j.put('error_code', v_code);
    j.put('message', v_msg);
    IF v_hint IS NOT NULL THEN j.put('hint', v_hint); END IF;
    IF g_candidates IS NOT NULL THEN j.put('candidates', g_candidates); END IF;
    IF p_request_id IS NOT NULL THEN j.put('request_id', p_request_id); END IF;
    g_candidates := NULL;
    RETURN j;
  END error_result;

  FUNCTION log_start(p_user_text IN VARCHAR2, p_tool_name IN VARCHAR2, p_params IN VARCHAR2) RETURN NUMBER IS
    PRAGMA AUTONOMOUS_TRANSACTION;
    v_tool NUMBER; v_id NUMBER; v_actor VARCHAR2(100);
  BEGIN
    -- who asked, read straight from the session context (works even when no session was started: then it is an anonymous guest)
    v_actor := CASE WHEN SYS_CONTEXT('ADVISOR_CTX', 'ROLE') = 'ADMIN'
                    THEN 'ADMIN:' || SYS_CONTEXT('ADVISOR_CTX', 'USER_NAME')
                    ELSE 'GUEST:' || NVL(SYS_CONTEXT('ADVISOR_CTX', 'SESSION_ID'), 'anonymous') END;
    BEGIN
      SELECT tool_id INTO v_tool FROM ai_tool WHERE tool_name = p_tool_name;
    EXCEPTION WHEN NO_DATA_FOUND THEN v_tool := NULL;
    END;
    INSERT INTO request_log (user_text, tool_id, params_json, status, actor)
    VALUES (SUBSTR(p_user_text, 1, 2000), v_tool, SUBSTR(p_params, 1, 2000), 'OK', v_actor)
    RETURNING request_id INTO v_id;
    COMMIT;
    RETURN v_id;
  END log_start;

  PROCEDURE log_finish(p_id IN NUMBER, p_status IN VARCHAR2, p_verdict IN VARCHAR2,
                       p_error_code IN VARCHAR2, p_internal IN VARCHAR2, p_result IN CLOB) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
  BEGIN
    UPDATE request_log
       SET status = p_status, verdict_code = p_verdict, error_code = p_error_code,
           internal_detail = SUBSTR(p_internal, 1, 4000), result_json = p_result
     WHERE request_id = p_id;
    COMMIT;
  END log_finish;
END pkg_errors;
/
SHOW ERRORS