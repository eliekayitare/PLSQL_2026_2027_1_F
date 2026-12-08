import os
import oracledb
import pandas as pd
import numpy as np
import matplotlib.pyplot as plt
import seaborn as sns
from sklearn.model_selection import train_test_split
from sklearn.ensemble import RandomForestRegressor
from sklearn.metrics import mean_absolute_error, r2_score

# Ensure output directory exists
os.makedirs("analytics/charts", exist_ok=True)
sns.set_theme(style="whitegrid", palette="viridis")

# Read-only Oracle connection (verify against scripts/load_to_staging.py)
DB_USER = os.getenv("ORACLE_USER", "lecturer")
DB_PASS = os.getenv("ORACLE_PASS", "auca2026")
DB_DSN  = os.getenv("ORACLE_DSN", "localhost:1521/XEPDB1")


def fetch_analytics_data():
    with oracledb.connect(user=DB_USER, password=DB_PASS, dsn=DB_DSN) as conn:
        # 1. Call PL/SQL SYS_REFCURSOR procedure from PKG_ENERGY_ANALYTICS
        with conn.cursor() as cur:
            out_cursor = cur.var(oracledb.CURSOR)
            cur.callproc("pkg_energy_analytics.get_district_kpi_report", [out_cursor])
            ref_cur = out_cursor.getvalue()
            cols = [desc[0].lower() for desc in ref_cur.description]
            district_df = pd.DataFrame(ref_cur.fetchall(), columns=cols)

        # 2. Read-only query joining cleaned sessions, chargers, stations, and weather logs
        sessions_query = """
            SELECT
                cs.session_id,
                EXTRACT(HOUR FROM cs.start_time) AS start_hour,
                TO_CHAR(cs.start_time, 'DY', 'NLS_DATE_LANGUAGE=ENGLISH') AS day_of_week,
                cs.energy_kwh,
                cs.electricity_cost_rwf,
                cs.service_charge_rwf,
                cs.total_amount_rwf,
                cs.actual_payment_rwf,
                cs.is_full_charge,
                cs.is_user_stop,
                c.connector_type,
                c.power_rating_kw,
                s.station_name,
                d.district_name,
                w.temperature_c,
                w.humidity_pct,
                w.precipitation_mm
            FROM charging_sessions cs
            JOIN chargers c                  ON c.charger_id = cs.charger_id
            JOIN stations s                  ON s.station_id = c.station_id
            JOIN districts d                 ON d.district_id = s.district_id
            LEFT JOIN session_weather_logs w ON w.session_id = cs.session_id
            WHERE cs.session_status = 'COMPLETED'
        """
        sessions_df = pd.read_sql(sessions_query, conn)

        # 3. Read-only fault summary
        faults_query = """
            SELECT fault_category, resolution_status, COUNT(*) AS incident_count
            FROM fault_incidents
            GROUP BY fault_category, resolution_status
            ORDER BY incident_count DESC
        """
        faults_df = pd.read_sql(faults_query, conn)

    return district_df, sessions_df, faults_df


def generate_charts(district_df, sessions_df, faults_df):
    # Chart 1: Hourly Energy Demand Profile (Highlighting Kigali 18:00-22:00 Peak Window)
    hourly = sessions_df.groupby("START_HOUR").agg(
        total_kwh=("ENERGY_KWH", "sum"),
        session_count=("SESSION_ID", "count")
    ).reset_index()

    fig, ax = plt.subplots(figsize=(10, 5))
    colors = ["#d95f02" if 18 <= h <= 21 else "#1b9e77" for h in hourly["START_HOUR"]]
    ax.bar(hourly["START_HOUR"], hourly["total_kwh"], color=colors)
    ax.set_title("Hourly EV Energy Demand (kWh) — Kigali Peak Window Highlighted (18:00–21:59)", fontsize=12, fontweight="bold")
    ax.set_xlabel("Hour of Day (0–23)")
    ax.set_ylabel("Total Energy Delivered (kWh)")
    ax.set_xticks(range(0, 24))
    plt.tight_layout()
    plt.savefig("analytics/charts/01_hourly_demand_profile.png", dpi=200)
    plt.close()

    # Chart 2: Revenue (RWF) & Energy by District
    fig, ax = plt.subplots(figsize=(9, 5))
    sns.barplot(data=district_df, x="district_name", y="total_revenue_rwf", ax=ax, hue="district_name", palette="Blues_d", legend=False)
    ax.set_title("Total Charging Revenue (RWF) by Rwandan District", fontsize=12, fontweight="bold")
    ax.set_xlabel("District")
    ax.set_ylabel("Total Revenue (RWF)")
    for container in ax.containers:
        ax.bar_label(container, fmt="%.0f", padding=3, fontsize=9)
    plt.tight_layout()
    plt.savefig("analytics/charts/02_district_revenue_rwf.png", dpi=200)
    plt.close()

    # Chart 3: Fault Incidents Breakdown
    fig, ax = plt.subplots(figsize=(9, 5))
    sns.barplot(data=faults_df, x="FAULT_CATEGORY", y="INCIDENT_COUNT", hue="RESOLUTION_STATUS", ax=ax)
    ax.set_title("Extracted Fault Incidents by Category & Status", fontsize=12, fontweight="bold")
    ax.set_xlabel("Fault Category")
    ax.set_ylabel("Number of Incidents")
    plt.xticks(rotation=15)
    plt.tight_layout()
    plt.savefig("analytics/charts/03_fault_incidents_breakdown.png", dpi=200)
    plt.close()

    # Chart 4: Energy Delivered by Charger Connector Type & Power Rating
    fig, ax = plt.subplots(figsize=(8, 5))
    sns.boxplot(data=sessions_df, x="CONNECTOR_TYPE", y="ENERGY_KWH", ax=ax, hue="CONNECTOR_TYPE", palette="Set2", legend=False)
    ax.set_title("Session Energy Distribution (kWh) by Charger Connector Type", fontsize=12, fontweight="bold")
    ax.set_xlabel("Connector Type")
    ax.set_ylabel("Energy Delivered per Session (kWh)")
    plt.tight_layout()
    plt.savefig("analytics/charts/04_connector_energy_distribution.png", dpi=200)
    plt.close()


def train_demand_forecaster(sessions_df):
    hourly_station = sessions_df.groupby(
        ["STATION_NAME", "START_HOUR", "POWER_RATING_KW"]
    ).agg(
        avg_temp=("TEMPERATURE_C", "mean"),
        avg_humidity=("HUMIDITY_PCT", "mean"),
        avg_precip=("PRECIPITATION_MM", "mean"),
        total_kwh=("ENERGY_KWH", "sum"),
        sessions=("SESSION_ID", "count")
    ).reset_index()

    features = ["START_HOUR", "POWER_RATING_KW", "avg_temp", "avg_humidity", "avg_precip", "sessions"]
    X = hourly_station[features].fillna(0)
    y = hourly_station["total_kwh"]

    X_train, X_test, y_train, y_test = train_test_split(X, y, test_size=0.2, random_state=42)
    model = RandomForestRegressor(n_estimators=150, random_state=42)
    model.fit(X_train, y_train)

    preds = model.predict(X_test)
    mae = mean_absolute_error(y_test, preds)
    r2 = r2_score(y_test, preds)

    sim_df = pd.DataFrame([{
        "START_HOUR": 19,
        "POWER_RATING_KW": 50.0,
        "avg_temp": 24.5,
        "avg_humidity": 68.0,
        "avg_precip": 1.2,
        "sessions": 12
    }])
    predicted_peak_kwh = model.predict(sim_df)[0]
    load_pct = (predicted_peak_kwh / 300.0) * 100

    print("\n================ DEMAND FORECASTING MODEL SUMMARY ================")
    print(f"Model Algorithm         : RandomForestRegressor (150 trees)")
    print(f"Validation MAE          : {mae:.2f} kWh")
    print(f"Validation R2 Score     : {r2:.4f}")
    print(f"19:00 Peak Simulation   : {predicted_peak_kwh:.2f} kWh ({load_pct:.1f}% of 300 kW grid cap)")
    print(f"Grid Overload Risk      : {'WARNING (>=85% THRESHOLD)' if load_pct >= 85 else 'SAFE (<85% THRESHOLD)'}")
    print("==================================================================\n")


if __name__ == "__main__":
    print("Connecting to Oracle DB (Read-Only Analytics)...")
    district_df, sessions_df, faults_df = fetch_analytics_data()
    print(f"Loaded {len(sessions_df):,} completed sessions across {len(district_df)} districts.")
    print("\n--- PL/SQL PKG_ENERGY_ANALYTICS.GET_DISTRICT_KPI_REPORT ---")
    print(district_df.to_string(index=False))

    generate_charts(district_df, sessions_df, faults_df)
    print("\nSaved 4 analytics charts to analytics/charts/")

    train_demand_forecaster(sessions_df)