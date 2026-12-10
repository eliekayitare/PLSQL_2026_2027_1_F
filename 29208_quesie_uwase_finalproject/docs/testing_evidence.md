# Integration test evidence and outstanding checks

Evidence date: 6 December 2026. The observations below come from supplied SQL Developer and Streamlit captures, not a new execution of the project. The corrected source files must be compared with the deployed schema before final acceptance.

## Observed results

| Evidence | Result |
|---|---|
| Oracle schema | `FLIGHT_OWNER` in XEPDB1 |
| Object validation | 2 packages, 2 package bodies, 3 triggers and 8 views VALID |
| Triggers | All three ENABLED |
| Grants | One EXECUTE grant to intake; eight SELECT grants to reader |
| First file | LOADED; 1,136 read/loaded, 1,116 cleaned, 20 rejected, 0 stale |
| First-file acceptance | 98.24% (1,116 / 1,136) |
| First-file auxiliary tables | 95 delay alerts; 2,670 audit rows; 0 pipeline alerts at that observation |
| Later clean-flight count | 1,136 unique flight records; no duplicate key groups returned |
| Scheduler | Enabled; 3-minute interval; 9 run-history rows returned, visible statuses SUCCEEDED |
| Final file status | 5 LOADED; 5,669 cumulative rows read across the five file snapshots |

![First loaded file](screenshots/first_file_loaded.png)

![Reasons for rejected records](screenshots/row_rejections.png)

![Five registered and processed files](screenshots/file_log_five_files.png)

![Duplicate-key check](screenshots/duplicate_validation.png)

![Scheduler run evidence](screenshots/scheduler_success.png)

### File-level evidence

| File ID | Rows read | Status |
|---:|---:|---|
| 1 | 1,136 | LOADED |
| 2 | 1,132 | LOADED |
| 3 | 1,133 | LOADED |
| 4 | 1,137 | LOADED |
| 5 | 1,131 | LOADED |
| Total | 5,669 | 5 loaded |

The file-level total is not a count of unique flights. Repeated schedules were merged. The initial clean and audit counts and later dashboard totals are different observations, not a single atomic snapshot.

## Read-only verification queries

Run as `FLIGHT_OWNER` in SQL Developer. These do not modify business data.

```sql
SELECT object_type, status, COUNT(*) AS total
FROM user_objects
WHERE object_type IN ('PACKAGE','PACKAGE BODY','TRIGGER','VIEW')
GROUP BY object_type,status ORDER BY object_type,status;

SELECT * FROM user_errors ORDER BY name,sequence;

SELECT job_name, enabled, state, repeat_interval, last_start_date, next_run_date
FROM user_scheduler_jobs WHERE job_name='FLIGHT_PIPELINE_JOB';

SELECT status, COUNT(*) AS total_files FROM file_log GROUP BY status;

SELECT reason, COUNT(*) AS total_rejected FROM flight_rejects
GROUP BY reason ORDER BY total_rejected DESC;

SELECT schedule_date, flight_number, suffix, origin_airport, destination_airport,
       COUNT(*) AS duplicate_count
FROM clean_flights
GROUP BY schedule_date, flight_number, suffix, origin_airport, destination_airport
HAVING COUNT(*) > 1;
```

Run each SELECT with Ctrl+Enter or the entire script with F5. An empty duplicate-query result is expected when no duplicate groups exist.

## Final acceptance tests still to perform or confirm

| Test | Expected result | Evidence status |
|---|---|---|
| Recompile/deploy corrected sources | All objects VALID; final source and database agree | Earlier valid objects observed; final source comparison pending |
| Duplicate registration | ORA-20001 for same file or message ID | Unique clean-key check observed; explicit duplicate-file exception test not shown |
| Missing or unreadable registered file | FAILED, rollback, pipeline alert; next file processes | Not demonstrated by successful live files |
| Older snapshot | Existing newer record is not overwritten; stale rows counted | Not demonstrated by the zero-stale live observations |
| Restricted user denial | Intake cannot update flight tables; reader cannot modify them | Positive grants observed; negative tests pending |
| Latest enhanced dashboard | All tabs, dates, KPIs and automatic refresh operate using final views | Earlier dashboard observed; final UI needs fresh screenshots |
| Fresh end-to-end walkthrough | New email -> automatic registration -> LOADED -> clean update -> automatic dashboard refresh | Automatic processing evidence observed; final recorded/live demonstration pending |

Use a disposable isolated schema for failure, rollback, stale and privilege tests. Review `tests/01_test_pipeline.sql` against the final corrected SQL before executing; do not mix fixtures into the live feed schema. `tests/02_live_evidence.sql` is read-only and intended for the live system. Record actual results and update this table, rather than marking tests passed without running them.

## Time convention

`FILE_LOG` received and processed timestamps are stored in UTC; Kigali uses UTC+2. The difference `processed_at - received_at` measures end-to-end turnaround including waiting, not only database runtime. The feed helper also specifies UTC schedule/actual clock values, notwithstanding historical `*_local` column names. Avoid presenting these as local airport times without verified conversion.
