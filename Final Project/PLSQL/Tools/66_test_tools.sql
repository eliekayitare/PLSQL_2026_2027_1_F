SET SERVEROUTPUT ON
SET DEFINE OFF
-- 66_test_tools.sql
DECLARE
  v_pass PLS_INTEGER:=0;
  v_fail PLS_INTEGER:=0;
  r CLOB;
  j JSON_OBJECT_T;
  a JSON_ARRAY_T;
  o JSON_OBJECT_T;
  v VARCHAR2(4000);
  v_n NUMBER;
  v_verdict VARCHAR2(20);
  v_error VARCHAR2(10);
  v_request NUMBER;
  v_id VARCHAR2(50);

  PROCEDURE chk(p_label IN VARCHAR2,p_got IN VARCHAR2,p_expected IN VARCHAR2) IS
  BEGIN
    IF p_got=p_expected THEN v_pass:=v_pass+1; DBMS_OUTPUT.PUT_LINE('PASS '||p_label);
    ELSE v_fail:=v_fail+1; DBMS_OUTPUT.PUT_LINE('FAIL '||p_label||' got='||p_got||' expected='||p_expected); END IF;
  END;

  PROCEDURE chk_bool(p_label IN VARCHAR2,p_ok IN BOOLEAN) IS
  BEGIN
    IF p_ok THEN v_pass:=v_pass+1; DBMS_OUTPUT.PUT_LINE('PASS '||p_label);
    ELSE v_fail:=v_fail+1; DBMS_OUTPUT.PUT_LINE('FAIL '||p_label); END IF;
  END;
BEGIN
  r:=pkg_tools.check_power_at_place('Rubavu',NULL,100,NULL);
  j:=JSON_OBJECT_T.parse(r); chk('T1 Rubavu 100 verdict',j.get_string('verdict'),'YES');
  r:=pkg_tools.check_power_at_place('Rubavu',NULL,800,NULL);
  j:=JSON_OBJECT_T.parse(r); chk('T2 Rubavu 800 verdict',j.get_string('verdict'),'CONDITIONAL');
  r:=pkg_tools.check_power_at_place('Rubavu',NULL,1500,NULL);
  j:=JSON_OBJECT_T.parse(r); chk('T3 Rubavu 1500 verdict',j.get_string('verdict'),'NO');
  r:=pkg_tools.check_power_at_place('Kimironko',NULL,1,NULL);
  j:=JSON_OBJECT_T.parse(r); chk('T4 Kimironko 1 verdict',j.get_string('verdict'),'CONDITIONAL');
  r:=pkg_tools.check_power_at_place('Rubavu',NULL,-5,NULL);
  j:=JSON_OBJECT_T.parse(r); chk('T5 negative power',j.get_string('error_code'),'E006');
  r:=pkg_tools.check_power_at_place('Atlantis',NULL,100,NULL);
  j:=JSON_OBJECT_T.parse(r); chk('T6 unknown place',j.get_string('error_code'),'E002');
  r:=pkg_tools.check_power_at_place('Remera',NULL,100,NULL);
  j:=JSON_OBJECT_T.parse(r); chk('T7 ambiguous place',j.get_string('error_code'),'E003');

  r:=pkg_tools.suggest_places_for_activity('Urban Bakery',NULL,5,NULL,NULL);
  j:=JSON_OBJECT_T.parse(r);
  chk('T8 suggestion status',j.get_string('status'),'OK');
  a:=j.get_array('items'); chk_bool('T8 item count is at least 1',a.get_size BETWEEN 1 AND 5);
  chk_bool('T8 no OVER station',DBMS_LOB.INSTR(r,'OVER')=0);

  r:=pkg_tools.suggest_places_for_activity('Unknown Activity XYZ',NULL,5,NULL,NULL);
  j:=JSON_OBJECT_T.parse(r); chk('T9 unknown activity',j.get_string('error_code'),'E004');
  r:=pkg_tools.suggest_places_for_activity('Urban Bakery',NULL,50,NULL,NULL);
  j:=JSON_OBJECT_T.parse(r); a:=j.get_array('items');
  chk_bool('T10 max 50 lowered to 10',a.get_size<=10);

  r:=pkg_tools.area_outage_risk('Kimironko',NULL,NULL);
  j:=JSON_OBJECT_T.parse(r); chk('T11 Kimironko risk',j.get_string('risk_level'),'HIGH');
  r:=pkg_tools.area_outage_risk('Rubavu',NULL,NULL);
  j:=JSON_OBJECT_T.parse(r); chk('T12 Rubavu risk',j.get_string('risk_level'),'MEDIUM');

  r:=pkg_tools.what_fits_at_place('Kimironko',NULL,NULL,25,NULL);
  j:=JSON_OBJECT_T.parse(r); a:=j.get_array('items');
  chk('T13 Kimironko status',j.get_string('status'),'OK');
  chk_bool('T13 items exist',a.get_size>0);
  chk_bool('T13 all OVER',DBMS_LOB.INSTR(r,'"power_status":"STATION_OVER"')>0
    AND DBMS_LOB.INSTR(r,'"power_status":"FITS"')=0
    AND DBMS_LOB.INSTR(r,'"power_status":"TIGHT"')=0);
  r:=pkg_tools.what_fits_at_place('Rubavu',NULL,NULL,25,NULL);
  j:=JSON_OBJECT_T.parse(r); a:=j.get_array('items');
  chk_bool('T14 Rubavu items exist',a.get_size>0);
  r:=pkg_tools.what_fits_at_place('Rubavu',NULL,'Residential',25,NULL);
  j:=JSON_OBJECT_T.parse(r); a:=j.get_array('items');
  IF a.get_size>0 THEN
    o:=TREAT(a.get(0) AS JSON_OBJECT_T);
  END IF;
  chk_bool('T15 residential category',
    a.get_size>0 AND o.get_string('category_code')='RES');
  r:=pkg_tools.what_fits_at_place('Rubavu',NULL,'xyz',25,NULL);
  j:=JSON_OBJECT_T.parse(r); chk('T16 bad category',j.get_string('error_code'),'E007');

  r:=pkg_tools.find_activity('bakery',NULL,25,NULL);
  j:=JSON_OBJECT_T.parse(r); a:=j.get_array('items');
  chk_bool('T17 bakery matches at least 3',a.get_size>=3);
  r:=pkg_tools.find_activity(NULL,50,25,NULL);
  j:=JSON_OBJECT_T.parse(r); a:=j.get_array('items');
  chk('T18 power find status',j.get_string('status'),'OK');
  r:=pkg_tools.find_activity(NULL,NULL,5,NULL);
  j:=JSON_OBJECT_T.parse(r); chk('T19 no text or power',j.get_string('error_code'),'E007');
  r:=pkg_tools.find_activity(NULL,0,5,NULL);
  j:=JSON_OBJECT_T.parse(r); chk('T20 power zero',j.get_string('error_code'),'E006');

  r:=pkg_advisor.check_activity_at_place('Rubavu','Rubavu','Urban Bakery',NULL,NULL);
  j:=JSON_OBJECT_T.parse(r); v_request:=j.get_number('request_id');
  v_verdict:=j.get_string('verdict');
  r:=pkg_tools.explain_result(v_request,NULL);
  j:=JSON_OBJECT_T.parse(r);
  chk('T21 explain verdict',j.get_string('original_verdict'),v_verdict);
  r:=pkg_tools.explain_result(99999999,NULL);
  j:=JSON_OBJECT_T.parse(r); chk('T22 missing request',j.get_string('error_code'),'E013');

  r:=pkg_advisor.check_activity_at_place('Rubavu','Rubavu','Urban Bakery',NULL,NULL);
  v:=pkg_render.render(r);
  chk_bool('T23 render answer has Yes',INSTR(v,'Yes')>0);
  chk_bool('T23b render has Please note',INSTR(v,'Please note')>0);

  r:=pkg_tools.check_power_at_place('Remera',NULL,100,NULL);
  v:=pkg_render.render(r);
  chk_bool('T24 render hint',INSTR(v,'Tell')>0);
  chk_bool('T24b render numbered candidate',REGEXP_INSTR(v,'[1-9]\) ')>0);
  v:=pkg_render.render('{}');
  chk('T25 render fallback',v,'I could not format the answer.');
  v:=pkg_render.render(r);
  chk_bool('T26 no braces',INSTR(v,'{')=0 AND INSTR(v,'}')=0);

  DBMS_OUTPUT.PUT_LINE('--- passed '||v_pass||', failed '||v_fail||' of '||(v_pass+v_fail));
  ROLLBACK;
END;
/
