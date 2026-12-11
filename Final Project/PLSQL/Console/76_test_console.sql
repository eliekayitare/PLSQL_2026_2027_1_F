SET SERVEROUTPUT ON
SET DEFINE OFF
-- 76_test_console.sql
DECLARE
  v_pass PLS_INTEGER:=0;
  v_fail PLS_INTEGER:=0;
  v_lines DBMSOUTPUT_LINESARRAY;
  v_n INTEGER;
  v_output CLOB;

  PROCEDURE chk(p_label IN VARCHAR2,p_ok IN BOOLEAN) IS
  BEGIN
    IF p_ok THEN v_pass:=v_pass+1; DBMS_OUTPUT.PUT_LINE('PASS '||p_label);
    ELSE v_fail:=v_fail+1; DBMS_OUTPUT.PUT_LINE('FAIL '||p_label); END IF;
  END;

  FUNCTION capture(p_action IN VARCHAR2) RETURN CLOB IS
    v_text CLOB;
  BEGIN
    DBMS_OUTPUT.ENABLE(1000000);
    CASE p_action
      WHEN 'help' THEN pkg_console.help;
      WHEN 'whoami' THEN pkg_console.whoami;
      WHEN 'activity_yes' THEN pkg_console.check_activity('Gisenyi','Average urban home',NULL);
      WHEN 'activity_error' THEN pkg_console.check_activity('Atlantis','x',NULL);
      WHEN 'admin_no_login' THEN pkg_console.pending;
      WHEN 'admin_login' THEN pkg_console.admin_login('admin');
      WHEN 'pending' THEN pkg_console.pending;
    END CASE;
    v_n:=1000;
    v_lines:=DBMSOUTPUT_LINESARRAY();
    DBMS_OUTPUT.GET_LINES(v_lines,v_n);
    FOR i IN 1 .. v_n LOOP
      v_text:=NVL(v_text,'')||v_lines(i)||CHR(10);
    END LOOP;
    RETURN v_text;
  END capture;

BEGIN
  pkg_session.end_session;
  v_output:=capture('help');
  chk('help has banner',INSTR(v_output,'=')>0);
  chk('help has at least 20 procedure names',
      REGEXP_COUNT(v_output,'[a-z_]+')>=20);

  v_output:=capture('whoami');
  chk('whoami has banner and lines',INSTR(v_output,'WHOAMI')>0
      AND LENGTH(v_output)>100);

  v_output:=capture('activity_yes');
  chk('Gisenyi activity contains Yes',INSTR(v_output,'Yes')>0);

  v_output:=capture('activity_error');
  chk('unknown place is friendly',INSTR(v_output,'place')>0);
  chk('unknown place has no ORA-',INSTR(v_output,'ORA-')=0);

  v_output:=capture('admin_no_login');
  chk('admin procedure before login rejects',
      INSTR(v_output,'not allowed')>0);

  v_output:=capture('admin_login');
  v_output:=capture('pending');
  chk('admin login allows pending',
      INSTR(v_output,'PENDING CONTRIBUTIONS')>0);

  pkg_session.end_session;
  DBMS_OUTPUT.PUT_LINE('--- passed '||v_pass||', failed '||v_fail||' of '||(v_pass+v_fail));
  ROLLBACK;
END;
/
