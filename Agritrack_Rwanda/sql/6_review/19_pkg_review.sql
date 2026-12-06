/* =====================================================================
   AgriTrack Rwanda - 19_pkg_review.sql
   Package PKG_REVIEW: what the "Review & alerts" page calls.
   The supervisor's desk:
     - harvests waiting (PENDING)      -> approve
     - harvests checked (APPROVED)     -> lock, or send back to PENDING
     - harvests validated (LOCKED)     -> unlock (ADMIN only, with a reason)
     - open alerts                     -> accept or reject
   The status flow itself is enforced by the triggers (file 16);
   every change is written to the history (file 15).
   ===================================================================== */

CREATE OR REPLACE PACKAGE pkg_review AS

  -- ---------- lists for the page ----------
  FUNCTION pending_harvests  RETURN SYS_REFCURSOR;   -- waiting for approval
  FUNCTION approved_harvests RETURN SYS_REFCURSOR;   -- checked by people, can be locked
  FUNCTION locked_harvests   RETURN SYS_REFCURSOR;   -- validated, ADMIN may unlock
  FUNCTION open_alerts       RETURN SYS_REFCURSOR;   -- suspicious records
  FUNCTION refused_attempts  RETURN SYS_REFCURSOR;   -- people who tried something not allowed (last 7 days, no wrong passwords)

  -- ---------- decisions ----------
  PROCEDURE approve_harvest (p_harvest_id IN NUMBER);
  PROCEDURE lock_harvest    (p_harvest_id IN NUMBER);
  PROCEDURE send_back       (p_harvest_id IN NUMBER);
  PROCEDURE unlock_harvest  (p_harvest_id IN NUMBER, p_reason IN VARCHAR2);
  -- p_decision: 'APPROVED' (the value is right) or 'REJECTED' (it is wrong)
  PROCEDURE review_alert (p_alert_id IN NUMBER, p_decision IN VARCHAR2);

END pkg_review;
/

CREATE OR REPLACE PACKAGE BODY pkg_review AS

  c_reviewers CONSTANT VARCHAR2(30) := 'ADMIN,SUPERVISOR';

  -- one harvest list with "who touched it last", used by the 3 lists
  FUNCTION harvest_list (p_status IN VARCHAR2, p_people_only IN BOOLEAN) RETURN SYS_REFCURSOR IS
    c        SYS_REFCURSOR;
    v_people NUMBER := CASE WHEN p_people_only THEN 1 ELSE 0 END;
  BEGIN
    OPEN c FOR
      SELECT * FROM (
        SELECT h.harvest_id, f.segment_id, f.farmer_no, p.plot_no, cr.crop_name,
               h.qty_kg, h.yield_t_ha, cr.max_yield_t_ha, d.district_name, h.status,
               (SELECT u.username || ' (' || a.role_name || ')'
                FROM   audit_history a JOIN app_user u ON u.user_id = a.user_id
                WHERE  a.table_name = 'HARVEST' AND a.record_key = 'harvest_id=' || h.harvest_id
                ORDER  BY a.audit_id DESC FETCH FIRST 1 ROWS ONLY)                    AS last_by,
               (SELECT MAX(a.changed_at)
                FROM   audit_history a
                WHERE  a.table_name = 'HARVEST' AND a.record_key = 'harvest_id=' || h.harvest_id) AS last_at
        FROM   harvest   h
        JOIN   farm_plot p ON p.farm_plot_id = h.farm_plot_id
        JOIN   farmer    f ON f.farmer_id    = p.farmer_id
        JOIN   segment   s ON s.segment_id   = f.segment_id
        JOIN   district  d ON d.district_id  = s.district_id
        JOIN   crop      cr ON cr.crop_id    = h.crop_id
        WHERE  h.status = p_status
      )
      WHERE  v_people = 0 OR last_at IS NOT NULL       -- only records people have worked on
      ORDER  BY last_at DESC NULLS LAST, harvest_id DESC
      FETCH  FIRST 25 ROWS ONLY;
    RETURN c;
  END harvest_list;

  FUNCTION pending_harvests RETURN SYS_REFCURSOR IS
  BEGIN
    pkg_security.require_role(c_reviewers, 'review harvests');
    RETURN harvest_list('PENDING', FALSE);
  END pending_harvests;

  FUNCTION approved_harvests RETURN SYS_REFCURSOR IS
  BEGIN
    pkg_security.require_role(c_reviewers, 'review harvests');
    RETURN harvest_list('APPROVED', TRUE);
  END approved_harvests;

  FUNCTION locked_harvests RETURN SYS_REFCURSOR IS
  BEGIN
    pkg_security.require_role(c_reviewers, 'review harvests');
    RETURN harvest_list('LOCKED', TRUE);
  END locked_harvests;

  -- ------------------------------------------------------------------
  FUNCTION open_alerts RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role(c_reviewers, 'review alerts');
    OPEN c FOR
      SELECT alert_id, table_name, record_key, rule_code, message,
             TO_CHAR(created_at, 'YYYY-MM-DD HH24:MI') AS created
      FROM   data_alert
      WHERE  status = 'OPEN'
      ORDER  BY alert_id DESC;
    RETURN c;
  END open_alerts;

  -- ------------------------------------------------------------------
  FUNCTION refused_attempts RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role(c_reviewers, 'see refused attempts');
    OPEN c FOR
      SELECT u.username, a.role_name, a.reason,
             TO_CHAR(a.changed_at, 'YYYY-MM-DD HH24:MI') AS at_time
      FROM   audit_history a
      JOIN   app_user u ON u.user_id = a.user_id
      WHERE  a.action = 'DENIED'
      AND    a.reason <> 'Login refused: wrong password'     -- typing mistakes are not shown
      AND    a.changed_at > SYSTIMESTAMP - INTERVAL '7' DAY
      ORDER  BY a.audit_id DESC
      FETCH  FIRST 30 ROWS ONLY;
    RETURN c;
  END refused_attempts;

  -- ------------------------------------------------------------------
  -- the status change; the trigger refuses anything outside the flow
  PROCEDURE set_status (p_harvest_id IN NUMBER, p_status IN VARCHAR2, p_action IN VARCHAR2) IS
  BEGIN
    pkg_security.require_role(c_reviewers, p_action);
    UPDATE harvest SET status = p_status WHERE harvest_id = p_harvest_id;
    IF SQL%ROWCOUNT = 0 THEN
      pkg_errors.raise_error(pkg_errors.c_not_found, 'harvest ' || p_harvest_id);
    END IF;
  END set_status;

  -- close the open alerts of a harvest with a decision
  PROCEDURE close_alerts (p_harvest_id IN NUMBER, p_decision IN VARCHAR2) IS
  BEGIN
    UPDATE data_alert
    SET    status = p_decision                        -- reviewer + time: trigger 12
    WHERE  table_name = 'HARVEST'
    AND    record_key = 'harvest_id=' || p_harvest_id
    AND    status = 'OPEN';
  END close_alerts;

  PROCEDURE approve_harvest (p_harvest_id IN NUMBER) IS
  BEGIN
    set_status(p_harvest_id, 'APPROVED', 'approve harvests');
    close_alerts(p_harvest_id, 'APPROVED');           -- the value was checked: accepted
    COMMIT;
  END approve_harvest;

  PROCEDURE lock_harvest (p_harvest_id IN NUMBER) IS
  BEGIN
    set_status(p_harvest_id, 'LOCKED', 'lock harvests');
    COMMIT;
  END lock_harvest;

  PROCEDURE send_back       (p_harvest_id IN NUMBER) IS
  BEGIN
    set_status(p_harvest_id, 'PENDING', 'send harvests back');
    COMMIT;
  END send_back;

  PROCEDURE unlock_harvest (p_harvest_id IN NUMBER, p_reason IN VARCHAR2) IS
  BEGIN
    pkg_security.require_role('ADMIN', 'unlock harvests');
    IF TRIM(p_reason) IS NULL OR LENGTH(TRIM(p_reason)) < 10 THEN
      pkg_errors.raise_error(pkg_errors.c_invalid_value,
                             'write a reason of at least 10 characters to unlock a record');
    END IF;
    pkg_audit.set_reason(TRIM(p_reason));             -- checked by trigger 5, saved in the history
    set_status(p_harvest_id, 'APPROVED', 'unlock harvests');
    COMMIT;
  END unlock_harvest;

  -- ------------------------------------------------------------------
  PROCEDURE review_alert (p_alert_id IN NUMBER, p_decision IN VARCHAR2) IS
  BEGIN
    pkg_security.require_role(c_reviewers, 'review alerts');
    IF UPPER(p_decision) NOT IN ('APPROVED', 'REJECTED') THEN
      pkg_errors.raise_error(pkg_errors.c_invalid_value, 'decision must be APPROVED or REJECTED');
    END IF;
    UPDATE data_alert SET status = UPPER(p_decision) WHERE alert_id = p_alert_id;
    IF SQL%ROWCOUNT = 0 THEN
      pkg_errors.raise_error(pkg_errors.c_not_found, 'alert ' || p_alert_id);
    END IF;
    COMMIT;
  END review_alert;

END pkg_review;
/

SHOW ERRORS PACKAGE BODY pkg_review

GRANT EXECUTE ON pkg_review TO agritrack_web;

-- ---------------------------------------------------------------------
-- Quick look (nothing is changed): what eric would see
-- ---------------------------------------------------------------------
SET SERVEROUTPUT ON
DECLARE
  c        SYS_REFCURSOR;
  v_n      PLS_INTEGER := 0;
  v_id NUMBER; v_seg NUMBER; v_fno NUMBER; v_plot NUMBER; v_crop VARCHAR2(80);
  v_kg NUMBER; v_y NUMBER; v_max NUMBER; v_dist VARCHAR2(30); v_st VARCHAR2(10);
  v_by VARCHAR2(60); v_at TIMESTAMP;
BEGIN
  pkg_security.login('eric', 'Super#2026');
  c := pkg_review.pending_harvests;
  LOOP
    FETCH c INTO v_id, v_seg, v_fno, v_plot, v_crop, v_kg, v_y, v_max, v_dist, v_st, v_by, v_at;
    EXIT WHEN c%NOTFOUND;
    v_n := v_n + 1;
    DBMS_OUTPUT.PUT_LINE('PENDING harvest ' || v_id || ' ' || v_crop || ' ' || v_kg || ' kg - last by ' || NVL(v_by, '-'));
  END LOOP;
  CLOSE c;
  DBMS_OUTPUT.PUT_LINE(v_n || ' harvest(s) waiting for eric');
  pkg_security.logout;
END;
/