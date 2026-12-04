# FILE: forecast_and_charts.py
# PROJECT: Verified Property and Broker Registry (INSY 8311)
# AUTHOR: Ineza Ange Promise (ID: 29803)

import os
import oracledb
import pandas as pd
import numpy as np
import matplotlib.pyplot as plt
from sklearn.linear_model import LinearRegression
from sklearn.metrics import mean_absolute_error

# Configured directly from your SQL Developer 'Lecturer' connection
DB_USER = "lecturer"
DB_PASS = "AUCA2025"  # <-- Replace with your 8-character lecturer password
DB_DSN  = "localhost:1521/XEPDB1"

os.makedirs("charts", exist_ok=True)
conn = oracledb.connect(user=DB_USER, password=DB_PASS, dsn=DB_DSN)

# 1. Generate Charts Answering the Proposal Questions
df_q1 = pd.read_sql("SELECT * FROM VW_Q1_TOWN_AVG_PRICES FETCH FIRST 10 ROWS ONLY", conn)
plt.figure(figsize=(10, 5))
plt.barh(df_q1["TOWN"][::-1], df_q1["AVG_SALE_PRICE"][::-1], color="#1f77b4")
plt.title("Q1: Top 10 West Midlands Towns by Average Sale Price (GBP)")
plt.xlabel("Average Sale Price (GBP)")
plt.tight_layout()
plt.savefig("charts/q1_top_towns_price.png", dpi=150)
plt.close()

df_q2 = pd.read_sql("""
    SELECT year_month, SUM(sales_volume) AS volume,
           SUM(avg_price * sales_volume) / SUM(sales_volume) AS weighted_avg_price
      FROM VW_Q2_MONTHLY_PRICE_TRENDS
     GROUP BY year_month
     ORDER BY year_month
""", conn)
plt.figure(figsize=(10, 4))
plt.plot(df_q2["YEAR_MONTH"], df_q2["WEIGHTED_AVG_PRICE"], marker="o", color="#2ca02c")
plt.xticks(rotation=45)
plt.title("Q2: Month-by-Month Property Price Trend")
plt.ylabel("Weighted Avg Price (GBP)")
plt.tight_layout()
plt.savefig("charts/q2_monthly_trend.png", dpi=150)
plt.close()

df_q3 = pd.read_sql("SELECT * FROM VW_Q3_PROPERTY_TYPE_VOLUME", conn)
plt.figure(figsize=(7, 5))
plt.bar(df_q3["TYPE_NAME"], df_q3["TOTAL_SALES"], color="#ff7f0e")
plt.title("Q3: Sales Volume by Property Type")
plt.ylabel("Number of Sales")
plt.tight_layout()
plt.savefig("charts/q3_property_types.png", dpi=150)
plt.close()

df_q5 = pd.read_sql("SELECT * FROM VW_Q5_NEW_BUILD_BY_TOWN FETCH FIRST 10 ROWS ONLY", conn)
plt.figure(figsize=(10, 5))
plt.barh(df_q5["TOWN"][::-1], df_q5["NEW_BUILD_SALES"][::-1], color="#9467bd")
plt.title("Q5: Top Towns by New-Build Sales Volume")
plt.xlabel("New-Build Sales Count")
plt.tight_layout()
plt.savefig("charts/q5_new_builds_by_town.png", dpi=150)
plt.close()

# 2. Compare 3-Month Moving Average vs. Linear Regression & Merge into PRICE_FORECASTS
df_ts = pd.read_sql("""
    SELECT sale_month, town, type_code, avg_price
      FROM VW_Q2_MONTHLY_PRICE_TRENDS
     WHERE sales_volume >= 5
     ORDER BY town, type_code, sale_month
""", conn)

cursor = conn.cursor()
updated_count = 0
ma_wins = 0
lr_wins = 0

for (town, type_code), grp in df_ts.groupby(["TOWN", "TYPE_CODE"]):
    grp = grp.sort_values("SALE_MONTH").reset_index(drop=True)
    if len(grp) < 6:
        continue

    y = grp["AVG_PRICE"].values
    X = np.arange(len(y)).reshape(-1, 1)

    X_train, X_test = X[:-2], X[-2:]
    y_train, y_test = y[:-2], y[-2:]

    # Method A: 3-Month Moving Average
    ma_pred = np.repeat(np.mean(y_train[-3:]), len(y_test))
    mae_ma = mean_absolute_error(y_test, ma_pred)

    # Method B: Linear Regression
    lr = LinearRegression().fit(X_train, y_train)
    lr_pred = lr.predict(X_test)
    mae_lr = mean_absolute_error(y_test, lr_pred)

    next_idx = np.array([[len(y)]])
    if mae_lr <= mae_ma:
        chosen_model = "LinearRegression"
        best_mae = float(mae_lr)
        next_price = float(lr.predict(next_idx)[0])
        lr_wins += 1
    else:
        chosen_model = "3MonthMovingAvg"
        best_mae = float(mae_ma)
        next_price = float(np.mean(y[-3:]))
        ma_wins += 1

    next_month = (grp["SALE_MONTH"].max() + pd.DateOffset(months=1)).to_pydatetime()

    cursor.execute("""
        MERGE INTO PRICE_FORECASTS pf
        USING (SELECT :town AS town, :tc AS type_code, :fm AS forecast_month FROM dual) src
           ON (pf.town = src.town AND pf.type_code = src.type_code AND pf.forecast_month = src.forecast_month)
        WHEN MATCHED THEN
            UPDATE SET predicted_price = :pp, model_used = :mu, mae_score = :mae, created_at = SYSTIMESTAMP
        WHEN NOT MATCHED THEN
            INSERT (town, type_code, forecast_month, predicted_price, model_used, mae_score)
            VALUES (:town, :tc, :fm, :pp, :mu, :mae)
    """, town=town, tc=type_code, fm=next_month, pp=round(max(next_price, 10000), 2), mu=chosen_model, mae=round(best_mae, 2))
    updated_count += 1

conn.commit()
cursor.close()
conn.close()

print(f"Charts saved to charts/ folder!")
print(f"Model Comparison -> LinearRegression won {lr_wins} series | 3MonthMovingAvg won {ma_wins} series")
print(f"Merged {updated_count} winning forecasts into Oracle PRICE_FORECASTS table.")