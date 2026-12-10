"""
AgriTrack Rwanda - web/ml/train_model.py
Machine learning: predict the harvest (kg) of a crop on a plot.

Steps (as in the course, Module 4):
  1. read the checked harvests from Oracle (view V_ML_HARVEST)
  2. features -> target; encode the text categories as numbers (one-hot)
  3. split: 80% to train, 20% to test (random: one season, no dates to leak)
  4. train two models on the same data: Linear regression vs Random forest
  5. measure both on train AND test: MAE, RMSE (kg) and R2
  6. choose the model with the best test MAE whose train/test gap is small
  7. save the scores (MODEL_RUN) and the predictions (HARVEST_PREDICTION)
     in Oracle, and the chosen model in harvest_model.joblib for the website

Run (once, or after new data), inside web/ with (.venv) active:
    python ml/train_model.py
It connects as the owner AGRITRACK (OWNER_USER / OWNER_PASSWORD in .env):
training is developer work, not something website users do.
"""
import os
import time

import joblib
import numpy as np
import oracledb
import pandas as pd
from dotenv import load_dotenv
from sklearn.compose import ColumnTransformer
from sklearn.ensemble import RandomForestRegressor
from sklearn.linear_model import LinearRegression
from sklearn.metrics import mean_absolute_error, mean_squared_error, r2_score
from sklearn.model_selection import train_test_split
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OneHotEncoder

load_dotenv()
HERE = os.path.dirname(os.path.abspath(__file__))
MODEL_FILE = os.path.join(HERE, "harvest_model.joblib")

CATEGORIES = ["crop_name", "district_name", "province_name", "irrigated",
              "seed_type", "sowing_period", "farmer_type", "sex"]
NUMBERS = ["log_area", "age"]


def features(df):
    """The model's input columns, prepared the same way for training and for the website."""
    X = df[CATEGORIES].astype(str).copy()
    X["log_area"] = np.log1p(df["area_sqm"].astype(float))   # areas go from 1 m2 to 1,000,000 m2
    X["age"] = df["age"].astype(float).fillna(40)            # groups have no age
    return X


def scores(y_log_true, y_log_pred):
    """MAE and RMSE in kg (back from log), R2 on the log scale."""
    kg_true, kg_pred = np.expm1(y_log_true), np.expm1(y_log_pred)
    return (mean_absolute_error(kg_true, kg_pred),
            float(np.sqrt(mean_squared_error(kg_true, kg_pred))),
            r2_score(y_log_true, y_log_pred))


def main():
    conn = oracledb.connect(user=os.getenv("OWNER_USER", "agritrack"),
                            password=os.getenv("OWNER_PASSWORD"),
                            dsn=os.getenv("DB_DSN"))
    cur = conn.cursor()

    # 1. data: only checked harvests with a real kg (no PENDING test entries)
    cur.execute("""SELECT * FROM v_ml_harvest
                   WHERE status IN ('APPROVED','LOCKED') AND qty_kg > 0""")
    df = pd.DataFrame(cur.fetchall(), columns=[c[0].lower() for c in cur.description])
    print(f"1. {len(df):,} checked harvests read from Oracle")

    # 2. features and target
    X, y = features(df), np.log1p(df["qty_kg"].astype(float))

    # 3. split 80 / 20
    X_tr, X_te, y_tr, y_te, id_tr, id_te = train_test_split(
        X, y, df["harvest_id"], test_size=0.2, random_state=42)
    print(f"2. train {len(X_tr):,} rows, test {len(X_te):,} rows")

    # 4. two models, same data
    encode = ColumnTransformer(
        [("cat", OneHotEncoder(handle_unknown="ignore", min_frequency=10), CATEGORIES)],
        remainder="passthrough")
    candidates = {
        "Linear regression": LinearRegression(),
        "Random forest": RandomForestRegressor(n_estimators=120, min_samples_leaf=5,
                                               max_features=0.5, n_jobs=-1, random_state=42),
    }

    results = []
    for name, model in candidates.items():
        start = time.time()
        pipe = Pipeline([("encode", encode), ("model", model)]).fit(X_tr, y_tr)
        mae_tr, rmse_tr, r2_tr = scores(y_tr, pipe.predict(X_tr))
        mae_te, rmse_te, r2_te = scores(y_te, pipe.predict(X_te))
        results.append(dict(name=name, pipe=pipe, mae_tr=mae_tr, rmse_tr=rmse_tr, r2_tr=r2_tr,
                            mae_te=mae_te, rmse_te=rmse_te, r2_te=r2_te))
        print(f"3. {name:18} train: MAE {mae_tr:9,.0f} kg  RMSE {rmse_tr:10,.0f} kg  R2 {r2_tr:.3f} | "
              f"test: MAE {mae_te:9,.0f} kg  RMSE {rmse_te:10,.0f} kg  R2 {r2_te:.3f}  "
              f"({time.time() - start:.0f}s)")

    # 5. choose: best test MAE, unless it overfits badly (train R2 far above test R2)
    ok = [r for r in results if r["r2_tr"] - r["r2_te"] < 0.25] or results
    best = min(ok, key=lambda r: r["mae_te"])
    print(f"4. chosen: {best['name']} (lowest test MAE, train/test R2 gap "
          f"{best['r2_tr'] - best['r2_te']:.2f})")

    # 6. save the scores in MODEL_RUN
    ids = {}
    for r in results:
        model_id = cur.var(int)
        cur.execute("""INSERT INTO model_run (model_name, train_rows, test_rows,
                         mae_train, rmse_train, r2_train, mae_test, rmse_test, r2_test, chosen)
                       VALUES (:1, :2, :3, :4, :5, :6, :7, :8, :9, :10)
                       RETURNING model_id INTO :11""",
                    [r["name"], len(X_tr), len(X_te), round(r["mae_tr"], 2), round(r["rmse_tr"], 2),
                     round(r["r2_tr"], 4), round(r["mae_te"], 2), round(r["rmse_te"], 2),
                     round(r["r2_te"], 4), "Y" if r is best else "N", model_id])
        ids[r["name"]] = model_id.getvalue()[0]

    # 7. predictions of the chosen model for every checked harvest
    pred_kg = np.expm1(best["pipe"].predict(X)).clip(min=0).round(2)
    test_ids = set(id_te)
    rows = [(int(h), ids[best["name"]], float(p), "Y" if h in test_ids else "N")
            for h, p in zip(df["harvest_id"], pred_kg)]
    cur.execute("DELETE FROM harvest_prediction")
    cur.executemany("""INSERT INTO harvest_prediction (harvest_id, model_id, predicted_kg, in_test_set)
                       VALUES (:1, :2, :3, :4)""", rows, batcherrors=True)
    conn.commit()
    print(f"5. {len(rows):,} predictions saved in HARVEST_PREDICTION, scores in MODEL_RUN")

    joblib.dump({"pipe": best["pipe"], "model_id": ids[best["name"]], "name": best["name"]},
                MODEL_FILE, compress=3)            # compressed: a forest is large
    print(f"6. chosen model saved in {MODEL_FILE} for the website")
    conn.close()


if __name__ == "__main__":
    main()