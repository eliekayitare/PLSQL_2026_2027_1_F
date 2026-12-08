# 5. Complaint forecasting (Q6)

Implemented in `PREDICTION_PKG.RUN_FORECAST` (file `16_body_reporting_prediction.sql`). Results are stored in
PREDICTION_RUNS and PREDICTIONS and shown on the compliance dashboard ("Predictions").

## 5.1 Data preparation

1. Monthly complaint counts come from `V_Q6_MONTHLY_COMPLAINTS` (`TRUNC(filed_at,'MM')`).
2. **Incomplete months are removed.** A month is complete when its order volume is at least
   `PRED_MIN_MONTH_SHARE` (10%) of the median monthly volume. This removes the thin start of the Olist data
   (late 2016) and its cut-off (September–October 2018), which would otherwise look like a collapse in complaints.
3. The longest run of **consecutive** complete months ending at the last complete month is kept. Month index
   x = 1…n.

## 5.2 Methods

* **Moving average (MA):** forecast(t) = mean of the previous `PRED_MA_WINDOW` (3) months.
* **Linear regression (LR):** ordinary least squares y = a + b·x on all months before t:
  b = (nΣxy − ΣxΣy)/(nΣx² − (Σx)²), a = (Σy − bΣx)/n. Negative forecasts are clipped to 0.
  (Oracle's `REGR_SLOPE`/`REGR_INTERCEPT` give the same coefficients and can be used to cross-check.)

## 5.3 Evaluation

**Walk-forward back-test** on the last `PRED_TEST_MONTHS` (6) months: for every test month t, both models are
trained only on months before t, then predict t. MAE = mean |actual − predicted| over the 6 months. The method
with the lower MAE is marked `is_best='Y'`. Each back-test row (actual, predicted, absolute error) is stored, so
the MAE can be recomputed (test PR03).

## 5.4 Forecast

Both models are refitted on all n months and predict month n+1, which is called "next month". **For the Olist
history this is the month after the last complete month (the Olist orders thin out after August 2018, so expect
September 2018; confirm it from your run). It is not the calendar month of today.**
Complaints entered live in SokoTrust become part of the series automatically. The job `SOKO_FORECAST_JOB`
re-runs the forecast monthly.

## 5.5 Results

Run `50_run_import.sql` (or `SELECT * FROM v_q6_latest_forecast`) and copy the two forecasts, their MAE and
the best method into the final report. No results are written here, because they must come from your
database run.
