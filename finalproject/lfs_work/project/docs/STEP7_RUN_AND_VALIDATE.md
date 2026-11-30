# Step 7 – Prediction (Q6): run and validate

**Question Q6:** What will youth (16-30) unemployment be in the next 2 years, and which forecasting method is more reliable?

## What was added

| File | What it does |
|---|---|
| `sql/19_forecast_pkg.sql` | `V_Q6_SERIES` (yearly youth rate: all youth, women, men), `FORECAST_PKG` (LINEAR and HOLT, backtest, forecast 2026-2027 into `FORECAST`), trigger 7 `trg_forecast_alert` |
| `sql/20_test_forecast.sql` | runs the forecast, shows the backtest and the forecast, answers Q6 in plain words, tests permissions, the constraint and trigger 7, shows the history |
| `sql/install_all.sql` | now also builds and runs the forecast |
| `notebook/analysis.ipynb` | Q6 chart `q6_forecast.png` + the Q6 row in "Measures to be taken" |

## How the prediction works

- **LINEAR**: the best straight line through all past years.
- **HOLT**: keeps a level and a trend and updates them every year (alpha 0.8, beta 0.2), so recent years count more.
- **Backtest**: hide 2023-2025, predict them from 2017-2022, average miss = **MAE**. Smaller MAE wins (`is_selected = 'Y'`).
- The MAE is shown as the ± range of the forecast.
- **Trigger 7**: when a chosen forecast is above `YOUTH_UR_ALERT_PCT` (20%), an alert is created (once, not repeated).

## Run (SQL Developer, as LFS_OWNER, F5)

1. `19_forecast_pkg.sql` → 3 objects VALID, no rows in `user_errors`.
2. `20_test_forecast.sql`

## Expected output of 20_test_forecast.sql

Backtest (MAE in points):

| Group | HOLT | LINEAR | Chosen |
|---|---|---|---|
| ALL | 7.43 | 10.48 | HOLT |
| Female | 7.71 | 10.90 | HOLT |
| Male | 7.28 | 10.21 | HOLT |

Forecast (HOLT):

| Group | 2026 | 2027 |
|---|---|---|
| ALL | 13.64 | 11.96 |
| Female | 16.52 | 14.69 |
| Male | 11.08 | 9.54 |

Plain words:
- Q6a. Better method in the backtest: HOLT (average miss 7.43 points, the other method 10.48).
- Q6b. Youth unemployment was 14.7% in 2025; it is predicted at 13.64% in 2026 and 11.96% in 2027 (+/- 7.43 points).
- Q6c. Below the alert limit of 20%.

Tests: every line starts with `OK`:
- officer1 runs the forecast → ORA-20003 (not allowed); officer1 views → allowed
- forecast of 150% → ORA-02290 (check constraint)
- limit 20% → 0 alerts; limit 15% → 1 alert: *Predicted youth unemployment for Female in 2026 is 16.52% (HOLT), above the limit of 15%.*; 3rd run → no duplicate; limit back to 20%

History: FORECAST runs by analyst1 and PARAM_CHANGE 20 -> 15 and 15 -> 20 by admin.

## Honest limits (say this in the presentation)

- Only 9 yearly points, with a big shock in 2020-2021, so the error is large (about ±7 points).
- Both methods only continue the past; they cannot predict a new shock. Use the forecast as a **direction**, not an exact number.
