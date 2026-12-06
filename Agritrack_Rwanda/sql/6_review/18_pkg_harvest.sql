/* =====================================================================
   AgriTrack Rwanda - 18_pkg_harvest.sql
   Package PKG_HARVEST: what the "Data entry" page of the website calls.
   The "cashier" for harvests:
     - looks up farmers, plots, crops and harvests
     - adds a harvest, changes its kilograms, deletes it
   It checks the ROLE itself; the TRIGGERS (file 16) then check the
   district, set the status (DATA_ENTRY -> PENDING), compute the yield,
   raise alerts and keep the farmer total. Every change goes to the
   history (file 15).
   Run as: AGRITRACK on XEPDB1  (F5) - after 16
   ===================================================================== */

CREATE OR REPLACE PACKAGE pkg_harvest AS

  -- ---------- look-ups (result sets for the web page) ----------
  -- a few farmers of my district, to start from
  FUNCTION my_farmers RETURN SYS_REFCURSOR;
  -- the 30 districts, for the district drop-down
  FUNCTION district_list RETURN SYS_REFCURSOR;
  -- a few farmers of a chosen district
  -- (a DATA_ENTRY user choosing another district is refused)
  FUNCTION district_farmers (p_district_id IN NUMBER) RETURN SYS_REFCURSOR;
  -- one farmer by segment number + farmer number
  FUNCTION find_farmer (p_segment_id IN NUMBER, p_farmer_no IN NUMBER) RETURN SYS_REFCURSOR;
  -- the plots of a farmer
  FUNCTION farmer_plots (p_farmer_id IN NUMBER) RETURN SYS_REFCURSOR;
  -- the harvests of a farmer (all plots)
  FUNCTION farmer_harvests (p_farmer_id IN NUMBER) RETURN SYS_REFCURSOR;
  -- all crops, for the drop-down list
  FUNCTION crop_list RETURN SYS_REFCURSOR;
  -- harvests waiting for a supervisor in my district
  FUNCTION pending_harvests RETURN SYS_REFCURSOR;
  -- harvests a supervisor rejected, with the reason (to fix)
  FUNCTION rejected_harvests RETURN SYS_REFCURSOR;

  -- ---------- changes ----------
  -- returns the new harvest_id
  FUNCTION add_harvest (p_plot_id       IN NUMBER,
                        p_crop_id       IN NUMBER,
                        p_qty_kg        IN NUMBER,
                        p_unit          IN VARCHAR2 DEFAULT 'Kg',
                        p_seed_type     IN VARCHAR2 DEFAULT NULL,
                        p_sowing_period IN VARCHAR2 DEFAULT NULL,
                        p_interview     IN DATE     DEFAULT TRUNC(SYSDATE)) RETURN NUMBER;

  PROCEDURE update_qty     (p_harvest_id IN NUMBER, p_qty_kg IN NUMBER);
  PROCEDURE delete_harvest (p_harvest_id IN NUMBER);

END pkg_harvest;
/

CREATE OR REPLACE PACKAGE BODY pkg_harvest AS

  c_editors CONSTANT VARCHAR2(40) := 'ADMIN,DATA_ENTRY';
  c_readers CONSTANT VARCHAR2(40) := 'ADMIN,DATA_ENTRY,SUPERVISOR';

  -- ------------------------------------------------------------------
  FUNCTION my_farmers RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role(c_readers, 'look up farmers');
    OPEN c FOR
      SELECT f.farmer_id, f.segment_id, f.farmer_no, d.district_name,
             f.sex, f.age, f.farmer_type,
             (SELECT COUNT(*) FROM farm_plot p WHERE p.farmer_id = f.farmer_id) AS plots
      FROM   farmer   f
      JOIN   segment  s ON s.segment_id  = f.segment_id
      JOIN   district d ON d.district_id = s.district_id
      WHERE  s.district_id = NVL(pkg_security.get_district, s.district_id)   -- DATA_ENTRY: own district
      ORDER  BY f.segment_id, f.farmer_no
      FETCH  FIRST 12 ROWS ONLY;
    RETURN c;
  END my_farmers;

  -- ------------------------------------------------------------------
  FUNCTION district_list RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_login;
    OPEN c FOR
      SELECT d.district_id, d.district_name, p.province_name
      FROM   district d JOIN province p ON p.province_id = d.province_id
      ORDER  BY p.province_id, d.district_name;
    RETURN c;
  END district_list;

  -- ------------------------------------------------------------------
  FUNCTION district_farmers (p_district_id IN NUMBER) RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role(c_readers, 'look up farmers');
    pkg_security.require_district(p_district_id, 'look up farmers');    -- the district check
    OPEN c FOR
      SELECT f.farmer_id, f.segment_id, f.farmer_no, d.district_name,
             f.sex, f.age, f.farmer_type,
             (SELECT COUNT(*) FROM farm_plot p WHERE p.farmer_id = f.farmer_id) AS plots
      FROM   farmer   f
      JOIN   segment  s ON s.segment_id  = f.segment_id
      JOIN   district d ON d.district_id = s.district_id
      WHERE  s.district_id = p_district_id
      ORDER  BY f.segment_id, f.farmer_no
      FETCH  FIRST 12 ROWS ONLY;
    RETURN c;
  END district_farmers;

  -- ------------------------------------------------------------------
  FUNCTION find_farmer (p_segment_id IN NUMBER, p_farmer_no IN NUMBER) RETURN SYS_REFCURSOR IS
    c          SYS_REFCURSOR;
    v_district NUMBER;
  BEGIN
    pkg_security.require_role(c_readers, 'look up farmers');

    BEGIN
      SELECT s.district_id INTO v_district
      FROM   farmer f JOIN segment s ON s.segment_id = f.segment_id
      WHERE  f.segment_id = p_segment_id AND f.farmer_no = p_farmer_no;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        pkg_errors.raise_error(pkg_errors.c_not_found,
                               'no farmer ' || p_farmer_no || ' in segment ' || p_segment_id);
    END;
    pkg_security.require_district(v_district, 'look up farmers');

    OPEN c FOR
      SELECT f.farmer_id, f.segment_id, f.farmer_no, d.district_name, s.stratum,
             f.sex, f.age, f.farmer_type, f.total_harvest_kg
      FROM   farmer   f
      JOIN   segment  s ON s.segment_id  = f.segment_id
      JOIN   district d ON d.district_id = s.district_id
      WHERE  f.segment_id = p_segment_id AND f.farmer_no = p_farmer_no;
    RETURN c;
  END find_farmer;

  -- ------------------------------------------------------------------
  FUNCTION farmer_plots (p_farmer_id IN NUMBER) RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role(c_readers, 'look up plots');
    pkg_security.require_district(pkg_rules.district_of_farmer(p_farmer_id), 'look up plots');
    OPEN c FOR
      SELECT farm_plot_id, plot_no, area_sqm, irrigated
      FROM   farm_plot
      WHERE  farmer_id = p_farmer_id
      ORDER  BY plot_no;
    RETURN c;
  END farmer_plots;

  -- ------------------------------------------------------------------
  FUNCTION farmer_harvests (p_farmer_id IN NUMBER) RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role(c_readers, 'look up harvests');
    pkg_security.require_district(pkg_rules.district_of_farmer(p_farmer_id), 'look up harvests');
    OPEN c FOR
      SELECT h.harvest_id, p.plot_no, c.crop_name, h.qty_kg, h.yield_t_ha,
             c.max_yield_t_ha, h.status
      FROM   harvest   h
      JOIN   farm_plot p ON p.farm_plot_id = h.farm_plot_id
      JOIN   crop      c ON c.crop_id      = h.crop_id
      WHERE  p.farmer_id = p_farmer_id
      ORDER  BY p.plot_no, c.crop_name;
    RETURN c;
  END farmer_harvests;

  -- ------------------------------------------------------------------
  FUNCTION crop_list RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_login;
    OPEN c FOR
      SELECT crop_id, crop_name FROM crop ORDER BY crop_name;
    RETURN c;
  END crop_list;

  -- ------------------------------------------------------------------
  FUNCTION pending_harvests RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role(c_readers, 'see pending harvests');
    OPEN c FOR
      SELECT h.harvest_id, f.segment_id, f.farmer_no, p.plot_no, c.crop_name,
             h.qty_kg, h.yield_t_ha, d.district_name
      FROM   harvest   h
      JOIN   farm_plot p ON p.farm_plot_id = h.farm_plot_id
      JOIN   farmer    f ON f.farmer_id    = p.farmer_id
      JOIN   segment   s ON s.segment_id   = f.segment_id
      JOIN   district  d ON d.district_id  = s.district_id
      JOIN   crop      c ON c.crop_id      = h.crop_id
      WHERE  h.status = 'PENDING'
      AND    s.district_id = NVL(pkg_security.get_district, s.district_id)
      ORDER  BY h.harvest_id DESC
      FETCH  FIRST 20 ROWS ONLY;
    RETURN c;
  END pending_harvests;

  -- ------------------------------------------------------------------
  FUNCTION rejected_harvests RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role(c_readers, 'see rejected harvests');
    OPEN c FOR
      SELECT h.harvest_id, f.segment_id, f.farmer_no, p.plot_no, c.crop_name,
             h.qty_kg, h.status, a.message, a.review_note,
             u.username AS rejected_by, TO_CHAR(a.reviewed_at, 'YYYY-MM-DD HH24:MI') AS rejected_at
      FROM   data_alert a
      JOIN   app_user   u ON u.user_id      = a.reviewed_by
      JOIN   harvest    h ON 'harvest_id=' || h.harvest_id = a.record_key
      JOIN   farm_plot  p ON p.farm_plot_id = h.farm_plot_id
      JOIN   farmer     f ON f.farmer_id    = p.farmer_id
      JOIN   segment    s ON s.segment_id   = f.segment_id
      JOIN   crop       c ON c.crop_id      = h.crop_id
      WHERE  a.table_name = 'HARVEST'
      AND    a.status = 'REJECTED'
      AND    h.status <> 'LOCKED'
      AND    s.district_id = NVL(pkg_security.get_district, s.district_id)
      ORDER  BY a.reviewed_at DESC
      FETCH  FIRST 20 ROWS ONLY;
    RETURN c;
  END rejected_harvests;

  -- ------------------------------------------------------------------
  FUNCTION add_harvest (p_plot_id       IN NUMBER,
                        p_crop_id       IN NUMBER,
                        p_qty_kg        IN NUMBER,
                        p_unit          IN VARCHAR2 DEFAULT 'Kg',
                        p_seed_type     IN VARCHAR2 DEFAULT NULL,
                        p_sowing_period IN VARCHAR2 DEFAULT NULL,
                        p_interview     IN DATE     DEFAULT TRUNC(SYSDATE)) RETURN NUMBER IS
    v_id     harvest.harvest_id%TYPE;
    v_season season.season_id%TYPE;
    v_dummy  NUMBER;
  BEGIN
    pkg_security.require_role(c_editors, 'add harvests');

    -- clear checks before Oracle's own constraints, with plain messages
    IF p_qty_kg IS NOT NULL AND p_qty_kg < 0 THEN
      pkg_errors.raise_error(pkg_errors.c_invalid_value, 'the harvest cannot be negative');
    END IF;
    BEGIN
      SELECT 1 INTO v_dummy FROM farm_plot WHERE farm_plot_id = p_plot_id;
      SELECT 1 INTO v_dummy FROM crop      WHERE crop_id      = p_crop_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        pkg_errors.raise_error(pkg_errors.c_not_found, 'plot or crop');
    END;

    SELECT MAX(season_id) INTO v_season FROM season WHERE status = 'OPEN';
    IF v_season IS NULL THEN
      pkg_errors.raise_error(pkg_errors.c_rule_broken, 'no season is open');
    END IF;

    BEGIN
      INSERT INTO harvest (farm_plot_id, crop_id, season_id, seed_type, sowing_period,
                           harvest_unit, qty_kg, interview_date)
      VALUES (p_plot_id, p_crop_id, v_season, p_seed_type, p_sowing_period,
              p_unit, p_qty_kg, p_interview)
      RETURNING harvest_id INTO v_id;
    EXCEPTION
      WHEN DUP_VAL_ON_INDEX THEN
        pkg_errors.raise_error(pkg_errors.c_duplicate,
                               'this crop is already recorded on this plot for this season - change it instead');
    END;

    COMMIT;
    RETURN v_id;
  END add_harvest;

  -- ------------------------------------------------------------------
  PROCEDURE update_qty (p_harvest_id IN NUMBER, p_qty_kg IN NUMBER) IS
  BEGIN
    pkg_security.require_role(c_editors, 'change harvests');
    IF p_qty_kg IS NOT NULL AND p_qty_kg < 0 THEN
      pkg_errors.raise_error(pkg_errors.c_invalid_value, 'the harvest cannot be negative');
    END IF;

    UPDATE harvest SET qty_kg = p_qty_kg WHERE harvest_id = p_harvest_id;
    IF SQL%ROWCOUNT = 0 THEN
      pkg_errors.raise_error(pkg_errors.c_not_found, 'harvest ' || p_harvest_id);
    END IF;
    COMMIT;
  END update_qty;

  -- ------------------------------------------------------------------
  PROCEDURE delete_harvest (p_harvest_id IN NUMBER) IS
  BEGIN
    pkg_security.require_role(c_editors, 'delete harvests');
    DELETE FROM harvest WHERE harvest_id = p_harvest_id;
    IF SQL%ROWCOUNT = 0 THEN
      pkg_errors.raise_error(pkg_errors.c_not_found, 'harvest ' || p_harvest_id);
    END IF;
    COMMIT;
  END delete_harvest;

END pkg_harvest;
/

SHOW ERRORS PACKAGE BODY pkg_harvest

GRANT EXECUTE ON pkg_harvest TO agritrack_web;

-- ---------------------------------------------------------------------
-- Quick test (rolled back): claudine adds a harvest in Musanze
--   expected: new harvest, status PENDING (set by the trigger)
-- ---------------------------------------------------------------------
SET SERVEROUTPUT ON
DECLARE
  v_plot   NUMBER;
  v_crop   NUMBER;
  v_id     NUMBER;
  v_status VARCHAR2(10);
BEGIN
  pkg_security.login('claudine', 'Entry#2026');

  -- a Musanze plot, and a crop not yet on that plot
  SELECT MIN(p.farm_plot_id) INTO v_plot
  FROM   farm_plot p JOIN farmer f ON f.farmer_id = p.farmer_id
  JOIN   segment s ON s.segment_id = f.segment_id
  WHERE  s.district_id = 43;
  SELECT MIN(crop_id) INTO v_crop FROM crop c
  WHERE  NOT EXISTS (SELECT 1 FROM harvest h WHERE h.farm_plot_id = v_plot AND h.crop_id = c.crop_id)
  AND    max_yield_t_ha IS NOT NULL;

  v_id := pkg_harvest.add_harvest(v_plot, v_crop, 50);
  SELECT status INTO v_status FROM harvest WHERE harvest_id = v_id;
  DBMS_OUTPUT.PUT_LINE('claudine added harvest ' || v_id || ' on plot ' || v_plot ||
                       ' - status ' || v_status);

  pkg_harvest.delete_harvest(v_id);     -- clean up the test
  DBMS_OUTPUT.PUT_LINE('test harvest deleted again');
  pkg_security.logout;
END;
/