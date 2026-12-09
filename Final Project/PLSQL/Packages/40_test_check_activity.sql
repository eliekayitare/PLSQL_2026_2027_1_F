-- Tests for pkg_advisor.check_activity_at_place. Run as outage_dw (Run Script, F5) with the server output on (View > DBMS Output).
-- Expected answers were computed separately from the CSV files (reference script), not by the package.
-- A case gives a verdict (YES/NO/CONDITIONAL) or an error code (E00x). The last line shows the totals.
SET SERVEROUTPUT ON SIZE UNLIMITED
DECLARE
  v_pass PLS_INTEGER := 0; v_fail PLS_INTEGER := 0;
  PROCEDURE t(p_place VARCHAR2, p_district VARCHAR2, p_activity VARCHAR2, p_act_id VARCHAR2, p_expect VARCHAR2) IS
    r JSON_OBJECT_T; v_got VARCHAR2(20);
  BEGIN
    r := JSON_OBJECT_T.parse(pkg_advisor.check_activity_at_place(p_place, p_district, p_activity, p_act_id, 'test'));
    v_got := CASE WHEN r.get_string('status') = 'OK' THEN r.get_string('verdict') ELSE r.get_string('error_code') END;
    IF v_got = p_expect THEN v_pass := v_pass + 1; DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_place || ' / ' || NVL(p_activity, p_act_id), 62) || v_got);
    ELSE v_fail := v_fail + 1; DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_place || ' / ' || NVL(p_activity, p_act_id), 62) || 'got ' || v_got || ' expected ' || p_expect); END IF;
  END t;
BEGIN
  t('Kimironko', 'Gasabo', 'Average urban home', NULL, 'CONDITIONAL');
  t('Kimironko', 'Gasabo', NULL, 'A108', 'CONDITIONAL');
  t('Kimironko', 'Gasabo', NULL, 'A109', 'CONDITIONAL');
  t('Nyamirambo', 'Nyarugenge', 'Average urban home', NULL, 'CONDITIONAL');
  t('Nyamirambo', 'Nyarugenge', NULL, 'A108', 'CONDITIONAL');
  t('Nyamirambo', 'Nyarugenge', NULL, 'A109', 'CONDITIONAL');
  t('Gikondo', 'Kicukiro', 'Average urban home', NULL, 'CONDITIONAL');
  t('Gikondo', 'Kicukiro', NULL, 'A108', 'CONDITIONAL');
  t('Gikondo', 'Kicukiro', NULL, 'A109', 'CONDITIONAL');
  t('Rubavu', NULL, 'Average urban home', NULL, 'YES');
  t('Rubavu', NULL, NULL, 'A108', 'YES');
  t('Rubavu', NULL, NULL, 'A109', 'YES');
  t('Musanze', NULL, 'Average urban home', NULL, 'CONDITIONAL');
  t('Musanze', NULL, NULL, 'A108', 'CONDITIONAL');
  t('Musanze', NULL, NULL, 'A109', 'CONDITIONAL');
  t('Nyagatare', NULL, 'Average urban home', NULL, 'CONDITIONAL');
  t('Nyagatare', NULL, NULL, 'A108', 'CONDITIONAL');
  t('Nyagatare', NULL, NULL, 'A109', 'CONDITIONAL');
  t('Gisenyi', NULL, 'Average urban home', NULL, 'YES');
  t('Gisenyi', NULL, NULL, 'A108', 'YES');
  t('Gisenyi', NULL, NULL, 'A109', 'YES');
  t('Huye', NULL, 'Average urban home', NULL, 'CONDITIONAL');
  t('Huye', NULL, NULL, 'A108', 'CONDITIONAL');
  t('Huye', NULL, NULL, 'A109', 'CONDITIONAL');
  t('Rubavu', NULL, NULL, 'A001', 'YES');
  t('Rubavu', NULL, NULL, 'A014', 'NO');
  t('Rubavu', NULL, NULL, 'A046', 'NO');
  t('Kimironko', 'Gasabo', NULL, 'A050', 'NO');
  t('Atlantis', NULL, 'Average urban home', NULL, 'E002');
  t('Remera', NULL, 'Average urban home', NULL, 'E003');
  t('Rwamagana', NULL, 'Average urban home', NULL, 'E003');
  t('Ruhengeri', NULL, 'Average urban home', NULL, 'E003');
  t('Kigali Convention Centre', NULL, 'Average urban home', NULL, 'E003');
  t('Kimironko', 'Gasabo', 'xyzzy', NULL, 'E004');
  t('Kimironko', 'Gasabo', 'bakery', NULL, 'E005');
  t('Kimironko', 'Gasabo', NULL, NULL, 'E007');
  t('Kibuye', NULL, 'Average urban home', NULL, 'YES');
  t('Kibeho Basilica', NULL, 'Average urban home', NULL, 'YES');
  t('KIMIRONKO!', 'gasabo', 'average   URBAN home', NULL, 'CONDITIONAL');
  DBMS_OUTPUT.PUT_LINE('--- passed ' || v_pass || ', failed ' || v_fail || ' of ' || (v_pass + v_fail));
END;
/
-- Look at the log of these runs (errors show the friendly code, internal_detail is only filled for E011):
SELECT request_id, status, verdict_code, error_code, SUBSTR(internal_detail,1,120) AS internal FROM request_log ORDER BY request_id DESC FETCH FIRST 10 ROWS ONLY;
