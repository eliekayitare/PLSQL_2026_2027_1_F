# WaterLossGuard — 14-Step Demo Script

**Target time: 4:30–5:00**  
Do not run `sql/run_all.sql` or `sql/10_demo.sql` during this demo.

## Before you start

1. Connect to `WATERLOSS_GUARD`:

```text
WATERLOSS_GUARD/WaterGuard#2026@localhost:1521/XEPDB1
```

2. Check the schema:

```sql
SELECT USER FROM dual;
```

3. Turn output on:

```sql
SET SERVEROUTPUT ON SIZE UNLIMITED
SET PAGESIZE 100
SET LINESIZE 200
```

4. **Turn autocommit off.** Steps 8, 9 and 14 change data and then roll back. If autocommit is on, the changes will be permanent.

5. Keep these tabs open:

```text
sql/01_schema.sql
sql/11_verify.sql
docs/answers.md
docs/findings.md
docs/charts/01_top_zones_avg_loss.png
docs/charts/05_forecast_comparison.png
docs/charts/07_etl_quality.png
docs/charts/15_demo_security.png
docs/WaterLossGuard_Report.pdf
```

6. Open a terminal in the project folder:

```powershell
cd "C:\Users\BELYSE\PLSQL_2026_2027_1_F\28963_umwali_karima_belyse_finalproject"
```

**User IDs for the demo:** ADMIN = 5, ANALYST = 2, FIELD_OFFICER = 1, inactive = 3.  
Verify with:

```sql
SELECT u.user_id, u.username, r.role_code, u.account_status
FROM sys_users u JOIN sys_roles r ON r.role_id = u.role_id
ORDER BY u.user_id;
```

---

## Step 1 — Introduce the problem

**Do:** Show the project title or `README.md`.

**Say after the step:**

> “My project is WaterLossGuard. It monitors non-revenue water, which is the difference between the water supplied to a zone and the water billed to customers. That gap includes leaks, meter errors and unbilled consumption. I use real AguaH meter data to calculate apparent loss, raise alerts, forecast risk and support field inspections.”

---

## Step 2 — Show the Git branch and history

**Do:**

```powershell
git branch --show-current
git log --oneline --decorate -5
```

**Say after the step:**

> “All my work is on my personal branch, `28963_umwali_karima_belyse_finalproject`. The commit history shows the schema, ETL, packages, triggers, AI and report. I did not create a pull request, as required.”

> **Important:** this step is not ready until the project is committed and pushed. Do not claim it is done before that.

---

## Step 3 — Database design

**Do:**

```sql
SELECT table_name FROM user_tables ORDER BY table_name;
```

**Say after the step:**

> “The system has 13 related tables. The core is `WATER_ZONES`, `REPORTING_PERIODS` and `WATER_RECORDS`. Around them are alerts, field inspections, forecasts, ETL staging and rejections, users and roles, parameters and the audit log.”

---

## Step 4 — Prove tables and constraints

**Do:**

```sql
SELECT constraint_type, COUNT(*) AS total
FROM user_constraints
GROUP BY constraint_type
ORDER BY constraint_type;

SELECT COUNT(*) AS invalid_objects
FROM user_objects
WHERE status <> 'VALID';
```

**Say after the step:**

> “Every table has a primary key. The model has 14 foreign keys, 11 unique constraints and 130 check constraints. The checks enforce non-negative volumes, supplied volume greater than or equal to billed volume, valid statuses and valid periods. There are zero invalid objects.”

---

## Step 5 — Load real data

**Do:**

```sql
SELECT COUNT(*) AS staging_rows FROM stg_aguah_raw;

SELECT batch_id, status, rows_read, rows_loaded, rows_rejected
FROM etl_batches;

EXEC WLG_APP_PKG.show_batch_report(2, 'BATCH_AGUAH_3000');
```

**Say after the step:**

> “I staged 252,000 real meter-month rows. PL/SQL loaded 203,521 clean rows, aggregated them into 2,604 zone-period records and rejected 48,479 rows. The rejected rows are kept with their reasons, such as duplicate, missing reading or zero reading. No bad row was silently lost.”

---

## Step 6 — Break a business rule

**Do:**

```sql
BEGIN
    INSERT INTO water_records
        (zone_id, period_id, billed_vol, supplied_vol,
         loss_vol, loss_pct, created_by)
    VALUES
        (1, 1, 1000, 500, 0, 0, 5);
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(SQLERRM);
END;
/
```

**Expected message:**

```text
ORA-20004: Supplied volume (500) cannot be smaller than billed volume (1000).
```

**Say after the step:**

> “The insert is rejected with ORA-20004 because supplied volume cannot be smaller than billed volume. The rule is inside a trigger, so it also blocks direct SQL, not only the application interface. The invalid row is not inserted.”

---

## Step 7 — Show roles and inactive accounts

**Do:**

```sql
EXEC WLG_APP_PKG.show_my_access(5);
EXEC WLG_APP_PKG.show_my_access(2);
EXEC WLG_APP_PKG.show_my_access(1);

EXEC WLG_APP_PKG.show_users(2);
EXEC WLG_APP_PKG.show_kpis(3, 12);
```

**Expected errors:**

```text
ORA-20002: role ANALYST is not allowed for this action
ORA-20001: account inactive.user is INACTIVE
```

**Say after the step:**

> “There are three active roles: admin, analyst and field officer. The admin can see users. The analyst is blocked from that admin action with ORA-20002. The inactive account is blocked before any role check with ORA-20001. Every package procedure calls the same access check, so the rule works even when someone calls the package directly.”

---

## Step 8 — Show triggers

**Do:**

```sql
EXEC WLG_CORE_PKG.SET_ACTOR_CONTEXT(5);

UPDATE water_records
SET billed_vol = 300,
    loss_pct = loss_pct
WHERE record_id = 193;

SELECT record_id, billed_vol, supplied_vol, loss_vol, loss_pct
FROM water_records
WHERE record_id = 193;

SELECT alert_id, alert_type, severity, metric_value,
       threshold_value, alert_message
FROM leak_alerts
WHERE zone_id = 12
  AND period_id = 31
  AND alert_type = 'HIGH_LOSS';

SELECT i.inspection_id, i.alert_id, i.status AS inspection_status,
       a.alert_status, a.resolved_at
FROM field_inspections i
JOIN leak_alerts a ON a.alert_id = i.alert_id
ORDER BY i.inspection_id;
```

**Expected result:** loss becomes 39.71%, and a CRITICAL `HIGH_LOSS` alert is created. The last query shows completed inspections whose alerts were automatically moved to `RESOLVED`.

**Say after the step:**

> “I changed the billed volume on record 193. The BEFORE trigger recalculated loss volume and loss percentage. The AFTER trigger saw 39.71%, which is above the 20% threshold, and created a CRITICAL `HIGH_LOSS` alert. The alert trigger also wrote an audit row. The inspection rows also show `trg_inspection_sync`: when an inspection is completed, its alert becomes `RESOLVED` automatically. One update caused three automatic actions: calculation, alerting and history.”

> Do not roll back yet. Step 9 uses the audit row.

---

## Step 9 — Show history

**Do:**

```sql
SELECT audit_id, actor_username, action_type, table_name,
       record_key, old_value, new_value, event_timestamp
FROM audit_log
WHERE table_name = 'LEAK_ALERTS'
ORDER BY audit_id DESC
FETCH FIRST 3 ROWS ONLY;

ROLLBACK;
```

**Say after the step:**

> “The audit log records who did it, what changed and when. This row shows `belyse.admin` created the alert from the `HIGH_LOSS` trigger. I roll back now, so the demo data returns to its original state.”

> If autocommit was on, `ROLLBACK` will not undo the update. Check that autocommit is off before Step 8.

---

## Step 10 — Show answers, charts and findings

**Do:** Open `docs/answers.md`, then show `01_top_zones_avg_loss.png` and `07_etl_quality.png`.

**Say after the step:**

> “I answered the five proposal questions in `docs/answers.md`. The charts show that loss is concentrated: `COMERCIAL_IRM` has 38.89% average loss and 85 active alerts. The three findings are: first, a few zones drive most of the loss; second, data quality affects apparent loss because 8.36% of meter-months are missing and 6.04% read zero; third, both forecast methods agree on the riskiest zones. The system should check for meter and reading faults before assuming physical leakage.”

---

## Step 11 — Show predictions

**Do:** Open `05_forecast_comparison.png`, or run:

```sql
SELECT method_name, COUNT(*) AS rows_cnt,
       ROUND(AVG(mae), 2) AS avg_mae
FROM forecast_runs
GROUP BY method_name
ORDER BY method_name;

SELECT z.zone_code, f.method_name, f.predicted_loss_pct, f.risk_flag
FROM forecast_runs f
JOIN water_zones z ON z.zone_id = f.zone_id
WHERE f.risk_flag IN ('WARNING', 'HIGH_RISK')
ORDER BY z.zone_code, f.method_name;
```

**Say after the step:**

> “I compared a three-month moving average with linear regression. The moving average has the lower MAE, 2.97 versus 3.75. Both methods flag `COMERCIAL_IRM` and `DOMESTICO_BAJA_H1` as high risk. The forecast trigger turns a risky prediction into a `FORECAST_RISK` alert, so the prediction is actually used in the system.”

---

## Step 12 — Demonstrate the AI

**Do:**

```powershell
python scripts\ask_system.py --list-views

python scripts\ask_system.py --offline --question "Which zones have the highest water loss?"
```

**Say after the step:**

> “The assistant connects as `analyst.nrw` in read-only mode. It can only read these eight approved views, and it cannot modify data. I use offline evidence mode so the demo is fast and deterministic. It still uses only the retrieved rows and does not invent numbers. If I try an inactive account, the PL/SQL role check blocks it with ORA-20001.”

---

## Step 13 — Demonstrate system usage

**Do:**

```sql
EXEC WLG_APP_PKG.show_kpis(5, 5);
EXEC WLG_APP_PKG.show_active_alerts(1, 5);
```

**Say after the step:**

> “This is Option B: a PL/SQL package with one procedure for each user action, run from SQL Developer. The output is formatted with `DBMS_OUTPUT`. The role check happens inside PL/SQL, so the same rules apply whether the procedure is called from SQL Developer or from another program.”

---

## Step 14 — Live rule change

**Do:**

```sql
UPDATE water_zones
SET loss_threshold_pct = 10
WHERE zone_code = 'DOMESTICO_BAJA_H3';

UPDATE water_records
SET loss_pct = loss_pct
WHERE record_id = 194;

SELECT z.zone_code, z.loss_threshold_pct, w.loss_pct,
       a.alert_id, a.severity, a.threshold_value, a.alert_message
FROM water_zones z
JOIN water_records w ON w.zone_id = z.zone_id
LEFT JOIN leak_alerts a
  ON a.zone_id = w.zone_id
 AND a.period_id = w.period_id
 AND a.alert_type = 'HIGH_LOSS'
WHERE w.record_id = 194;

ROLLBACK;
```

**Say after the step:**

> “I changed the configured threshold for `DOMESTICO_BAJA_H3` from 20% to 10%. No recompile is needed because the trigger reads the threshold at runtime. The same record has 16% loss, which is now above 10%, so it creates a `HIGH_LOSS` alert with threshold 10. I roll back, so the database is unchanged. This proves the rule is data-driven and can be changed live.”

---

## Final close

**Say:**

> “That is WaterLossGuard: real data cleaned with PL/SQL, 13 related tables, 12 business rules, 7 triggers, an immutable audit trail, two forecast methods and a read-only AI. The system is complete and verified with zero invalid objects.”

---

## Safety checklist

- Do not run `sql/run_all.sql`.
- Do not run `sql/10_demo.sql`.
- Keep autocommit off for Steps 8, 9 and 14.
- Run `ROLLBACK` after Step 9 and Step 14.
- Always use `--offline` for the AI demo.
- If a live query fails, open `docs/demo_output.txt` and say it is a saved transcript from an earlier full run; row counts may be one demo cycle behind the live database.
