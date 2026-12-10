"""Forecast of a daily count (High risk cases, screenings, hypertension...) for the next days.
Two methods are compared on the last days of the history (held out), and the better one is used:
  moving_average   the average of the last 7 days
  linear_trend     a straight line through the history (least squares)
"""
import numpy as np
import pandas as pd


def _moving_average(train, steps, window=7):
    return np.full(steps, float(train.tail(window).mean()))


def _linear_trend(train, steps):
    x = np.arange(len(train))
    slope, intercept = np.polyfit(x, train.values.astype(float), 1)
    future = np.arange(len(train), len(train) + steps)
    return slope * future + intercept


METHODS = {"moving_average": _moving_average, "linear_trend": _linear_trend}


def forecast_daily(series, horizon=7, test_days=7):
    """series: counts per day (index = dates). Returns (comparison table, best method name, forecast Series) or None."""
    s = series.astype(float).copy()
    s.index = pd.to_datetime(s.index)
    s = s.reindex(pd.date_range(s.index.min(), s.index.max(), freq="D"), fill_value=0.0)
    if len(s) < test_days + 7:
        return None
    train, hold = s.iloc[:-test_days], s.iloc[-test_days:]
    rows = []
    for name, fn in METHODS.items():
        pred = np.clip(fn(train, test_days), 0, None)
        rows.append({"method": name, "test_days": test_days, "mae": round(float(np.abs(pred - hold.values).mean()), 2)})
    table = pd.DataFrame(rows)
    best = table.loc[table["mae"].idxmin(), "method"]
    table["selected"] = np.where(table["method"] == best, "yes", "")
    future_idx = pd.date_range(s.index.max() + pd.Timedelta(days=1), periods=horizon, freq="D")
    values = np.clip(METHODS[best](s, horizon), 0, None)
    return table, best, pd.Series(np.round(values, 1), index=future_idx)
