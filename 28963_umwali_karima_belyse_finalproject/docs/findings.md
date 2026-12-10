# WaterLossGuard - Findings

These findings are generated from the Oracle views after the ETL and forecast
runs.  All numbers below are computed from the database, not hard-coded.

## Finding 1 - Losses are concentrated in a few zones

- The worst zone by average loss is **COMERCIAL_IRM**: average
  **38.89%**, maximum **66.67%**,
  and **2,441.50 m3** of estimated loss over 84 months.
  It currently has **85** active alerts.
- The single largest monthly loss volume occurred in
  **COMERCIAL_H3 / 2014-07**:
  **3,773.33 m3** (35.71% of supplied volume).
- Across all months, loss % ranged from **7.78%**
  (2015-10) to **22.03%**
  (2009-01). The first and last periods are
  **2009-01: 22.03%** and
  **2015-12: 8.50%**.

## Finding 2 - Data quality is a major driver of apparent loss

- The ETL read **252,000** staging rows, loaded
  **203,521** (**80.76%**), and rejected
  **48,479** rows. Rejections: DUPLICATE 29,904, MISSING_READING 18,575.
- Overall, **8.36%** of observed meter-months have a
  missing reading and **6.04%** have a zero reading.
- The estimated network loss across the loaded period is
  **14.67%**. Because the supplied volume is estimated from
  missing/zero meter readings, zones with poor meter data quality appear as the
  highest-loss zones; field inspection should first confirm whether the loss is
  real or a metering/reading problem.
- Active alerts: HIGH_LOSS: 882, SUDDEN_DROP: 184, FORECAST_RISK: 5.

## Finding 3 - The two prediction methods agree on the riskiest zones

- Both methods were back-tested on the last three periods.
  Moving average (3 periods): MAE **2.97**, weighted MAPE
  **60.74%**, HIGH_RISK rows **3**.
  Linear regression (12 periods): MAE **3.75**, weighted MAPE
  **65.62%**, HIGH_RISK rows **2**.
- On average, **moving average** has the lower MAE on this sample.
- Highest predicted losses for the next period:
  - COMERCIAL_IRM / MOVING_AVG_3: **33.33%** (HIGH_RISK)
  - COMERCIAL_IRM / LINEAR_REGRESSION: **33.33%** (HIGH_RISK)
  - DOMESTICO_BAJA_H1 / MOVING_AVG_3: **22.22%** (HIGH_RISK)
  - DOMESTICO_BAJA_H1 / LINEAR_REGRESSION: **22.22%** (HIGH_RISK)

- Management can therefore act before the next period: zones flagged
  HIGH_RISK by either method automatically receive a FORECAST_RISK alert and
  appear in the field officer's active-alert list.

## How to reproduce

```bash
python scripts/load_staging.py --meters 3000 --batch BATCH_AGUAH_3000 --replace
# then in SQL*Plus:
@sql/09_run_etl.sql
@sql/10_demo.sql
python scripts/charts.py
```
