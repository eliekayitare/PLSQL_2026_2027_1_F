-- =====================================================================
-- EV Charge Watch  |  03c_pkg_rules.sql
-- PKG_RULES: every business-rule threshold in one place.
--
-- The packages, triggers and prediction read these constants instead of
-- hard-coding numbers, so a rule changes in exactly one line. Recompiling
-- this specification invalidates the dependent packages, and Oracle
-- recompiles them automatically on their next call.
-- =====================================================================

CREATE OR REPLACE PACKAGE pkg_rules AS
  -- R1: energy cannot exceed max kW x charging hours x margin
  c_energy_margin           CONSTANT NUMBER := 1.1;
  c_energy_abs_tolerance    CONSTANT NUMBER := 0.05;  -- kWh, absorbs rounding
  c_level1_kw               CONSTANT NUMBER := 1.9;   -- assumed port power
  c_level2_kw               CONSTANT NUMBER := 7.2;
  c_dcfast_kw               CONSTANT NUMBER := 50;

  -- R4: billed fee must match kWh x rate (+ overstay fee) within
  --     this % of the expected fee, but never less than this many USD
  c_billing_tolerance_pct   CONSTANT NUMBER := 2;
  c_billing_tolerance_abs   CONSTANT NUMBER := 0.01;  -- fees are rounded to the cent

  -- R7: tariff rise above this % needs Admin approval
  c_max_tariff_rise_pct     CONSTANT NUMBER := 25;

  -- TRG_CHARGER_HEALTH: zero-kWh sessions in a row before an alert
  c_zero_kwh_alert_count    CONSTANT NUMBER := 3;

  -- Prediction (pkg_predict)
  --   planned capacity = ports x kW x 24 h x days x c_planned_utilisation_pct / 100
  --   (public chargers are idle most of the day; operators plan for ~20% use)
  --   CAPACITY_WARNING when the forecast passes c_capacity_warning_pct of that
  c_planned_utilisation_pct CONSTANT NUMBER := 20;
  c_capacity_warning_pct    CONSTANT NUMBER := 90;
  c_min_sessions_to_predict CONSTANT NUMBER := 1000;  -- sites with less history are skipped

  -- Load
  c_bulk_limit              CONSTANT PLS_INTEGER := 1000;
  c_first_valid_year        CONSTANT PLS_INTEGER := 2011;
  c_last_valid_year         CONSTANT PLS_INTEGER := 2021;
END pkg_rules;
/
