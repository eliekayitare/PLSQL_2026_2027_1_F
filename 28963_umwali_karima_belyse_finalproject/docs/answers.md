# WaterLossGuard — Answers to the Five Proposal Questions

All answers come from the Oracle views after the PL/SQL ETL and forecast runs.
The supplied volume is **estimated** as billed volume plus unaccounted volume
from missing/zero meter readings, so loss percentages measure *apparent* loss
(real leakage plus metering/reading error), not a metered supply figure.

---

## Q1. Which zones or periods record the highest loss volume and the highest loss percentage?

![Top zones by average loss](charts/01_top_zones_avg_loss.png)

**Highest average loss percentage (84 months):**

| Zone | Avg loss % | Max loss % | Total loss m³ |
|---|---:|---:|---:|
| COMERCIAL_IRM | 38.89 | 66.67 | 2,441.50 |
| DOMESTICO_BAJA_MX | 35.54 | 57.14 | 3,209.17 |
| DOMESTICO_RESIDENCIAL_H3 | 31.99 | 62.06 | 134,236.69 |
| COMERCIAL_EQ | 31.35 | 66.67 | 12,346.00 |
| DOMESTICO_RESIDENCIAL_H2 | 29.44 | 61.90 | 28,606.91 |

**Highest single-period loss volumes:**

| Zone | Period | Loss m³ | Loss % |
|---|---|---:|---:|
| COMERCIAL_H3 | 2014-07 | 3,773.33 | 35.71 |
| COMERCIAL_H3 | 2014-08 | 3,529.44 | 35.71 |
| DOMESTICO_RESIDENCIAL_H3 | 2009-01 | 3,515.03 | 62.06 |
| DOMESTICO_RESIDENCIAL_H3 | 2009-04 | 3,435.93 | 56.76 |
| DOMESTICO_RESIDENCIAL_H3 | 2009-02 | 3,272.58 | 58.24 |

The highest **percentage** is COMERCIAL_IRM (66.67% in several months),
while the highest **volume** is COMERCIAL_H3 in mid-2014 because it is a larger
zone. Both dimensions matter: percentage finds abnormal zones, volume finds
where the most water is actually lost.

![Five worst zone trends](charts/03_top_zone_trends.png)

---

## Q2. Where and when do sudden period-over-period drops or high-loss alerts occur most frequently?

![Alerts by type and severity](charts/04_alerts_by_type_severity.png)

- Total alerts created: **1,075** — 886 HIGH_LOSS, 184 SUDDEN_DROP, 5
  FORECAST_RISK. At the end of the demo, 1,071 are still open, 2 resolved and
  2 dismissed.
- HIGH_LOSS alerts are concentrated in **COMERCIAL_EQ (74)**,
  **DOMESTICO_BAJA_MX (74)**, **DOMESTICO_BAJA_H2 (73)**,
  **COMERCIAL_IRM (72)** and **COMERCIAL_MX (70)**.
- Alert frequency declines over time: HIGH_LOSS alerts fall from **160 in 2009**
  to **48 in 2015**, and SUDDEN_DROP falls from **36 in 2009** to **19 in 2015**.
  This matches the falling network loss percentage in Q3 and suggests the
  earlier years contain more unstable readings.
- The alerts are written automatically by triggers, so the field officer sees
  them in `vw_active_alerts` without running a report.

---

## Q3. How do supply, consumption and loss rates compare across zones and periods?

![Monthly network volume and loss](charts/02_monthly_loss_trend.png)

- Network-wide, the loaded period has **14.67%** estimated loss.
- The monthly loss percentage fell from **22.03% in 2009-01** to **8.50% in
  2015-12**, with a low of 7.78% in 2015-10 and a high of 22.03% in 2009-01.
- In the last 12 periods (2015), billed volume ranged from about **58,402 m³**
  (2015-10) to **76,698 m³** (2015-07), while loss stayed between **7.78% and
  11.55%**.
- Zone averages range from **38.89%** (COMERCIAL_IRM) down to below 5% in the
  best-performing zones. The spread is much wider between zones than between
  months, so zone-level targeting is more useful than a single network average.
- Because supply is estimated from missing/zero readings, the worst apparent
  zones should be inspected for metering problems before large repair budgets
  are approved.

---

## Q4. How many raw rows were loaded versus rejected, and what were the top rejection reasons?

![ETL loaded vs rejected](charts/07_etl_quality.png)

| Metric | Value |
|---|---:|
| Raw staging rows read | 252,000 |
| Clean rows loaded | 203,521 (80.76%) |
| Rejected rows | 48,479 (19.24%) |
| Zone-period records produced | 2,604 |
| Meters sampled | 3,000 × 84 months |

| Rejection code | Rows | Reason |
|---|---:|---|
| DUPLICATE | 29,904 | Same meter/period/reading already exists in the batch |
| MISSING_READING | 18,575 | Blank/NA meter reading |

Every rejected row is preserved in `etl_rejected_rows` with its batch, meter,
period, raw value and reason. The batch header in `etl_batches` stores the
read/loaded/rejected totals and timing.

---

## Q5. Using two forecasting methods, what is the projected demand and loss trend for the next period, and which zones risk crossing thresholds first?

![Two-method forecast](charts/05_forecast_comparison.png)

![Forecast error comparison](charts/06_forecast_error_comparison.png)

Two methods are implemented in PL/SQL and back-tested on the last three periods:

| Method | Zones | Avg MAE (loss points) | Avg weighted MAPE | HIGH_RISK rows |
|---|---:|---:|---:|---:|
| MOVING_AVG_3 (3-month average) | 31 | 2.97 | 60.74% | 3 |
| LINEAR_REGRESSION (12-month trend) | 31 | 3.75 | 65.62% | 2 |

- The **moving average** has the lower average MAE on this sample, but both
  methods agree on the two most dangerous zones.
- For **2016-01**, COMERCIAL_IRM is predicted at **33.33%** loss by both
  methods (HIGH_RISK), DOMESTICO_BAJA_H1 at **22.22%** (HIGH_RISK) and
  COMERCIAL_H3 at **21.43%** by the moving average (HIGH_RISK).
- COMERCIAL_CU (~19.7%), COMERCIAL_H3 regression (~16.9%) and COMERCIAL_MX
  (~16.2%) are WARNING-level and should be watched.
- The weighted MAPE is high because several zones have near-zero measured loss;
  MAE is the primary comparison metric and is reported alongside MAPE.
- The `trg_forecast_alert` trigger automatically inserts FORECAST_RISK alerts
  for WARNING/HIGH_RISK predictions, so risky zones appear in the field
  officer's active-alert list as soon as the forecast is stored.

---

## Three Main Findings

1. **Losses are concentrated in a few zones.** COMERCIAL_IRM averages 38.89%
   loss (max 66.67%), and COMERCIAL_H3 produces the largest single-month loss
   volume (3,773.33 m³ in 2014-07). Targeting these zones gives the largest
   return for a limited inspection budget.
2. **Data quality is a major driver of apparent loss.** 19.24% of staging rows
   are rejected (mostly duplicates and missing readings), and 8.36% of observed
   meter-months are missing with another 6.04% reading zero. High-loss zones
   should be checked for meter/reading faults before assuming physical leakage.
3. **Both prediction methods agree on the riskiest zones.** The moving average
   has the lower MAE (2.97 vs 3.75), and both methods flag COMERCIAL_IRM and
   DOMESTICO_BAJA_H1 as HIGH_RISK for 2016-01. The system automatically creates
   FORECAST_RISK alerts, turning the prediction into an operational action.

The same findings are regenerated from live data in
[`findings.md`](findings.md).
