SET DEFINE OFF
-- 60_answer_template.sql
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE answer_template CASCADE CONSTRAINTS PURGE';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE <> -942 THEN RAISE; END IF;
END;
/
CREATE TABLE answer_template (
  template_id NUMBER(10) NOT NULL,
  tool_name VARCHAR2(60 CHAR) NOT NULL,
  variant VARCHAR2(20 CHAR) NOT NULL,
  body VARCHAR2(2000 CHAR) NOT NULL,
  CONSTRAINT pk_answer_template PRIMARY KEY (template_id),
  CONSTRAINT uq_answer_template UNIQUE (tool_name, variant)
);
MERGE INTO answer_template t
USING (
  SELECT 1 template_id,'check_activity_at_place' tool_name,'YES' variant,
         'Yes. {activity.activity} can be done in {place.sector} ({place.district}). {zoning.status}. {power.detail}' body FROM dual UNION ALL
  SELECT 2,'check_activity_at_place','NO','No. {activity.activity} should not go in {place.sector} ({place.district}) because {first_blocking_reason}.' FROM dual UNION ALL
  SELECT 3,'check_activity_at_place','CONDITIONAL','Yes, under a condition. {condition}.' FROM dual UNION ALL
  SELECT 4,'check_power_at_place','YES','Yes. The requested {power.requested_kw} kW fits in {place.sector} ({place.district}).' FROM dual UNION ALL
  SELECT 5,'check_power_at_place','NO','No. The requested {power.requested_kw} kW does not fit in {place.sector} ({place.district}).' FROM dual UNION ALL
  SELECT 6,'check_power_at_place','CONDITIONAL','Yes, under a condition. {condition}.' FROM dual UNION ALL
  SELECT 7,'suggest_places_for_activity','HEADER','Here are suggested places for {activity.activity}.' FROM dual UNION ALL
  SELECT 8,'suggest_places_for_activity','ITEM','{place.sector}, {place.district}: {zoning.status}, {station.station_status}, spare {spare_kw_after} kW.' FROM dual UNION ALL
  SELECT 9,'what_fits_at_place','HEADER','Activities that may fit in {place.sector} ({place.district}).' FROM dual UNION ALL
  SELECT 10,'what_fits_at_place','ITEM','{activity.activity}: peak {activity.peak_kw} kW, {zoning.status}, {power_status}.' FROM dual UNION ALL
  SELECT 11,'find_activity','HEADER','Matching activities.' FROM dual UNION ALL
  SELECT 12,'find_activity','ITEM','{activity.activity}: typical {activity.typical_kw} kW, peak {activity.peak_kw} kW.' FROM dual UNION ALL
  SELECT 13,'area_outage_risk','BODY','{risk_text}' FROM dual UNION ALL
  SELECT 14,'explain_result','BODY','This result used {original_tool}.' FROM dual UNION ALL
  SELECT 15,'*','ERROR','{message} {hint}' FROM dual
) s
ON (t.template_id = s.template_id)
WHEN MATCHED THEN UPDATE SET t.tool_name=s.tool_name,t.variant=s.variant,t.body=s.body
WHEN NOT MATCHED THEN INSERT (template_id,tool_name,variant,body)
VALUES (s.template_id,s.tool_name,s.variant,s.body);
COMMIT;

-- Closed placeholder paths: place.sector, place.district, activity.activity,
-- activity.peak_kw, power.requested_kw, power.station, power.station_status,
-- power.loading_pct, power.headroom_kw, power.safe_single_load_kw,
-- zoning.status, zoning.condition, risk_text, message, hint,
-- first_blocking_reason, condition, spare_kw_after, power_status.
