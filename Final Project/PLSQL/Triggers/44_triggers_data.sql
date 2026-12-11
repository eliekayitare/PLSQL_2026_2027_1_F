SET DEFINE OFF
-- 44_triggers_data.sql : T07 to T11 (defaults, source tags, protection of verified rows, locked history)
CREATE OR REPLACE TRIGGER trg_sector_alias_before
BEFORE INSERT OR UPDATE OF alias_text ON sector_alias
FOR EACH ROW
BEGIN
  :NEW.alias_key := pkg_resolve.norm_key(:NEW.alias_text);
  IF INSERTING THEN
    IF :NEW.alias_id IS NULL THEN
      :NEW.alias_id := seq_sector_alias_id.NEXTVAL;
    END IF;
    IF :NEW.confidence IS NULL THEN
      :NEW.confidence := 'LOW';
    END IF;
  END IF;
END trg_sector_alias_before;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_activity_before
BEFORE INSERT ON activity
FOR EACH ROW
DECLARE
  v_seq NUMBER;
  v_sub NUMBER;
BEGIN
  IF :NEW.activity_id IS NULL THEN
    SELECT seq_activity_guest.NEXTVAL INTO v_seq FROM dual;
    :NEW.activity_id := 'A' || TO_CHAR(v_seq);
  END IF;
  IF :NEW.subcategory_id IS NULL THEN
    SELECT MIN(subcategory_id) INTO v_sub FROM activity_subcategory
     WHERE category_code = :NEW.category_code;
    :NEW.subcategory_id := v_sub;
  END IF;
  IF :NEW.phase IS NULL THEN :NEW.phase := 'single'; END IF;
  IF :NEW.hours_per_day IS NULL THEN :NEW.hours_per_day := 8; END IF;
  IF :NEW.load_profile IS NULL THEN :NEW.load_profile := 'Daytime'; END IF;
END trg_activity_before;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_source_tag_sector_alias
BEFORE INSERT OR UPDATE ON sector_alias
FOR EACH ROW
DECLARE
  v_role VARCHAR2(10);
BEGIN
  v_role := pkg_trg_util.actor_role;
  IF INSERTING THEN
    IF v_role = 'GUEST' THEN
      :NEW.source_tag := 'GUEST_UNVERIFIED';
    ELSIF v_role = 'ADMIN' AND :NEW.source_tag IS NULL THEN
      :NEW.source_tag := 'ADMIN_ADDED';
    END IF;
  ELSIF v_role = 'GUEST' THEN
    :NEW.source_tag := :OLD.source_tag;
  END IF;
END trg_source_tag_sector_alias;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_source_tag_activity
BEFORE INSERT OR UPDATE ON activity
FOR EACH ROW
DECLARE
  v_role VARCHAR2(10);
BEGIN
  v_role := pkg_trg_util.actor_role;
  IF INSERTING THEN
    IF v_role = 'GUEST' THEN
      :NEW.source_tag := 'GUEST_UNVERIFIED';
    ELSIF v_role = 'ADMIN' AND :NEW.source_tag IS NULL THEN
      :NEW.source_tag := 'ADMIN_ADDED';
    END IF;
  ELSIF v_role = 'GUEST' THEN
    :NEW.source_tag := :OLD.source_tag;
  END IF;
END trg_source_tag_activity;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_source_tag_station
BEFORE INSERT OR UPDATE ON station
FOR EACH ROW
DECLARE
  v_role VARCHAR2(10);
BEGIN
  v_role := pkg_trg_util.actor_role;
  IF INSERTING THEN
    IF v_role = 'GUEST' THEN
      :NEW.source_tag := 'GUEST_UNVERIFIED';
    ELSIF v_role = 'ADMIN' AND :NEW.source_tag IS NULL THEN
      :NEW.source_tag := 'ADMIN_ADDED';
    END IF;
  ELSIF v_role = 'GUEST' THEN
    :NEW.source_tag := :OLD.source_tag;
  END IF;
END trg_source_tag_station;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_protect_sector_alias
BEFORE UPDATE OR DELETE ON sector_alias
FOR EACH ROW
BEGIN
  IF pkg_trg_util.actor_role = 'GUEST' THEN
    IF NVL(SUBSTR(:OLD.source_tag, 1, 16), '-') <> 'GUEST_UNVERIFIED' THEN
      pkg_errors.raise_app('E024');
    END IF;
  END IF;
END trg_protect_sector_alias;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_protect_activity
BEFORE UPDATE OR DELETE ON activity
FOR EACH ROW
BEGIN
  IF pkg_trg_util.actor_role = 'GUEST' THEN
    IF NVL(SUBSTR(:OLD.source_tag, 1, 16), '-') <> 'GUEST_UNVERIFIED' THEN
      pkg_errors.raise_app('E024');
    END IF;
  END IF;
END trg_protect_activity;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_protect_sector_zone
BEFORE UPDATE OR DELETE ON sector_zone
FOR EACH ROW
BEGIN
  IF pkg_trg_util.actor_role = 'GUEST' THEN
    pkg_errors.raise_app('E024');
  END IF;
END trg_protect_sector_zone;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_protect_sector_zoning
BEFORE UPDATE OR DELETE ON sector_zoning
FOR EACH ROW
BEGIN
  IF pkg_trg_util.actor_role = 'GUEST' THEN
    IF NVL(SUBSTR(:OLD.source_tag, 1, 16), '-') <> 'GUEST_UNVERIFIED' THEN
      pkg_errors.raise_app('E024');
    END IF;
  END IF;
END trg_protect_sector_zoning;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_protect_zone_rule
BEFORE UPDATE OR DELETE ON zone_rule
FOR EACH ROW
BEGIN
  IF pkg_trg_util.actor_role = 'GUEST' THEN
    pkg_errors.raise_app('E024');
  END IF;
END trg_protect_zone_rule;
/
SHOW ERRORS
CREATE OR REPLACE TRIGGER trg_protect_station
BEFORE UPDATE OR DELETE ON station
FOR EACH ROW
BEGIN
  IF pkg_trg_util.actor_role = 'GUEST' THEN
    IF NVL(SUBSTR(:OLD.source_tag, 1, 16), '-') <> 'GUEST_UNVERIFIED' THEN
      pkg_errors.raise_app('E024');
    END IF;
  END IF;
END trg_protect_station;
/
SHOW ERRORS
-- statement level on purpose: it fires even when the statement touches no row
CREATE OR REPLACE TRIGGER trg_history_locked
BEFORE UPDATE OR DELETE ON change_history
BEGIN
  pkg_errors.raise_app('E026');
END trg_history_locked;
/
SHOW ERRORS