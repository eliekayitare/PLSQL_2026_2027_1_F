# Assignment 6 – Guarding the Registrar Data (Triggers)

**Student:** HABYARIMANA NSHUTI Remy  
**ID:** 20252SEN075  
**Course:** INSY 8311 – Database Development with PL/SQL

## Required branch and folder

Branch: `20252_habyarimana_nshuti_remy_assignment6`  
Folder: `Assignment6/`

The teacher demands the use of the class repository, a separate branch, and commits incrementally to that branch. The ZIP file is provided below simply as an easy means of transferring files, since according to the assignment, the ZIP file is not a submission channel.
## Run order

1. `01_setup_and_baseline.sql`
2. `02_trg_support_pkg.sql`
3. `03_validation_triggers.sql`
4. `04_audit_cascade_triggers.sql`
5. `05_report_pkg_audit.sql` (merge the procedure into your complete Assignment 5 `REPORT_PKG`)
6. `06_go_live_test.sql`
7. `07_trigger_management.sql`

## Complete these observations yourself after running Oracle

- Grade mismatch baseline row count: **[actual count]**
- Capacity baseline row count: **[actual count]**
- Formatting baseline row count: **[actual count]**
- Describe the observed trigger firing order for an ENROLLMENTS INSERT.
- Explain the ORA-04091 result from your own INSERT ... SELECT experiment and why the capacity check belongs in a statement-level trigger.
- Explain the effect of `ALTER TRIGGER` (DDL) on uncommitted work and why trigger management is outside the Go-Live transaction.
- Explain which Assignment 5 `registrar_pkg` checks are redundant after triggers enforce R3, R4 and R11, and whether you would keep or remove them.
- Record actual Go-Live results and include screenshots from your own SQL Developer session.

## Integration notes

reg_util_pkg` and the original `report_pkg` from Assignment 5 must already exist and compile. The report procedure in script 05 is an implementation fragment to merge into the existing package, not a complete replacement package. Verify your real schema's key/sequence details and run every script on your own XEPDB1 database before submission. The lecturer requires the README and PDF report to describe your own testing, observations, screenshots and challenges; do not fill in results that you have not observed.

