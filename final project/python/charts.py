# charts.py: draws one chart per business question + the forecast, from the views only.
# Q4 leaves out the latest month because the data ends on 4 Nov 2026 (partial month).
import getpass, os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd, oracledb

conn = oracledb.connect(user="WILDLIFE", password=getpass.getpass("WILDLIFE password: "),
                        dsn="localhost:1521/xepdb1")
cur = conn.cursor()
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "docs", "charts")
os.makedirs(out, exist_ok=True)

def q(sql):
    cur.execute(sql)
    cols = [c[0].lower() for c in cur.description]
    return pd.DataFrame(cur.fetchall(), columns=cols)

def save(name):
    plt.tight_layout(); plt.savefig(os.path.join(out, name), dpi=150); plt.close()

# Q1: most sighted protected species in the last year of data
d = q("SELECT scientific_name, category_code, sightings FROM v_q1_top_protected_species "
      "ORDER BY sightings DESC FETCH FIRST 10 ROWS ONLY").iloc[::-1]
plt.figure(figsize=(8, 5)); plt.barh(d.scientific_name + " (" + d.category_code + ")", d.sightings)
plt.title("Q1: Most sighted protected species, last year of data"); plt.xlabel("Sightings"); save("q1.png")

# Q2: alerts by province
d = q("SELECT province, alerts FROM v_q2_alerts_by_province ORDER BY alerts DESC")
plt.figure(figsize=(8, 5)); plt.bar(d.province, d.alerts)
plt.title("Q2: Alerts by province"); plt.ylabel("Alerts"); plt.xticks(rotation=30); save("q2.png")

# Q3: rejected records by reason
d = q("SELECT rule_code, rejected_rows FROM v_q3_rejections WHERE rejected_rows > 0 "
      "ORDER BY rejected_rows").copy()
plt.figure(figsize=(8, 5)); plt.barh(d.rule_code, d.rejected_rows)
plt.title("Q3: Rejected records by reason"); plt.xlabel("Records"); save("q3.png")

# Q4: sightings per month (complete months only)
a = q("SELECT month_start, sightings FROM v_q4_monthly_sightings "
      "WHERE month_start >= DATE '2023-01-01' "
      "AND month_start < (SELECT TRUNC(MAX(event_date),'MM') FROM sightings) "
      "ORDER BY month_start")
b = q("SELECT month_start, sightings FROM v_monthly_series ORDER BY month_start")
plt.figure(figsize=(10, 5))
plt.plot(a.month_start, a.sightings, label="All datasets")
plt.plot(b.month_start, b.sightings, label="Without dataset that stops in Dec 2025")
plt.axvline(pd.Timestamp("2026-01-01"), color="grey", linestyle="--")
plt.title("Q4: Sightings per month (complete months only)")
plt.legend(); plt.ylabel("Sightings"); save("q4.png")

# Q5: unresolved alerts by province
d = q("SELECT province, COUNT(*) open_alerts FROM v_q5_open_alerts GROUP BY province "
      "ORDER BY open_alerts DESC")
plt.figure(figsize=(8, 5)); plt.bar(d.province, d.open_alerts)
plt.title("Q5: Unresolved alerts by province"); plt.ylabel("Open alerts")
plt.xticks(rotation=30); save("q5.png")

# Forecast: actual vs both methods (last point = next month, actual is empty)
f = q("SELECT month_start, actual, f_moving_avg, f_trend FROM v_forecast ORDER BY month_start")
plt.figure(figsize=(10, 5))
plt.plot(f.month_start, f.actual.astype(float), label="Actual", marker="o")
plt.plot(f.month_start, f.f_moving_avg.astype(float), label="Moving average (3 months)", linestyle="--")
plt.plot(f.month_start, f.f_trend.astype(float), label="Trend (24 months)", linestyle=":")
plt.title("Forecast of monthly sightings (one dataset excluded)")
plt.legend(); plt.ylabel("Sightings"); save("forecast.png")

print("Charts saved in", os.path.abspath(out))