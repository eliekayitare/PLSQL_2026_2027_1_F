-- =====================================================================
-- EV Charge Watch  |  09b_export_views.sql
-- Exports the analysis views to CSV files in the project's exports folder.
--
-- The notebook and the Power BI report read these files. Exporting with
-- SQL Developer's SPOOL and SQLFORMAT csv keeps the analysis independent
-- of a live database connection: the figures are computed by the views
-- and reproduced exactly from the files. Re-run after the data changes.
-- Dates are written as YYYY-MM-DD and decimals with a point.
-- =====================================================================

-- Output folder
DEFINE out = "C:\Users\Hp\Documents\AUCA\Database PL\final project\exports"

SET ECHO OFF
SET VERIFY OFF
SET FEEDBACK OFF
SET SQLFORMAT csv

ALTER SESSION SET NLS_DATE_FORMAT = 'YYYY-MM-DD';
ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,';

SPOOL "&out\v_q1_mismatch_rate.csv"
SELECT * FROM v_q1_mismatch_rate ORDER BY site, yr;
SPOOL OFF

SPOOL "&out\v_q2_billing_gap_monthly.csv"
SELECT * FROM v_q2_billing_gap_monthly ORDER BY month;
SPOOL OFF

SPOOL "&out\v_q3_faulty_chargers.csv"
SELECT * FROM v_q3_faulty_chargers ORDER BY rank_low_kwh, charger_id;
SPOOL OFF

SPOOL "&out\v_q4_peak_hours.csv"
SELECT * FROM v_q4_peak_hours ORDER BY weekday_no, hour_of_day;
SPOOL OFF

SPOOL "&out\v_q5_before_after_fees.csv"
SELECT * FROM v_q5_before_after_fees ORDER BY month;
SPOOL OFF

SPOOL "&out\v_kpi_overview.csv"
SELECT * FROM v_kpi_overview;
SPOOL OFF

SET SQLFORMAT
SET FEEDBACK ON
PROMPT Exported 6 views to &out
