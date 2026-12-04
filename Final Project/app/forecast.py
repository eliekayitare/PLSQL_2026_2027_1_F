import numpy as np
import pandas as pd
import oracledb
import db

MIN_VALUES = 44
EVAL_POINTS = 30
MA_WINDOW = 7
LT_WINDOW = 14
HORIZON = 7


def load_series():
    sql = ("select station_id, reading_date, pm25 from owner.v_ai_readings "
           "where pm25 is not null order by station_id, reading_date")
    df = db.query_view(sql)
    series = {}
    last_date = {}
    for sid, grp in df.groupby("STATION_ID"):
        vals = grp["PM25"].astype(float).tolist()
        if len(vals) >= MIN_VALUES:
            series[sid] = vals
            last_date[sid] = grp["READING_DATE"].max()
    return series, last_date


def predict_moving_average(prev):
    return float(np.mean(prev[-MA_WINDOW:]))


def predict_linear_trend(prev):
    y = np.array(prev[-LT_WINDOW:], dtype=float)
    x = np.arange(len(y))
    coeffs = np.polyfit(x, y, 1)
    return float(np.polyval(coeffs, len(y)))


def evaluate(series):
    ma_errors = []
    lt_errors = []
    for vals in series.values():
        n = len(vals)
        for i in range(n - EVAL_POINTS, n):
            prev = vals[:i]
            if len(prev) < LT_WINDOW:
                continue
            actual = vals[i]
            ma_errors.append(abs(actual - predict_moving_average(prev)))
            lt_errors.append(abs(actual - predict_linear_trend(prev)))
    ma_mae = float(np.mean(ma_errors))
    lt_mae = float(np.mean(lt_errors))
    return ma_mae, lt_mae


def forecast_station(vals, method):
    work = list(vals)
    preds = []
    for _ in range(HORIZON):
        if method == "MOVING_AVERAGE":
            p = predict_moving_average(work)
        else:
            p = predict_linear_trend(work)
        p = max(p, 0.0)
        preds.append(round(p, 2))
        work.append(p)
    return preds


def run_forecast(admin_user_id):
    series, last_date = load_series()
    ma_mae, lt_mae = evaluate(series)
    winner = "MOVING_AVERAGE" if ma_mae <= lt_mae else "LINEAR_TREND"

    conn = db.app_connection()
    count = 0
    try:
        cur = conn.cursor()
        cur.callproc("owner.pkg_forecast.clear_forecasts", [admin_user_id])
        for sid, vals in series.items():
            preds = forecast_station(vals, winner)
            base = last_date[sid]
            for h, p in enumerate(preds, start=1):
                fdate = (pd.Timestamp(base) + pd.Timedelta(days=h)).to_pydatetime()
                cur.callproc("owner.pkg_forecast.save_forecast",
                             [admin_user_id, sid, fdate, float(p), winner])
                count += 1
        conn.commit()
    except oracledb.DatabaseError:
        conn.rollback()
        raise
    finally:
        conn.close()

    return {
        "stations": len(series),
        "ma_mae": round(ma_mae, 3),
        "lt_mae": round(lt_mae, 3),
        "winner": winner,
        "forecasts": count,
    }