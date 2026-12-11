SET DEFINE OFF
-- 62_pkg_render.sql
CREATE OR REPLACE PACKAGE pkg_render AS
  FUNCTION render(p_json IN CLOB) RETURN CLOB;
END pkg_render;
/
SHOW ERRORS
CREATE OR REPLACE PACKAGE BODY pkg_render AS

  FUNCTION get_text(o IN JSON_OBJECT_T, p_key IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    IF o IS NULL OR NOT o.has(p_key) THEN RETURN NULL; END IF;
    IF o.get(p_key).is_string THEN RETURN o.get_string(p_key); END IF;
    IF o.get(p_key).is_number THEN
      RETURN pkg_trg_util.num_text(o.get_number(p_key));
    END IF;
    RETURN NULL;
  END get_text;

  FUNCTION nested_text(o IN JSON_OBJECT_T, p_name IN VARCHAR2) RETURN VARCHAR2 IS
    v_dot PLS_INTEGER; v_parent VARCHAR2(30); v_key VARCHAR2(30); n JSON_OBJECT_T;
  BEGIN
    v_dot:=INSTR(p_name,'.');
    IF v_dot=0 THEN RETURN get_text(o,p_name); END IF;
    v_parent:=SUBSTR(p_name,1,v_dot-1);
    v_key:=SUBSTR(p_name,v_dot+1);
    IF NOT o.has(v_parent) THEN RETURN NULL; END IF;
    n:=o.get_object(v_parent);
    RETURN get_text(n,v_key);
  END nested_text;

  FUNCTION render(p_json IN CLOB) RETURN CLOB IS
    j JSON_OBJECT_T; status VARCHAR2(10); tool VARCHAR2(60); verdict VARCHAR2(20);
    out_text CLOB := EMPTY_CLOB(); line_text VARCHAR2(4000);
    place_o JSON_OBJECT_T; activity_o JSON_OBJECT_T; zoning_o JSON_OBJECT_T; power_o JSON_OBJECT_T;
    reasons JSON_ARRAY_T; arr JSON_ARRAY_T; item JSON_OBJECT_T;
    reason_o JSON_OBJECT_T; notice_o JSON_OBJECT_T;
    message VARCHAR2(500); hint VARCHAR2(500); i PLS_INTEGER;
  BEGIN
    IF p_json IS NULL THEN RETURN 'I could not format the answer.'; END IF;
    BEGIN
      j:=JSON_OBJECT_T.parse(p_json);
      status:=get_text(j,'status');
    EXCEPTION WHEN OTHERS THEN RETURN 'I could not format the answer.'; END;
    IF status IS NULL THEN RETURN 'I could not format the answer.'; END IF;

    IF status='ERROR' THEN
      message:=get_text(j,'message');
      hint:=get_text(j,'hint');
      out_text:=NVL(message,'I could not format the answer.');
      IF hint IS NOT NULL THEN out_text:=out_text||CHR(10)||hint; END IF;
      IF j.has('candidates') THEN
        arr:=j.get_array('candidates');
        FOR i IN 0 .. arr.get_size-1 LOOP
          item:=TREAT(arr.get(i) AS JSON_OBJECT_T);
          IF item.has('sector') THEN
            line_text:=get_text(item,'sector');
            IF item.has('district') THEN line_text:=line_text||' ('||get_text(item,'district')||')'; END IF;
          ELSIF item.has('activity') THEN
            line_text:=get_text(item,'activity');
          ELSE
            line_text:=item.to_clob;
          END IF;
          out_text:=out_text||CHR(10)||(i+1)||') '||line_text;
        END LOOP;
      END IF;
      RETURN out_text;
    END IF;

    IF NOT j.has('tool') THEN RETURN 'I could not format the answer.'; END IF;
    tool:=get_text(j,'tool');

    IF j.has('place') THEN place_o:=j.get_object('place'); END IF;
    IF j.has('activity') THEN activity_o:=j.get_object('activity'); END IF;
    IF j.has('zoning') THEN zoning_o:=j.get_object('zoning'); END IF;
    IF j.has('power') THEN power_o:=j.get_object('power'); END IF;

    IF j.has('verdict') THEN
      verdict:=get_text(j,'verdict');
      IF tool='check_power_at_place' THEN
        IF verdict='YES' THEN
          out_text:='Yes. The requested '||get_text(power_o,'requested_kw')||' kW fits in '||
                    get_text(place_o,'sector')||' ('||get_text(place_o,'district')||').';
        ELSIF verdict='NO' THEN
          out_text:='No. The requested '||get_text(power_o,'requested_kw')||' kW does not fit in '||
                    get_text(place_o,'sector')||' ('||get_text(place_o,'district')||').';
        ELSE
          out_text:='Yes, under a condition.';
          IF j.has('reasons') THEN
            reasons:=j.get_array('reasons');
            FOR i IN 0 .. reasons.get_size-1 LOOP
              reason_o:=TREAT(reasons.get(i) AS JSON_OBJECT_T);
              IF get_text(reason_o,'effect')='CONDITION' THEN
                out_text:=out_text||' '||get_text(reason_o,'meaning');
                EXIT;
              END IF;
            END LOOP;
          END IF;
        END IF;
      ELSE
        IF verdict='YES' THEN
          out_text:='Yes. '||get_text(activity_o,'activity')||' can be done in '||
                    get_text(place_o,'sector')||' ('||get_text(place_o,'district')||'). '||
                    'The zoning status is '||LOWER(get_text(zoning_o,'status'))||'.';
        ELSIF verdict='NO' THEN
          out_text:='No. '||get_text(activity_o,'activity')||' should not go in '||
                    get_text(place_o,'sector')||' ('||get_text(place_o,'district')||')';
          IF j.has('reasons') THEN
            reasons:=j.get_array('reasons');
            FOR i IN 0 .. reasons.get_size-1 LOOP
              reason_o:=TREAT(reasons.get(i) AS JSON_OBJECT_T);
              IF get_text(reason_o,'effect')='BLOCKS' THEN
                out_text:=out_text||' because '||get_text(reason_o,'meaning');
                EXIT;
              END IF;
            END LOOP;
          END IF;
          out_text:=out_text||'.';
        ELSE
          out_text:='Yes, under a condition.';
          IF j.has('reasons') THEN
            reasons:=j.get_array('reasons');
            FOR i IN 0 .. reasons.get_size-1 LOOP
              reason_o:=TREAT(reasons.get(i) AS JSON_OBJECT_T);
              IF get_text(reason_o,'effect')='CONDITION' THEN
                out_text:=out_text||' '||get_text(reason_o,'meaning');
                EXIT;
              END IF;
            END LOOP;
          END IF;
        END IF;
      END IF;
    ELSIF tool='suggest_places_for_activity' THEN
      out_text:='Here are suggested places for '||get_text(activity_o,'activity')||'.';
    ELSIF tool='what_fits_at_place' THEN
      out_text:='Activities that may fit in '||get_text(place_o,'sector')||
                ' ('||get_text(place_o,'district')||').';
    ELSIF tool='find_activity' THEN
      out_text:='Matching activities.';
    ELSIF tool='area_outage_risk' THEN
      out_text:=get_text(j,'risk_text');
    ELSE
      out_text:=get_text(j,'risk_text');
      IF out_text IS NULL THEN out_text:='I could not format the answer.'; END IF;
    END IF;

    IF j.has('items') THEN
      arr:=j.get_array('items');
      FOR i IN 0 .. arr.get_size-1 LOOP
        item:=TREAT(arr.get(i) AS JSON_OBJECT_T);
        IF tool='suggest_places_for_activity' THEN
          line_text:=get_text(item,'sector')||', '||get_text(item,'district')||
                     ': '||get_text(item,'zoning_status')||', '||
                     get_text(item,'station_status')||', spare '||
                     get_text(item,'spare_kw_after')||' kW';
        ELSIF tool='what_fits_at_place' THEN
          line_text:=get_text(item,'activity')||': peak '||get_text(item,'peak_kw')||
                     ' kW, '||get_text(item,'zoning_status')||', '||get_text(item,'power_status');
        ELSE
          line_text:=get_text(item,'activity')||': typical '||get_text(item,'typical_kw')||
                     ' kW, peak '||get_text(item,'peak_kw')||' kW';
        END IF;
        out_text:=out_text||CHR(10)||(i+1)||') '||line_text;
      END LOOP;
    END IF;

    IF power_o IS NOT NULL THEN
      out_text:=out_text||CHR(10)||'Details: station '||get_text(power_o,'station')||
                ', status '||get_text(power_o,'station_status')||
                ', loading '||get_text(power_o,'loading_pct')||
                '%, headroom '||get_text(power_o,'headroom_kw')||
                ' kW, safe single load '||get_text(power_o,'safe_single_load_kw')||' kW.';
    END IF;

    IF j.has('notices') THEN
      arr:=j.get_array('notices');
      IF arr.get_size>0 THEN
        out_text:=out_text||CHR(10)||'Please note:';
        FOR i IN 0 .. arr.get_size-1 LOOP
          notice_o:=TREAT(arr.get(i) AS JSON_OBJECT_T);
          out_text:=out_text||CHR(10)||'- '||get_text(notice_o,'message');
        END LOOP;
      END IF;
    END IF;

    IF INSTR(out_text,'{')>0 OR INSTR(out_text,'}')>0 THEN
      RETURN 'I could not format the answer.';
    END IF;
    RETURN out_text;
  EXCEPTION
    WHEN OTHERS THEN
      RETURN 'I could not format the answer.';
  END render;
END pkg_render;
/
SHOW ERRORS
