SET DEFINE OFF
-- 43_triggers_audit.sql : T06 audit triggers on the six tracked tables (history rows per E8)
-- Row key text per E9. event_type, contribution_id and note come from the PKG_TRG_UTIL variables.
CREATE OR REPLACE TRIGGER trg_audit_sector_alias
AFTER INSERT OR UPDATE OR DELETE ON sector_alias
FOR EACH ROW
DECLARE
  v_key VARCHAR2(200);
BEGIN
  IF INSERTING THEN
    pkg_trg_util.audit_insert('sector_alias', 'alias_id=' || pkg_trg_util.num_text(:NEW.alias_id));
  ELSIF DELETING THEN
    pkg_trg_util.audit_delete('sector_alias', 'alias_id=' || pkg_trg_util.num_text(:OLD.alias_id));
  ELSE
    v_key := 'alias_id=' || pkg_trg_util.num_text(:OLD.alias_id);
    pkg_trg_util.audit_update('sector_alias', v_key, 'alias_id',
      pkg_trg_util.num_text(:OLD.alias_id), pkg_trg_util.num_text(:NEW.alias_id));
    pkg_trg_util.audit_update('sector_alias', v_key, 'sector_id',
      pkg_trg_util.num_text(:OLD.sector_id), pkg_trg_util.num_text(:NEW.sector_id));
    pkg_trg_util.audit_update('sector_alias', v_key, 'alias_text', :OLD.alias_text, :NEW.alias_text);
    pkg_trg_util.audit_update('sector_alias', v_key, 'alias_key', :OLD.alias_key, :NEW.alias_key);
    pkg_trg_util.audit_update('sector_alias', v_key, 'alias_kind', :OLD.alias_kind, :NEW.alias_kind);
    pkg_trg_util.audit_update('sector_alias', v_key, 'confidence', :OLD.confidence, :NEW.confidence);
    pkg_trg_util.audit_update('sector_alias', v_key, 'source_tag', :OLD.source_tag, :NEW.source_tag);
  END IF;
END trg_audit_sector_alias;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_audit_activity
AFTER INSERT OR UPDATE OR DELETE ON activity
FOR EACH ROW
DECLARE
  v_key VARCHAR2(200);
BEGIN
  IF INSERTING THEN
    pkg_trg_util.audit_insert('activity', 'activity_id=' || :NEW.activity_id);
  ELSIF DELETING THEN
    pkg_trg_util.audit_delete('activity', 'activity_id=' || :OLD.activity_id);
  ELSE
    v_key := 'activity_id=' || :OLD.activity_id;
    pkg_trg_util.audit_update('activity', v_key, 'activity_id', :OLD.activity_id, :NEW.activity_id);
    pkg_trg_util.audit_update('activity', v_key, 'activity_name', :OLD.activity_name, :NEW.activity_name);
    pkg_trg_util.audit_update('activity', v_key, 'category_code', :OLD.category_code, :NEW.category_code);
    pkg_trg_util.audit_update('activity', v_key, 'subcategory_id',
      pkg_trg_util.num_text(:OLD.subcategory_id), pkg_trg_util.num_text(:NEW.subcategory_id));
    pkg_trg_util.audit_update('activity', v_key, 'scale_code', :OLD.scale_code, :NEW.scale_code);
    pkg_trg_util.audit_update('activity', v_key, 'min_kw',
      pkg_trg_util.num_text(:OLD.min_kw), pkg_trg_util.num_text(:NEW.min_kw));
    pkg_trg_util.audit_update('activity', v_key, 'typical_kw',
      pkg_trg_util.num_text(:OLD.typical_kw), pkg_trg_util.num_text(:NEW.typical_kw));
    pkg_trg_util.audit_update('activity', v_key, 'peak_kw',
      pkg_trg_util.num_text(:OLD.peak_kw), pkg_trg_util.num_text(:NEW.peak_kw));
    pkg_trg_util.audit_update('activity', v_key, 'phase', :OLD.phase, :NEW.phase);
    pkg_trg_util.audit_update('activity', v_key, 'hours_per_day',
      pkg_trg_util.num_text(:OLD.hours_per_day), pkg_trg_util.num_text(:NEW.hours_per_day));
    pkg_trg_util.audit_update('activity', v_key, 'load_profile', :OLD.load_profile, :NEW.load_profile);
    pkg_trg_util.audit_update('activity', v_key, 'zoning_group_code', :OLD.zoning_group_code, :NEW.zoning_group_code);
    pkg_trg_util.audit_update('activity', v_key, 'notes', :OLD.notes, :NEW.notes);
    pkg_trg_util.audit_update('activity', v_key, 'source_tag', :OLD.source_tag, :NEW.source_tag);
  END IF;
END trg_audit_activity;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_audit_sector_zone
AFTER INSERT OR UPDATE OR DELETE ON sector_zone
FOR EACH ROW
DECLARE
  v_key VARCHAR2(200);
BEGIN
  IF INSERTING THEN
    pkg_trg_util.audit_insert('sector_zone',
      'sector_id=' || pkg_trg_util.num_text(:NEW.sector_id) || ';zone_code=' || :NEW.zone_code);
  ELSIF DELETING THEN
    pkg_trg_util.audit_delete('sector_zone',
      'sector_id=' || pkg_trg_util.num_text(:OLD.sector_id) || ';zone_code=' || :OLD.zone_code);
  ELSE
    v_key := 'sector_id=' || pkg_trg_util.num_text(:OLD.sector_id) || ';zone_code=' || :OLD.zone_code;
    pkg_trg_util.audit_update('sector_zone', v_key, 'sector_id',
      pkg_trg_util.num_text(:OLD.sector_id), pkg_trg_util.num_text(:NEW.sector_id));
    pkg_trg_util.audit_update('sector_zone', v_key, 'zone_code', :OLD.zone_code, :NEW.zone_code);
    pkg_trg_util.audit_update('sector_zone', v_key, 'is_dominant', :OLD.is_dominant, :NEW.is_dominant);
  END IF;
END trg_audit_sector_zone;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_audit_sector_zoning
AFTER INSERT OR UPDATE OR DELETE ON sector_zoning
FOR EACH ROW
DECLARE
  v_key VARCHAR2(200);
BEGIN
  IF INSERTING THEN
    pkg_trg_util.audit_insert('sector_zoning', 'sector_id=' || pkg_trg_util.num_text(:NEW.sector_id));
  ELSIF DELETING THEN
    pkg_trg_util.audit_delete('sector_zoning', 'sector_id=' || pkg_trg_util.num_text(:OLD.sector_id));
  ELSE
    v_key := 'sector_id=' || pkg_trg_util.num_text(:OLD.sector_id);
    pkg_trg_util.audit_update('sector_zoning', v_key, 'sector_id',
      pkg_trg_util.num_text(:OLD.sector_id), pkg_trg_util.num_text(:NEW.sector_id));
    pkg_trg_util.audit_update('sector_zoning', v_key, 'dominant_zone_code',
      :OLD.dominant_zone_code, :NEW.dominant_zone_code);
    pkg_trg_util.audit_update('sector_zoning', v_key, 'basis', :OLD.basis, :NEW.basis);
    pkg_trg_util.audit_update('sector_zoning', v_key, 'confidence', :OLD.confidence, :NEW.confidence);
    pkg_trg_util.audit_update('sector_zoning', v_key, 'source_tag', :OLD.source_tag, :NEW.source_tag);
  END IF;
END trg_audit_sector_zoning;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_audit_zone_rule
AFTER INSERT OR UPDATE OR DELETE ON zone_rule
FOR EACH ROW
DECLARE
  v_key VARCHAR2(200);
BEGIN
  IF INSERTING THEN
    pkg_trg_util.audit_insert('zone_rule', 'rule_id=' || pkg_trg_util.num_text(:NEW.rule_id));
  ELSIF DELETING THEN
    pkg_trg_util.audit_delete('zone_rule', 'rule_id=' || pkg_trg_util.num_text(:OLD.rule_id));
  ELSE
    v_key := 'rule_id=' || pkg_trg_util.num_text(:OLD.rule_id);
    pkg_trg_util.audit_update('zone_rule', v_key, 'rule_id',
      pkg_trg_util.num_text(:OLD.rule_id), pkg_trg_util.num_text(:NEW.rule_id));
    pkg_trg_util.audit_update('zone_rule', v_key, 'zone_code', :OLD.zone_code, :NEW.zone_code);
    pkg_trg_util.audit_update('zone_rule', v_key, 'zoning_group_code', :OLD.zoning_group_code, :NEW.zoning_group_code);
    pkg_trg_util.audit_update('zone_rule', v_key, 'rule_status', :OLD.rule_status, :NEW.rule_status);
    pkg_trg_util.audit_update('zone_rule', v_key, 'condition_text', :OLD.condition_text, :NEW.condition_text);
    pkg_trg_util.audit_update('zone_rule', v_key, 'evidence_level', :OLD.evidence_level, :NEW.evidence_level);
    pkg_trg_util.audit_update('zone_rule', v_key, 'source_note', :OLD.source_note, :NEW.source_note);
  END IF;
END trg_audit_zone_rule;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_audit_station
AFTER INSERT OR UPDATE OR DELETE ON station
FOR EACH ROW
DECLARE
  v_key VARCHAR2(200);
BEGIN
  IF INSERTING THEN
    pkg_trg_util.audit_insert('station', 'station_id=' || pkg_trg_util.num_text(:NEW.station_id));
  ELSIF DELETING THEN
    pkg_trg_util.audit_delete('station', 'station_id=' || pkg_trg_util.num_text(:OLD.station_id));
  ELSE
    v_key := 'station_id=' || pkg_trg_util.num_text(:OLD.station_id);
    pkg_trg_util.audit_update('station', v_key, 'station_id',
      pkg_trg_util.num_text(:OLD.station_id), pkg_trg_util.num_text(:NEW.station_id));
    pkg_trg_util.audit_update('station', v_key, 'station_name', :OLD.station_name, :NEW.station_name);
    pkg_trg_util.audit_update('station', v_key, 'station_type', :OLD.station_type, :NEW.station_type);
    pkg_trg_util.audit_update('station', v_key, 'country', :OLD.country, :NEW.country);
    pkg_trg_util.audit_update('station', v_key, 'station_status', :OLD.station_status, :NEW.station_status);
    pkg_trg_util.audit_update('station', v_key, 'lon',
      pkg_trg_util.num_text(:OLD.lon), pkg_trg_util.num_text(:NEW.lon));
    pkg_trg_util.audit_update('station', v_key, 'lat',
      pkg_trg_util.num_text(:OLD.lat), pkg_trg_util.num_text(:NEW.lat));
    pkg_trg_util.audit_update('station', v_key, 'highest_kv_existing',
      pkg_trg_util.num_text(:OLD.highest_kv_existing), pkg_trg_util.num_text(:NEW.highest_kv_existing));
    pkg_trg_util.audit_update('station', v_key, 'position_confidence',
      :OLD.position_confidence, :NEW.position_confidence);
    pkg_trg_util.audit_update('station', v_key, 'position_note', :OLD.position_note, :NEW.position_note);
    pkg_trg_util.audit_update('station', v_key, 'current_place_name',
      :OLD.current_place_name, :NEW.current_place_name);
    pkg_trg_util.audit_update('station', v_key, 'source_tag', :OLD.source_tag, :NEW.source_tag);
  END IF;
END trg_audit_station;
/
SHOW ERRORS