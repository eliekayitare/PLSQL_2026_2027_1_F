-- =====================================================================
-- SokoTrust | 10_package_specs.sql   (run as SOKOTRUST)
-- All package SPECIFICATIONS. Bodies are in 11_*.sql .. 18_*.sql.
-- Creating every spec first lets the bodies call each other freely.
--
-- Error-code map used everywhere (RAISE_APPLICATION_ERROR):
--   -20001 not logged in / inactive account     -20002 role not allowed
--   -20003 record not found / not owned         -20004 invalid input
--   -20010 Rule 1  seller/licence cannot sell   -20011 licence workflow error
--   -20020 Rule 2/3 complaint workflow error
--   -20040 Rule 4  review not allowed
--   -20060 Rule 6  invalid order status change  -20061 Rule 6 payment mismatch
--   -20070 Rule 7  refund not eligible
--   -20080 Rule 8  suspension / reactivation    -20090 immutable history
-- =====================================================================
SET ECHO ON
WHENEVER SQLERROR EXIT FAILURE

-- ---------------------------------------------------------------------
-- Custom (user-defined) exceptions, one per business error code.
-- RAISE_APPLICATION_ERROR raises the code with a readable message;
-- PRAGMA EXCEPTION_INIT ties each code to a name, so handlers can write
--   WHEN err_pkg.e_rule8_suspension THEN ...
-- instead of testing SQLCODE. Used by the scheduler jobs (13_, 16_) to
-- skip one bad row and keep going, and by the forecast warning logic.
-- A spec-only package: it holds declarations and needs no body.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE err_pkg AS
  e_not_logged_in     EXCEPTION;  PRAGMA EXCEPTION_INIT(e_not_logged_in,     -20001);
  e_role_not_allowed  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_role_not_allowed,  -20002);
  e_not_found         EXCEPTION;  PRAGMA EXCEPTION_INIT(e_not_found,         -20003);
  e_invalid_input     EXCEPTION;  PRAGMA EXCEPTION_INIT(e_invalid_input,     -20004);
  e_rule1_cannot_sell EXCEPTION;  PRAGMA EXCEPTION_INIT(e_rule1_cannot_sell, -20010);
  e_rule1_licence     EXCEPTION;  PRAGMA EXCEPTION_INIT(e_rule1_licence,     -20011);
  e_rule23_complaint  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_rule23_complaint,  -20020);
  e_rule4_review      EXCEPTION;  PRAGMA EXCEPTION_INIT(e_rule4_review,      -20040);
  e_rule6_status      EXCEPTION;  PRAGMA EXCEPTION_INIT(e_rule6_status,      -20060);
  e_rule6_payment     EXCEPTION;  PRAGMA EXCEPTION_INIT(e_rule6_payment,     -20061);
  e_rule7_refund      EXCEPTION;  PRAGMA EXCEPTION_INIT(e_rule7_refund,      -20070);
  e_rule8_suspension  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_rule8_suspension,  -20080);
  e_immutable_history EXCEPTION;  PRAGMA EXCEPTION_INIT(e_immutable_history, -20090);
END err_pkg;
/

-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE ctx_pkg AS
  -- The only code allowed to write SOKOTRUST_CTX.
  PROCEDURE set_app_user(p_user_id IN NUMBER);
  PROCEDURE clear_app_user;
  PROCEDURE set_mode(p_mode IN VARCHAR2);          -- NORMAL | IMPORT | MAINTENANCE
  FUNCTION  app_user RETURN NUMBER;
  FUNCTION  current_mode RETURN VARCHAR2;
  FUNCTION  is_import RETURN BOOLEAN;
  FUNCTION  is_maintenance RETURN BOOLEAN;
END ctx_pkg;
/

-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE util_pkg AS
  FUNCTION  cfg(p_key IN VARCHAR2) RETURN NUMBER;
  PROCEDURE audit(p_action IN VARCHAR2, p_table IN VARCHAR2, p_record_id IN VARCHAR2,
                  p_old IN VARCHAR2 DEFAULT NULL, p_new IN VARCHAR2 DEFAULT NULL,
                  p_decision IN VARCHAR2 DEFAULT NULL);
  -- Autonomous: survives the rollback of the blocked operation
  PROCEDURE audit_denied(p_action IN VARCHAR2, p_table IN VARCHAR2, p_record_id IN VARCHAR2,
                         p_reason IN VARCHAR2);
  -- Evidence with an explicit snapshot (safe to call from SELLERS triggers)
  PROCEDURE evidence(p_seller_id IN NUMBER, p_type IN VARCHAR2, p_table IN VARCHAR2,
                     p_related_id IN NUMBER, p_summary IN VARCHAR2,
                     p_status IN VARCHAR2, p_score IN NUMBER);
  -- Evidence that reads the snapshot from SELLERS
  PROCEDURE evidence(p_seller_id IN NUMBER, p_type IN VARCHAR2, p_table IN VARCHAR2,
                     p_related_id IN NUMBER, p_summary IN VARCHAR2);
  FUNCTION  brl_to_rwf(p_brl IN NUMBER) RETURN NUMBER;
END util_pkg;
/

-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE security_pkg AS
  TYPE t_login IS RECORD (user_id NUMBER, full_name VARCHAR2(120), roles VARCHAR2(400));
  FUNCTION  hash_password(p_salt IN VARCHAR2, p_password IN VARCHAR2) RETURN VARCHAR2;
  -- Returns user_id; raises -20001 on bad credentials or inactive account
  FUNCTION  login(p_username IN VARCHAR2, p_password IN VARCHAR2) RETURN NUMBER;
  FUNCTION  user_roles_csv(p_user_id IN NUMBER) RETURN VARCHAR2;
  FUNCTION  has_role(p_user_id IN NUMBER, p_role_code IN VARCHAR2) RETURN BOOLEAN;
  FUNCTION  is_active(p_user_id IN NUMBER) RETURN BOOLEAN;
  -- Central authorisation check; p_roles is a comma list e.g. 'SELLER,ADMIN'.
  -- Checks the account exists and is ACTIVE, then the role, then sets the
  -- context so triggers know who is acting.
  PROCEDURE require(p_actor_id IN NUMBER, p_roles IN VARCHAR2, p_action IN VARCHAR2);
  -- Self-registration (consumer or seller), no actor needed
  FUNCTION  register_user(p_username IN VARCHAR2, p_password IN VARCHAR2, p_full_name IN VARCHAR2,
                          p_email IN VARCHAR2, p_phone IN VARCHAR2, p_role_code IN VARCHAR2,
                          p_district_id IN NUMBER DEFAULT 1) RETURN NUMBER;
  -- Administrator operations
  FUNCTION  admin_create_user(p_actor_id IN NUMBER, p_username IN VARCHAR2, p_password IN VARCHAR2,
                              p_full_name IN VARCHAR2, p_email IN VARCHAR2, p_phone IN VARCHAR2,
                              p_role_code IN VARCHAR2, p_district_id IN NUMBER DEFAULT 1) RETURN NUMBER;
  PROCEDURE assign_role(p_actor_id IN NUMBER, p_user_id IN NUMBER, p_role_code IN VARCHAR2);
  PROCEDURE revoke_role(p_actor_id IN NUMBER, p_user_id IN NUMBER, p_role_code IN VARCHAR2);
  PROCEDURE set_account_status(p_actor_id IN NUMBER, p_user_id IN NUMBER, p_status IN VARCHAR2);
  PROCEDURE set_config(p_actor_id IN NUMBER, p_key IN VARCHAR2, p_value IN NUMBER);
  -- Bootstrap: creates the first administrator when no ADMIN exists yet
  PROCEDURE bootstrap_admin(p_username IN VARCHAR2, p_password IN VARCHAR2,
                            p_full_name IN VARCHAR2, p_email IN VARCHAR2);
END security_pkg;
/

-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE seller_pkg AS
  -- Rule 1 core test, used by triggers, views and other packages
  FUNCTION  has_valid_licence(p_seller_id IN NUMBER) RETURN VARCHAR2;   -- 'Y'/'N'
  -- Same test without reading SELLERS (safe inside SELLERS triggers)
  FUNCTION  licence_ok(p_seller_id IN NUMBER, p_rdb_reg_number IN VARCHAR2) RETURN VARCHAR2;
  FUNCTION  can_sell(p_seller_id IN NUMBER) RETURN VARCHAR2;            -- 'Y'/'N'
  FUNCTION  seller_of_user(p_user_id IN NUMBER) RETURN NUMBER;
  FUNCTION  register_seller(p_actor_id IN NUMBER, p_business_name IN VARCHAR2,
                            p_rdb_reg_number IN VARCHAR2, p_district_id IN NUMBER) RETURN NUMBER;
  FUNCTION  submit_licence(p_actor_id IN NUMBER, p_licence_number IN VARCHAR2,
                           p_issue_date IN DATE, p_expiry_date IN DATE) RETURN NUMBER;
  PROCEDURE verify_licence(p_actor_id IN NUMBER, p_licence_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL);
  PROCEDURE reject_licence(p_actor_id IN NUMBER, p_licence_id IN NUMBER, p_note IN VARCHAR2);
  PROCEDURE suspend_licence(p_actor_id IN NUMBER, p_licence_id IN NUMBER, p_note IN VARCHAR2);
  PROCEDURE reinstate_licence(p_actor_id IN NUMBER, p_licence_id IN NUMBER, p_note IN VARCHAR2);
  -- Scheduler: VERIFIED licences past expiry -> EXPIRED; warnings before expiry
  PROCEDURE expire_licences;
  -- Called by triggers after licence / seller changes: recompute status + product visibility
  PROCEDURE sync_seller(p_seller_id IN NUMBER);
END seller_pkg;
/

-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE order_pkg AS
  FUNCTION  add_product(p_actor_id IN NUMBER, p_name IN VARCHAR2, p_category IN VARCHAR2,
                        p_price_rwf IN NUMBER, p_stock IN NUMBER) RETURN NUMBER;
  PROCEDURE update_product(p_actor_id IN NUMBER, p_product_id IN NUMBER, p_price_rwf IN NUMBER,
                           p_stock IN NUMBER, p_visible IN VARCHAR2);
  FUNCTION  create_order(p_actor_id IN NUMBER) RETURN NUMBER;
  PROCEDURE add_item(p_actor_id IN NUMBER, p_order_id IN NUMBER, p_product_id IN NUMBER, p_quantity IN NUMBER);
  -- Convenience: create order + one item in one call
  FUNCTION  place_order(p_actor_id IN NUMBER, p_product_id IN NUMBER, p_quantity IN NUMBER) RETURN NUMBER;
  PROCEDURE approve_order(p_actor_id IN NUMBER, p_order_id IN NUMBER);
  PROCEDURE ship_order(p_actor_id IN NUMBER, p_order_id IN NUMBER);
  PROCEDURE deliver_order(p_actor_id IN NUMBER, p_order_id IN NUMBER);   -- consumer confirms receipt
  PROCEDURE cancel_order(p_actor_id IN NUMBER, p_order_id IN NUMBER);
END order_pkg;
/

-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE payment_pkg AS
  FUNCTION  make_payment(p_actor_id IN NUMBER, p_order_id IN NUMBER, p_method IN VARCHAR2,
                         p_amount_rwf IN NUMBER, p_reference IN VARCHAR2 DEFAULT NULL) RETURN NUMBER;
  FUNCTION  refund_eligibility(p_order_id IN NUMBER) RETURN VARCHAR2;   -- 'ELIGIBLE' or reason
  FUNCTION  request_refund(p_actor_id IN NUMBER, p_order_id IN NUMBER) RETURN NUMBER;
  PROCEDURE decide_refund(p_actor_id IN NUMBER, p_refund_id IN NUMBER, p_decision IN VARCHAR2);  -- APPROVED/REJECTED
  PROCEDURE pay_refund(p_actor_id IN NUMBER, p_refund_id IN NUMBER);
END payment_pkg;
/

-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE complaint_pkg AS
  FUNCTION  file_complaint(p_actor_id IN NUMBER, p_order_id IN NUMBER, p_seller_id IN NUMBER,
                           p_text IN VARCHAR2) RETURN NUMBER;
  PROCEDURE acknowledge(p_actor_id IN NUMBER, p_complaint_id IN NUMBER);
  PROCEDURE respond(p_actor_id IN NUMBER, p_complaint_id IN NUMBER, p_response IN VARCHAR2);
  PROCEDURE close_complaint(p_actor_id IN NUMBER, p_complaint_id IN NUMBER);
  -- Scheduler jobs (Rules 2 and 3)
  PROCEDURE check_ack_deadlines;
  PROCEDURE check_response_deadlines;
END complaint_pkg;
/

-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE review_pkg AS
  FUNCTION  eligibility(p_customer_id IN NUMBER, p_order_id IN NUMBER) RETURN VARCHAR2;  -- 'ELIGIBLE' or reason
  FUNCTION  submit_review(p_actor_id IN NUMBER, p_order_id IN NUMBER, p_score IN NUMBER,
                          p_title IN VARCHAR2, p_comment IN VARCHAR2) RETURN NUMBER;
END review_pkg;
/

-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE trust_pkg AS
  -- Recalculate, store history row, update seller, then apply Rule 8
  PROCEDURE recalculate(p_seller_id IN NUMBER, p_event IN VARCHAR2);
  FUNCTION  current_score(p_seller_id IN NUMBER) RETURN NUMBER;
  PROCEDURE recalculate_all(p_event IN VARCHAR2);
  FUNCTION  explain_score(p_seller_id IN NUMBER) RETURN VARCHAR2;
END trust_pkg;
/

-- ---------------------------------------------------------------------
-- Rule 8 decision logic is isolated here so it can be changed live
-- (Section 14) by recompiling only this small package body.
CREATE OR REPLACE PACKAGE suspension_rules_pkg AS
  -- Returns NULL when the seller should NOT be suspended, otherwise the reason
  FUNCTION should_suspend(p_seller_id IN NUMBER) RETURN VARCHAR2;
  FUNCTION rule_version RETURN VARCHAR2;
END suspension_rules_pkg;
/

-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE compliance_pkg AS
  FUNCTION  raise_alert(p_seller_id IN NUMBER, p_type IN VARCHAR2, p_table IN VARCHAR2,
                        p_related_id IN NUMBER, p_message IN VARCHAR2,
                        p_severity IN VARCHAR2 DEFAULT 'MEDIUM', p_when IN DATE DEFAULT NULL) RETURN NUMBER;
  FUNCTION  record_violation(p_seller_id IN NUMBER, p_type IN VARCHAR2, p_table IN VARCHAR2,
                             p_related_id IN NUMBER, p_description IN VARCHAR2,
                             p_when IN DATE DEFAULT NULL) RETURN NUMBER;
  -- Officer actions
  FUNCTION  officer_record_violation(p_actor_id IN NUMBER, p_seller_id IN NUMBER, p_type IN VARCHAR2,
                                     p_description IN VARCHAR2, p_alert_id IN NUMBER DEFAULT NULL) RETURN NUMBER;
  PROCEDURE confirm_violation(p_actor_id IN NUMBER, p_violation_id IN NUMBER, p_reason IN VARCHAR2);
  PROCEDURE dismiss_violation(p_actor_id IN NUMBER, p_violation_id IN NUMBER, p_reason IN VARCHAR2);
  PROCEDURE update_alert(p_actor_id IN NUMBER, p_alert_id IN NUMBER, p_status IN VARCHAR2, p_note IN VARCHAR2);
  PROCEDURE suspend_seller(p_actor_id IN NUMBER, p_seller_id IN NUMBER, p_reason IN VARCHAR2);
  PROCEDURE reactivate_seller(p_actor_id IN NUMBER, p_seller_id IN NUMBER, p_reason IN VARCHAR2);
  -- Rule 8 (automatic); returns 'Y' if the seller was suspended now
  FUNCTION  evaluate_suspension(p_seller_id IN NUMBER) RETURN VARCHAR2;
  PROCEDURE evaluate_all_suspensions;
  -- Rule 5
  PROCEDURE check_suspicious_reviews(p_seller_id IN NUMBER, p_day IN DATE);
  PROCEDURE detect_all_suspicious_reviews;
END compliance_pkg;
/

-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE import_pkg AS
  -- Runs the whole pipeline staging -> core and returns the batch id
  -- Refuses to run twice: history tables are immutable, so re-import = reinstall schema
  FUNCTION  run_full_import RETURN NUMBER;
  PROCEDURE import_customers(p_batch IN NUMBER);
  PROCEDURE import_sellers(p_batch IN NUMBER);
  PROCEDURE generate_test_licences(p_batch IN NUMBER);
  PROCEDURE import_products(p_batch IN NUMBER);
  PROCEDURE import_orders(p_batch IN NUMBER);
  PROCEDURE import_order_items(p_batch IN NUMBER);
  PROCEDURE import_payments(p_batch IN NUMBER);
  PROCEDURE import_reviews(p_batch IN NUMBER);
  PROCEDURE import_complaints(p_batch IN NUMBER);
  PROCEDURE post_import_processing(p_batch IN NUMBER);
END import_pkg;
/

-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE report_pkg AS
  FUNCTION  import_report(p_batch IN NUMBER DEFAULT NULL) RETURN SYS_REFCURSOR;
  FUNCTION  dashboard_kpis RETURN SYS_REFCURSOR;
  FUNCTION  seller_history(p_actor_id IN NUMBER, p_seller_id IN NUMBER) RETURN SYS_REFCURSOR;
  PROCEDURE print_import_report(p_batch IN NUMBER DEFAULT NULL);
  PROCEDURE print_findings;
END report_pkg;
/

-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE prediction_pkg AS
  -- Builds the monthly series, back-tests both methods, stores results,
  -- marks the method with the lower MAE as best. Returns run_id.
  -- Also calls raise_warning for the new run.
  FUNCTION  run_forecast RETURN NUMBER;
  PROCEDURE run_forecast_job;          -- wrapper for DBMS_SCHEDULER
  -- Compares the run's best forecast with the median complete month.
  -- More than PRED_WARN_PCT_ABOVE % above: stores a FORECAST_WARNINGS row
  -- for Compliance Officers and returns its id; otherwise returns NULL.
  FUNCTION  raise_warning(p_run_id IN NUMBER) RETURN NUMBER;
  PROCEDURE acknowledge_warning(p_actor_id IN NUMBER, p_warning_id IN NUMBER, p_note IN VARCHAR2);
END prediction_pkg;
/

PROMPT 10_package_specs.sql completed
