-- =====================================================================
-- SokoTrust | 30_scheduler_jobs.sql   (run as SOKOTRUST)
-- DBMS_SCHEDULER jobs for the time-based rules. Each job calls a package
-- procedure that commits its own work. Times are Africa/Kigali.
-- =====================================================================
SET ECHO ON
WHENEVER SQLERROR EXIT FAILURE

-- Remove the jobs if they already exist, so this script can be rerun.
-- On a fresh install they do not exist yet: ORA-27475 (unknown job) is
-- expected and ignored by name; any other error stops the install.
DECLARE
  e_unknown_job EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_unknown_job, -27475);
BEGIN
  FOR j IN (SELECT COLUMN_VALUE job_name
              FROM TABLE(sys.odcivarchar2list('SOKO_LICENCE_EXPIRY_JOB', 'SOKO_ACK_DEADLINE_JOB',
                                              'SOKO_RESPONSE_DEADLINE_JOB', 'SOKO_SUSPENSION_CHECK_JOB',
                                              'SOKO_FORECAST_JOB'))) LOOP
    BEGIN
      DBMS_SCHEDULER.DROP_JOB(j.job_name, TRUE);
    EXCEPTION
      WHEN e_unknown_job THEN NULL;
    END;
  END LOOP;
END;
/

BEGIN
  -- Rule 1: daily licence expiry check (00:05)
  DBMS_SCHEDULER.CREATE_JOB(
    job_name        => 'SOKO_LICENCE_EXPIRY_JOB',
    job_type        => 'STORED_PROCEDURE',
    job_action      => 'SOKOTRUST.SELLER_PKG.EXPIRE_LICENCES',
    start_date      => SYSTIMESTAMP,
    repeat_interval => 'FREQ=DAILY; BYHOUR=0; BYMINUTE=5',
    enabled         => TRUE,
    comments        => 'Rule 1 - expire licences past their expiry date and warn 30 days ahead');

  -- Rule 2: acknowledgement deadlines, every 15 minutes
  DBMS_SCHEDULER.CREATE_JOB(
    job_name        => 'SOKO_ACK_DEADLINE_JOB',
    job_type        => 'STORED_PROCEDURE',
    job_action      => 'SOKOTRUST.COMPLAINT_PKG.CHECK_ACK_DEADLINES',
    start_date      => SYSTIMESTAMP,
    repeat_interval => 'FREQ=MINUTELY; INTERVAL=15',
    enabled         => TRUE,
    comments        => 'Rule 2 - alert when a complaint is not acknowledged within 72 hours');

  -- Rule 3: response deadlines, hourly
  DBMS_SCHEDULER.CREATE_JOB(
    job_name        => 'SOKO_RESPONSE_DEADLINE_JOB',
    job_type        => 'STORED_PROCEDURE',
    job_action      => 'SOKOTRUST.COMPLAINT_PKG.CHECK_RESPONSE_DEADLINES',
    start_date      => SYSTIMESTAMP,
    repeat_interval => 'FREQ=HOURLY',
    enabled         => TRUE,
    comments        => 'Rule 3 - record a violation when no formal response within 15 days');

  -- Rule 8: daily safety-net evaluation of suspension conditions (01:00)
  DBMS_SCHEDULER.CREATE_JOB(
    job_name        => 'SOKO_SUSPENSION_CHECK_JOB',
    job_type        => 'STORED_PROCEDURE',
    job_action      => 'SOKOTRUST.COMPLIANCE_PKG.EVALUATE_ALL_SUSPENSIONS',
    start_date      => SYSTIMESTAMP,
    repeat_interval => 'FREQ=DAILY; BYHOUR=1; BYMINUTE=0',
    enabled         => TRUE,
    comments        => 'Rule 8 - suspend sellers meeting the suspension conditions');

  -- Q6: monthly forecast refresh (1st of month, 02:00)
  DBMS_SCHEDULER.CREATE_JOB(
    job_name        => 'SOKO_FORECAST_JOB',
    job_type        => 'STORED_PROCEDURE',
    job_action      => 'SOKOTRUST.PREDICTION_PKG.RUN_FORECAST_JOB',
    start_date      => SYSTIMESTAMP,
    repeat_interval => 'FREQ=MONTHLY; BYMONTHDAY=1; BYHOUR=2',
    enabled         => TRUE,
    comments        => 'Q6 - recompute moving-average and regression complaint forecasts');
END;
/

-- Check:  SELECT job_name, enabled, state, next_run_date FROM user_scheduler_jobs;
-- Run now: EXEC DBMS_SCHEDULER.RUN_JOB('SOKO_ACK_DEADLINE_JOB');
-- History: SELECT job_name, status, actual_start_date FROM user_scheduler_job_run_details ORDER BY 3 DESC;
PROMPT 30_scheduler_jobs.sql completed
