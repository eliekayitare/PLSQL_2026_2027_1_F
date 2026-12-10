-- Create an automated job to process pending flight files every 3 minutes.
BEGIN
    DBMS_SCHEDULER.CREATE_JOB(
        job_name        => 'FLIGHT_PIPELINE_JOB',
        job_type        => 'STORED_PROCEDURE',
        job_action      => 'PKG_FEED.PROCESS_PENDING',
        start_date      => SYSTIMESTAMP,
        repeat_interval => 'FREQ=MINUTELY;INTERVAL=3',
        enabled         => FALSE,
        auto_drop       => FALSE
    );

    -- Enable logging to monitor scheduler executions.
    DBMS_SCHEDULER.SET_ATTRIBUTE(
        'FLIGHT_PIPELINE_JOB',
        'logging_level',
        DBMS_SCHEDULER.LOGGING_RUNS
    );
END;
/