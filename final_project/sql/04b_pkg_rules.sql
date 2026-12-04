-- =====================================================================
-- 04b_pkg_rules.sql   (run as CLIMATE_DEV)   SAFE TO RE-RUN
-- ONE place for the numbers that rules depend on.
-- The loader (pkg_load) and data entry (pkg_weather) both read these, so changing
-- a limit here changes it everywhere. This is the file to edit if you are asked
-- to "change a rule live".
-- Run this BEFORE 05_pkg_load.sql.
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_rules AS
  -- A reading outside these limits is not believable (rule 3).
  c_temp_low          CONSTANT NUMBER := 0;     -- degrees C
  c_temp_high         CONSTANT NUMBER := 40;    -- degrees C
  c_rain_high         CONSTANT NUMBER := 300;   -- mm in one day

  -- Only readings from the last N days can raise a live alert (older ones are history).
  c_alert_window_days CONSTANT PLS_INTEGER := 7;

  -- A call task still PENDING after this many hours is escalated to the cooperative manager.
  c_escalation_hours  CONSTANT NUMBER := 24;
END pkg_rules;
/

-- CHECK: compile errors. An EMPTY result means it compiled cleanly.
SELECT name, type, line, text FROM user_errors ORDER BY name, type, sequence;
