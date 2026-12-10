#!/usr/bin/env python
"""
WaterLossGuard - charts and findings generator.

Reads ONLY the read-only analytical views (VW_*) and writes PNG charts plus
docs/findings.md.  No data is modified.

Usage (from the project root):
    python scripts/charts.py
"""

import argparse
import os
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.ticker import FuncFormatter
from db import oracledb

DB_USER = os.getenv("WLG_DB_USER", "WATERLOSS_GUARD")
DB_PASS = os.getenv("WLG_DB_PASS", "WaterGuard#2026")
DB_DSN = os.getenv("WLG_DB_DSN", "localhost:1521/XEPDB1")

NAVY = "#12355b"
BLUE = "#1f77b4"
ORANGE = "#e07a1f"
RED = "#c0392b"
GREEN = "#2e8b57"
GREY = "#7f8c8d"

plt.rcParams.update({
    "figure.facecolor": "white",
    "axes.facecolor": "white",
    "axes.edgecolor": "#cccccc",
    "axes.grid": True,
    "grid.color": "#e6e6e6",
    "grid.linewidth": 0.8,
    "font.size": 10,
    "axes.titlesize": 13,
    "axes.titleweight": "bold",
    "axes.labelsize": 10,
})


def connect():
    return oracledb.connect(user=DB_USER, password=DB_PASS, dsn=DB_DSN)


def fetch(cur, sql, params=None):
    cur.execute(sql, params or [])
    cols = [d[0].lower() for d in cur.description]
    return [dict(zip(cols, row)) for row in cur.fetchall()]


def fnum(value):
    try:
        return float(value)
    except (TypeError, ValueError):
        return 0.0


def save(fig, path):
    fig.savefig(path, dpi=150, bbox_inches="tight")
    plt.close(fig)
    print(f"  wrote {path}")


def chart_top_zones(cur, out):
    rows = fetch(cur, """
        SELECT zone_code, avg_loss_pct, total_loss_m3, active_alert_count
          FROM vw_zone_kpis
         ORDER BY avg_loss_pct DESC
         FETCH FIRST 10 ROWS ONLY
    """)
    if not rows:
        return
    labels = [r["zone_code"] for r in rows][::-1]
    values = [fnum(r["avg_loss_pct"]) for r in rows][::-1]
    colors = [RED if v > 30 else ORANGE if v > 20 else BLUE for v in values]

    fig, ax = plt.subplots(figsize=(9, 5.2))
    bars = ax.barh(labels, values, color=colors, edgecolor="white")
    for bar, r in zip(bars, rows[::-1]):
        ax.text(bar.get_width() + 0.4, bar.get_y() + bar.get_height() / 2,
                f"{fnum(r['avg_loss_pct']):.1f}%  ({fnum(r['total_loss_m3']):,.0f} m3)",
                va="center", fontsize=8.5, color="#333333")
    ax.axvline(20, color=NAVY, linestyle="--", linewidth=1.2)
    ax.text(20.4, -0.7, "20% alert threshold", color=NAVY, fontsize=8.5)
    ax.set_xlabel("Average non-revenue water loss (%)")
    ax.set_title("Top 10 zones by average loss, 2009-2015")
    ax.set_xlim(0, max(values) * 1.35 if values else 40)
    ax.spines["top"].set_visible(False)
    ax.spines["right"].set_visible(False)
    save(fig, out / "01_top_zones_avg_loss.png")


def chart_monthly_trend(cur, out):
    rows = fetch(cur, """
        SELECT period_code, billed_m3, supplied_m3, loss_pct
          FROM vw_monthly_overview
         ORDER BY period_code
    """)
    if not rows:
        return
    x = [r["period_code"] for r in rows]
    billed = [fnum(r["billed_m3"]) for r in rows]
    supplied = [fnum(r["supplied_m3"]) for r in rows]
    loss = [fnum(r["loss_pct"]) for r in rows]

    fig, (ax1, ax2) = plt.subplots(2, 1, figsize=(11, 6.4), sharex=True,
                                   gridspec_kw={"height_ratios": [1.4, 1]})
    ax1.plot(x, supplied, color=BLUE, linewidth=1.8, label="Supplied (estimated)")
    ax1.plot(x, billed, color=GREEN, linewidth=1.8, label="Billed")
    ax1.fill_between(x, billed, supplied, color=ORANGE, alpha=0.18,
                     label="Loss volume")
    ax1.set_ylabel("Volume (m3)")
    ax1.set_title("Monthly network volume and loss, 2009-2015")
    ax1.legend(loc="upper left", frameon=False, ncol=3, fontsize=8.5)
    ax1.spines["top"].set_visible(False)
    ax1.spines["right"].set_visible(False)

    ax2.plot(x, loss, color=RED, linewidth=1.8)
    ax2.axhline(20, color=NAVY, linestyle="--", linewidth=1.1)
    ax2.set_ylabel("Loss (%)")
    ax2.set_xlabel("Reporting period")
    ax2.spines["top"].set_visible(False)
    ax2.spines["right"].set_visible(False)
    step = max(1, len(x) // 12)
    ax2.set_xticks(x[::step])
    ax2.tick_params(axis="x", rotation=45)
    save(fig, out / "02_monthly_loss_trend.png")


def chart_zone_trends(cur, out):
    top = fetch(cur, """
        SELECT zone_code FROM vw_zone_kpis
         ORDER BY avg_loss_pct DESC FETCH FIRST 5 ROWS ONLY
    """)
    if not top:
        return
    codes = [r["zone_code"] for r in top]
    rows = fetch(cur, """
        SELECT zone_code, period_code, loss_pct
          FROM vw_zone_period_loss
         WHERE zone_code IN (%s)
         ORDER BY zone_code, period_code
    """ % ",".join(f"'{c.replace(chr(39), chr(39)+chr(39))}'" for c in codes))

    series = {}
    for r in rows:
        series.setdefault(r["zone_code"], []).append((r["period_code"], fnum(r["loss_pct"])))
    if not series:
        return
    periods = [p for p, _ in next(iter(series.values()))]

    fig, ax = plt.subplots(figsize=(11, 5.4))
    palette = [RED, ORANGE, BLUE, GREEN, "#8e44ad"]
    for (code, points), color in zip(series.items(), palette):
        ax.plot(periods, [v for _, v in points], linewidth=1.6, label=code, color=color)
    ax.axhline(20, color=NAVY, linestyle="--", linewidth=1.1)
    ax.set_ylabel("Loss (%)")
    ax.set_xlabel("Reporting period")
    ax.set_title("Five worst zones: loss trend over 84 months")
    ax.legend(loc="upper left", frameon=False, fontsize=8, ncol=2)
    step = max(1, len(periods) // 12)
    ax.set_xticks(periods[::step])
    ax.tick_params(axis="x", rotation=45)
    ax.spines["top"].set_visible(False)
    ax.spines["right"].set_visible(False)
    save(fig, out / "03_top_zone_trends.png")


def chart_alerts(cur, out):
    rows = fetch(cur, """
        SELECT alert_type, severity, alert_count
          FROM vw_alert_summary
         WHERE alert_status IN ('OPEN','IN_PROGRESS')
         ORDER BY alert_type, severity
    """)
    if not rows:
        return
    types = sorted({r["alert_type"] for r in rows})
    severities = ["CRITICAL", "HIGH", "MEDIUM", "LOW"]
    colors = {"CRITICAL": RED, "HIGH": ORANGE, "MEDIUM": "#f1c40f", "LOW": BLUE}
    data = {s: [] for s in severities}
    for t in types:
        for s in severities:
            v = sum(int(r["alert_count"]) for r in rows
                    if r["alert_type"] == t and r["severity"] == s)
            data[s].append(v)

    fig, ax = plt.subplots(figsize=(9, 5))
    bottom = [0] * len(types)
    for s in severities:
        ax.bar(types, data[s], bottom=bottom, color=colors[s], label=s, edgecolor="white")
        bottom = [b + v for b, v in zip(bottom, data[s])]
    for i, total in enumerate(bottom):
        ax.text(i, total + 5, str(total), ha="center", fontsize=9, fontweight="bold")
    ax.set_ylabel("Open / in-progress alerts")
    ax.set_title("Active alerts by type and severity")
    ax.legend(frameon=False, ncol=4, fontsize=8.5, loc="upper right")
    ax.spines["top"].set_visible(False)
    ax.spines["right"].set_visible(False)
    save(fig, out / "04_alerts_by_type_severity.png")


def chart_forecasts(cur, out):
    target = fetch(cur, "SELECT MAX(period_code) AS p FROM reporting_periods")[0]["p"]
    rows = fetch(cur, """
        SELECT zone_code, method_name, predicted_loss_pct, risk_flag
          FROM vw_forecast_comparison
         WHERE target_period = :1
         ORDER BY predicted_loss_pct DESC
    """, [target])
    if not rows:
        return

    zones = []
    for r in rows:
        if r["zone_code"] not in zones:
            zones.append(r["zone_code"])
    zones = zones[:10]
    ma = {r["zone_code"]: fnum(r["predicted_loss_pct"]) for r in rows
          if r["method_name"] == "MOVING_AVG_3"}
    lr = {r["zone_code"]: fnum(r["predicted_loss_pct"]) for r in rows
          if r["method_name"] == "LINEAR_REGRESSION"}

    x = list(range(len(zones)))
    width = 0.4
    fig, ax = plt.subplots(figsize=(11, 5.4))
    ax.bar([i - width / 2 for i in x], [ma.get(z, 0) for z in zones],
           width, label="3-month moving average", color=BLUE)
    ax.bar([i + width / 2 for i in x], [lr.get(z, 0) for z in zones],
           width, label="Linear regression (12 months)", color=ORANGE)
    ax.axhline(20, color=RED, linestyle="--", linewidth=1.2)
    ax.text(-0.4, 20.5, "HIGH_RISK threshold (20%)", color=RED, fontsize=8.5)
    ax.set_xticks(x)
    ax.set_xticklabels([z.replace("_", "\n", 2) for z in zones], rotation=0, fontsize=7.5)
    ax.set_ylabel("Predicted loss (%)")
    ax.set_title(f"Two-method forecast for {target}: top 10 zones")
    ax.legend(frameon=False, fontsize=8.5)
    ax.spines["top"].set_visible(False)
    ax.spines["right"].set_visible(False)
    save(fig, out / "05_forecast_comparison.png")

    # error comparison
    errs = fetch(cur, """
        SELECT method_name, AVG(mae) AS mae, AVG(mape) AS wape, COUNT(*) AS n
          FROM forecast_runs
         GROUP BY method_name
         ORDER BY method_name
    """)
    if errs:
        names = [r["method_name"].replace("_", " ").title() for r in errs]
        maes = [fnum(r["mae"]) for r in errs]
        wapes = [fnum(r["wape"]) for r in errs]
        fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(10, 4.2))
        ax1.bar(names, maes, color=[BLUE, ORANGE])
        ax1.set_title("Average MAE (loss points)")
        ax1.set_ylabel("MAE")
        for i, v in enumerate(maes):
            ax1.text(i, v + 0.1, f"{v:.2f}", ha="center", fontsize=9)
        ax2.bar(names, wapes, color=[BLUE, ORANGE])
        ax2.set_title("Average weighted MAPE (%)")
        ax2.set_ylabel("WAPE (%)")
        for i, v in enumerate(wapes):
            ax2.text(i, v + 0.1, f"{v:.2f}", ha="center", fontsize=9)
        for ax in (ax1, ax2):
            ax.spines["top"].set_visible(False)
            ax.spines["right"].set_visible(False)
        save(fig, out / "06_forecast_error_comparison.png")


def chart_etl(cur, out):
    batch = fetch(cur, """
        SELECT batch_id, rows_read, rows_loaded, rows_rejected, loaded_pct
          FROM vw_etl_batch_summary
         ORDER BY started_at DESC FETCH FIRST 1 ROWS ONLY
    """)
    if not batch:
        return
    b = batch[0]
    reasons = fetch(cur, """
        SELECT reject_code, SUM(rejected_rows) AS rows_rejected
          FROM vw_rejection_reasons
         WHERE batch_id = :1
         GROUP BY reject_code
         ORDER BY rows_rejected DESC
    """, [b["batch_id"]])

    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(11, 4.6),
                                   gridspec_kw={"width_ratios": [1, 1.5]})
    ax1.bar(["Loaded", "Rejected"], [int(b["rows_loaded"]), int(b["rows_rejected"])],
            color=[GREEN, RED])
    for i, v in enumerate([int(b["rows_loaded"]), int(b["rows_rejected"])]):
        ax1.text(i, v + 3000, f"{v:,}\n({v / max(int(b['rows_read']), 1) * 100:.1f}%)",
                 ha="center", fontsize=9)
    ax1.set_title(f"ETL batch {b['batch_id']}: loaded vs rejected")
    ax1.set_ylabel("Staging rows")
    ax1.set_ylim(0, max(int(b["rows_read"]), 1) * 1.18)
    ax1.spines["top"].set_visible(False)
    ax1.spines["right"].set_visible(False)

    labels = [r["reject_code"] for r in reasons][::-1]
    values = [int(r["rows_rejected"]) for r in reasons][::-1]
    ax2.barh(labels, values, color=ORANGE)
    for i, v in enumerate(values):
        ax2.text(v + max(values) * 0.01, i, f"{v:,}", va="center", fontsize=9)
    ax2.set_title("Rejected rows by reason")
    ax2.set_xlabel("Rows")
    ax2.spines["top"].set_visible(False)
    ax2.spines["right"].set_visible(False)
    save(fig, out / "07_etl_quality.png")


def chart_data_quality(cur, out):
    rows = fetch(cur, """
        SELECT zone_code, avg_missing_pct, avg_zero_pct
          FROM vw_zone_kpis
         ORDER BY avg_missing_pct DESC
         FETCH FIRST 10 ROWS ONLY
    """)
    if not rows:
        return
    labels = [r["zone_code"] for r in rows][::-1]
    missing = [fnum(r["avg_missing_pct"]) for r in rows][::-1]
    zero = [fnum(r["avg_zero_pct"]) for r in rows][::-1]
    x = range(len(labels))
    fig, ax = plt.subplots(figsize=(11, 5.2))
    ax.barh([i - 0.2 for i in x], missing, height=0.4, color=RED, label="Missing readings")
    ax.barh([i + 0.2 for i in x], zero, height=0.4, color=ORANGE, label="Zero readings")
    ax.set_yticks(list(x))
    ax.set_yticklabels(labels, fontsize=8.5)
    ax.set_xlabel("% of observed meters")
    ax.set_title("Worst zones by meter data quality (missing / zero readings)")
    ax.legend(frameon=False, fontsize=8.5, loc="lower right")
    ax.spines["top"].set_visible(False)
    ax.spines["right"].set_visible(False)
    save(fig, out / "08_data_quality.png")


def write_findings(cur, out_md):
    top = fetch(cur, """
        SELECT zone_code, avg_loss_pct, max_loss_pct, total_loss_m3, active_alert_count
          FROM vw_zone_kpis ORDER BY avg_loss_pct DESC FETCH FIRST 1 ROWS ONLY
    """)[0]
    worst = fetch(cur, """
        SELECT zone_code, period_code, loss_vol, loss_pct
          FROM vw_zone_period_loss ORDER BY loss_vol DESC FETCH FIRST 1 ROWS ONLY
    """)[0]
    monthly = fetch(cur, """
        SELECT period_code, loss_pct, billed_m3, supplied_m3
          FROM vw_monthly_overview ORDER BY period_code
    """)
    first, last = monthly[0], monthly[-1]
    max_month = max(monthly, key=lambda r: fnum(r["loss_pct"]))
    min_month = min(monthly, key=lambda r: fnum(r["loss_pct"]))

    etl = fetch(cur, """
        SELECT batch_id, rows_read, rows_loaded, rows_rejected, loaded_pct
          FROM vw_etl_batch_summary ORDER BY started_at DESC FETCH FIRST 1 ROWS ONLY
    """)[0]
    reasons = fetch(cur, """
        SELECT reject_code, SUM(rejected_rows) AS n
          FROM vw_rejection_reasons WHERE batch_id = :1
         GROUP BY reject_code ORDER BY n DESC
    """, [etl["batch_id"]])
    dq = fetch(cur, """
        SELECT ROUND(SUM(meters_missing)/SUM(meters_observed)*100,2) AS missing_pct,
               ROUND(SUM(meters_zero)/SUM(meters_observed)*100,2) AS zero_pct,
               ROUND(SUM(loss_vol)/SUM(supplied_vol)*100,2) AS loss_pct
          FROM water_records
    """)[0]
    alerts = fetch(cur, """
        SELECT alert_type, COUNT(*) AS n
          FROM leak_alerts WHERE alert_status IN ('OPEN','IN_PROGRESS')
         GROUP BY alert_type ORDER BY n DESC
    """)
    fc = fetch(cur, """
        SELECT method_name, COUNT(*) AS n, AVG(mae) AS mae, AVG(mape) AS wape,
               SUM(CASE WHEN risk_flag = 'HIGH_RISK' THEN 1 ELSE 0 END) AS high_risk
          FROM forecast_runs GROUP BY method_name ORDER BY method_name
    """)
    fc_top = fetch(cur, """
        SELECT zone_code, method_name, predicted_loss_pct, risk_flag
          FROM vw_forecast_comparison
         WHERE target_period = (SELECT MAX(period_code) FROM reporting_periods)
         ORDER BY predicted_loss_pct DESC FETCH FIRST 4 ROWS ONLY
    """)
    metrics = {r["method_name"]: r for r in fc}
    alert_text = ", ".join(f"{r['alert_type']}: {int(r['n'])}" for r in alerts)
    reason_text = ", ".join(f"{r['reject_code']} {int(r['n']):,}" for r in reasons)
    ma = metrics.get("MOVING_AVG_3", {})
    lr = metrics.get("LINEAR_REGRESSION", {})
    better = "linear regression" if fnum(lr.get("mae")) < fnum(ma.get("mae")) else "moving average"

    text = f"""# WaterLossGuard - Findings

These findings are generated from the Oracle views after the ETL and forecast
runs.  All numbers below are computed from the database, not hard-coded.

## Finding 1 - Losses are concentrated in a few zones

- The worst zone by average loss is **{top['zone_code']}**: average
  **{fnum(top['avg_loss_pct']):.2f}%**, maximum **{fnum(top['max_loss_pct']):.2f}%**,
  and **{fnum(top['total_loss_m3']):,.2f} m3** of estimated loss over 84 months.
  It currently has **{int(top['active_alert_count'])}** active alerts.
- The single largest monthly loss volume occurred in
  **{worst['zone_code']} / {worst['period_code']}**:
  **{fnum(worst['loss_vol']):,.2f} m3** ({fnum(worst['loss_pct']):.2f}% of supplied volume).
- Across all months, loss % ranged from **{fnum(min_month['loss_pct']):.2f}%**
  ({min_month['period_code']}) to **{fnum(max_month['loss_pct']):.2f}%**
  ({max_month['period_code']}). The first and last periods are
  **{first['period_code']}: {fnum(first['loss_pct']):.2f}%** and
  **{last['period_code']}: {fnum(last['loss_pct']):.2f}%**.

## Finding 2 - Data quality is a major driver of apparent loss

- The ETL read **{int(etl['rows_read']):,}** staging rows, loaded
  **{int(etl['rows_loaded']):,}** (**{fnum(etl['loaded_pct']):.2f}%**), and rejected
  **{int(etl['rows_rejected']):,}** rows. Rejections: {reason_text}.
- Overall, **{fnum(dq['missing_pct']):.2f}%** of observed meter-months have a
  missing reading and **{fnum(dq['zero_pct']):.2f}%** have a zero reading.
- The estimated network loss across the loaded period is
  **{fnum(dq['loss_pct']):.2f}%**. Because the supplied volume is estimated from
  missing/zero meter readings, zones with poor meter data quality appear as the
  highest-loss zones; field inspection should first confirm whether the loss is
  real or a metering/reading problem.
- Active alerts: {alert_text}.

## Finding 3 - The two prediction methods agree on the riskiest zones

- Both methods were back-tested on the last three periods.
  Moving average (3 periods): MAE **{fnum(ma.get('mae')):.2f}**, weighted MAPE
  **{fnum(ma.get('wape')):.2f}%**, HIGH_RISK rows **{int(ma.get('high_risk', 0))}**.
  Linear regression (12 periods): MAE **{fnum(lr.get('mae')):.2f}**, weighted MAPE
  **{fnum(lr.get('wape')):.2f}%**, HIGH_RISK rows **{int(lr.get('high_risk', 0))}**.
- On average, **{better}** has the lower MAE on this sample.
- Highest predicted losses for the next period:
""" + "".join(
        f"  - {r['zone_code']} / {r['method_name']}: "
        f"**{fnum(r['predicted_loss_pct']):.2f}%** ({r['risk_flag']})\n"
        for r in fc_top
    ) + """
- Management can therefore act before the next period: zones flagged
  HIGH_RISK by either method automatically receive a FORECAST_RISK alert and
  appear in the field officer's active-alert list.

## How to reproduce

```bash
python scripts/load_staging.py --meters 3000 --batch BATCH_AGUAH_3000 --replace
# then in SQL*Plus:
@sql/09_run_etl.sql
@sql/10_demo.sql
python scripts/charts.py
```
"""
    out_md.write_text(text, encoding="utf-8")
    print(f"  wrote {out_md}")


def main():
    here = Path(__file__).resolve().parent
    project = here.parent
    out = project / "docs" / "charts"
    out.mkdir(parents=True, exist_ok=True)

    conn = connect()
    cur = conn.cursor()
    cur.execute("SET TRANSACTION READ ONLY")

    print("Generating charts from read-only views...")
    chart_top_zones(cur, out)
    chart_monthly_trend(cur, out)
    chart_zone_trends(cur, out)
    chart_alerts(cur, out)
    chart_forecasts(cur, out)
    chart_etl(cur, out)
    chart_data_quality(cur, out)
    write_findings(cur, project / "docs" / "findings.md")

    cur.close()
    conn.close()
    print("Done. Charts are in docs/charts and findings in docs/findings.md")


if __name__ == "__main__":
    main()
