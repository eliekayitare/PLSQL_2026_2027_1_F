import os
import oracledb
import pandas as pd
import numpy as np
import matplotlib.pyplot as plt
import seaborn as sns
from sklearn.model_selection import train_test_split
from sklearn.ensemble import RandomForestRegressor, GradientBoostingRegressor
from sklearn.metrics import mean_absolute_error, root_mean_squared_error, r2_score

DB_USER = "smarttransit"
DB_PASSWORD = "Transit2026#"
DB_DSN = "localhost:1521/XEPDB1"

os.makedirs("docs", exist_ok=True)

print("Connecting to Oracle 21c SMARTTRANSIT database...")
conn = oracledb.connect(user=DB_USER, password=DB_PASSWORD, dsn=DB_DSN)

query = '''
SELECT 
    t.TRIP_LOG_ID,
    t.ROUTE_ID,
    r.PUBLISHED_LINE_NAME,
    r.DIRECTION_REF,
    t.STOP_ID,
    s.STOP_NAME,
    t.VEHICLE_REF,
    t.RECORDED_AT,
    EXTRACT(HOUR FROM t.RECORDED_AT) AS HOUR_OF_DAY,
    TO_CHAR(t.RECORDED_AT, 'D') AS DAY_OF_WEEK,
    t.DELAY_MINUTES,
    t.DISTANCE_FROM_STOP,
    t.PROXIMITY_TEXT,
    t.TRIP_STATUS
FROM BUS_TRIP_LOGS t
JOIN BUS_ROUTES r ON t.ROUTE_ID = r.ROUTE_ID
JOIN BUS_STOPS s ON t.STOP_ID = s.STOP_ID
'''

df = pd.read_sql(query, conn)
print(f"Loaded {len(df):,} cleaned telemetry records from Oracle.")

sns.set_theme(style="whitegrid")
fig, axes = plt.subplots(2, 2, figsize=(15, 10))
fig.suptitle("Smart Transit Analytics: MTA Bus Delay & Demand Insights (N = 23,703)", fontsize=15, fontweight="bold")

top_routes = (
    df.groupby("PUBLISHED_LINE_NAME")["DELAY_MINUTES"]
    .agg(["mean", "count"])
    .query("count >= 20")
    .sort_values("mean", ascending=False)
    .head(10)
    .reset_index()
)
sns.barplot(data=top_routes, x="mean", y="PUBLISHED_LINE_NAME", ax=axes[0, 0], palette="Reds_r", hue="PUBLISHED_LINE_NAME", legend=False)
axes[0, 0].set_title("Top 10 Routes by Average Delay (Min >= 20 Trips)")
axes[0, 0].set_xlabel("Average Delay (Minutes)")
axes[0, 0].set_ylabel("Bus Route")

hourly = df.groupby("HOUR_OF_DAY")["DELAY_MINUTES"].mean().reset_index()
sns.lineplot(data=hourly, x="HOUR_OF_DAY", y="DELAY_MINUTES", marker="o", linewidth=2.5, color="#1f77b4", ax=axes[0, 1])
axes[0, 1].axhline(0, color="gray", linestyle="--", linewidth=1)
axes[0, 1].set_title("Average Delay by Hour of Day (24-Hour Cycle)")
axes[0, 1].set_xlabel("Hour of Day (0 - 23)")
axes[0, 1].set_ylabel("Mean Delay (Minutes)")
axes[0, 1].set_xticks(range(0, 24, 2))

status_counts = df["TRIP_STATUS"].value_counts()
colors = ["#2ca02c", "#1f77b4", "#ff7f0e", "#d62728"]
axes[1, 0].pie(
    status_counts.values,
    labels=status_counts.index,
    autopct="%1.1f%%",
    startangle=140,
    colors=colors[:len(status_counts)]
)
axes[1, 0].set_title("Trip Punctuality Breakdown")

df["DIST_BIN"] = pd.cut(df["DISTANCE_FROM_STOP"], bins=[-1, 50, 200, 500, 1000, 10000], labels=["0-50m", "50-200m", "200-500m", "500m-1km", ">1km"])
dist_delay = df.groupby("DIST_BIN", observed=False)["DELAY_MINUTES"].mean().reset_index()
sns.barplot(data=dist_delay, x="DIST_BIN", y="DELAY_MINUTES", ax=axes[1, 1], palette="Blues_d", hue="DIST_BIN", legend=False)
axes[1, 1].set_title("Mean Delay by Proximity Distance to Next Stop")
axes[1, 1].set_xlabel("Distance from Stop")
axes[1, 1].set_ylabel("Mean Delay (Minutes)")

plt.tight_layout(rect=[0, 0, 1, 0.96])
chart_path = "docs/07_delay_analytics_charts.png"
plt.savefig(chart_path, dpi=200)
plt.close()
print(f"Saved analytical charts to {chart_path}")

features = ["ROUTE_ID", "DIRECTION_REF", "STOP_ID", "HOUR_OF_DAY", "DISTANCE_FROM_STOP"]
df_ml = df[features + ["DELAY_MINUTES"]].dropna().copy()
df_ml["HOUR_OF_DAY"] = df_ml["HOUR_OF_DAY"].astype(int)

X = df_ml[features]
y = df_ml["DELAY_MINUTES"]

X_train, X_test, y_train, y_test = train_test_split(X, y, test_size=0.2, random_state=42)

rf_model = RandomForestRegressor(n_estimators=80, max_depth=12, random_state=42, n_jobs=-1)
rf_model.fit(X_train, y_train)
rf_preds = rf_model.predict(X_test)

gb_model = GradientBoostingRegressor(n_estimators=100, max_depth=5, learning_rate=0.1, random_state=42)
gb_model.fit(X_train, y_train)
gb_preds = gb_model.predict(X_test)

print("\n=== MODEL EVALUATION COMPARISON (Delay Minutes Prediction) ===")
for name, preds in [("Random Forest Regressor", rf_preds), ("Gradient Boosting Regressor", gb_preds)]:
    mae = mean_absolute_error(y_test, preds)
    rmse = root_mean_squared_error(y_test, preds)
    r2 = r2_score(y_test, preds)
    print(f"{name:28s} | MAE: {mae:.2f} mins | RMSE: {rmse:.2f} mins | R2: {r2:.4f}")

cursor = conn.cursor()
cursor.execute("DELETE FROM DELAY_PREDICTIONS")

route_sample = (
    df.groupby(["ROUTE_ID", "PUBLISHED_LINE_NAME", "STOP_ID", "HOUR_OF_DAY"], as_index=False)
    .agg(DIRECTION_REF=("DIRECTION_REF", "first"), DISTANCE_FROM_STOP=("DISTANCE_FROM_STOP", "mean"), TRIP_VOL=("TRIP_LOG_ID", "count"), DAY_OF_WEEK=("DAY_OF_WEEK", "first"))
    .sort_values("TRIP_VOL", ascending=False)
    .head(50)
)
route_sample["HOUR_OF_DAY"] = route_sample["HOUR_OF_DAY"].astype(int)
route_sample["PRED_DELAY_RF"] = rf_model.predict(route_sample[features])

insert_sql = '''
INSERT INTO DELAY_PREDICTIONS (
    ROUTE_ID, TARGET_HOUR, DAY_TYPE, MODEL_NAME, PREDICTED_DELAY_MIN, RISK_LEVEL
) VALUES (:1, :2, :3, :4, :5, :6)
'''

rows_to_insert = []
for _, row in route_sample.iterrows():
    pred_delay = round(float(row["PRED_DELAY_RF"]), 2)
    day_type = "WEEKEND" if str(row["DAY_OF_WEEK"]) in ("1", "7") else "WEEKDAY"
    risk_lvl = "CRITICAL" if pred_delay >= 15 else ("HIGH" if pred_delay >= 8 else ("MODERATE" if pred_delay >= 3 else "LOW"))
    rows_to_insert.append((
        int(row["ROUTE_ID"]),
        int(row["HOUR_OF_DAY"]),
        day_type,
        "RandomForestRegressor_v1",
        pred_delay,
        risk_lvl
    ))

cursor.executemany(insert_sql, rows_to_insert)
conn.commit()
print(f"\nInserted {len(rows_to_insert)} ML delay & risk forecasts into Oracle DELAY_PREDICTIONS.")

cursor.close()
conn.close()
