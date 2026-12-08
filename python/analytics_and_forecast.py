"""
PROJECT : SmartTrade & Freight Logistics Risk Management System (STFL-RMS)
SCRIPT  : python/analytics_and_forecast.py
PURPOSE : Queries the 7 WITH READ ONLY Oracle views to answer Questions 1-5,
          generate 5 labeled PNG charts inside screenshots/, print 4 real
          numerical findings, and compare Moving Average vs. Linear Regression.
"""

import os
import warnings
import oracledb
import numpy as np
import pandas as pd
import matplotlib.pyplot as plt

from db_config import DB_CONFIG

warnings.filterwarnings("ignore", category=UserWarning)

SCREENSHOT_DIR = os.path.join(os.path.dirname(__file__), "..", "screenshots")
os.makedirs(SCREENSHOT_DIR, exist_ok=True)

plt.rcParams["figure.dpi"] = 140
plt.rcParams["axes.grid"] = True
plt.rcParams["grid.alpha"] = 0.25


def get_connection():
    return oracledb.connect(
        user=DB_CONFIG["user"],
        password=DB_CONFIG["password"],
        dsn=DB_CONFIG["dsn"],
    )


def fetch_view_df(conn, sql_query: str) -> pd.DataFrame:
    df = pd.read_sql(sql_query, con=conn)
    df.columns = [c.lower() for c in df.columns]
    return df


def analyze_q1_shipping(conn) -> dict:
    df = fetch_view_df(conn, "SELECT * FROM vw_ai_shipping_performance")
    grouped = (
        df.groupby(["region_group", "shipping_mode"], as_index=False)
        .agg(total_shipments=("total_shipments", "sum"), late_shipments=("late_shipments", "sum"))
    )
    grouped["late_rate_pct"] = (grouped["late_shipments"] / grouped["total_shipments"] * 100).round(2)

    print("\n" + "=" * 78)
    print("QUESTION 1: SHIPPING MODE LATE-DELIVERY RATES (AFRICA VS OTHER REGIONS)")
    print("=" * 78)
    print(grouped.to_string(index=False))

    mode_order = ["Same Day", "First Class", "Second Class", "Standard Class"]
    pivot_df = grouped.pivot(index="shipping_mode", columns="region_group", values="late_rate_pct").reindex(mode_order)

    ax = pivot_df.plot(kind="bar", figsize=(9.5, 5.2), color=["#D9534F", "#2B6CB0"], width=0.72)
    ax.set_title("Q1: Late-Delivery Rate (%) by Shipping Mode — Africa vs. Other Regions", fontsize=12, fontweight="bold")
    ax.set_xlabel("Shipping Mode (SLA Tier)", fontsize=10)
    ax.set_ylabel("Late-Delivery Rate (%)", fontsize=10)
    ax.set_ylim(0, max(pivot_df.max()) * 1.18)
    plt.xticks(rotation=0)
    ax.legend(title="Geographic Region")
    for container in ax.containers:
        ax.bar_label(container, fmt="%.1f%%", fontsize=8.5, padding=3)

    plt.tight_layout()
    plt.savefig(os.path.join(SCREENSHOT_DIR, "05_q1_shipping_performance.png"))
    plt.close()

    overall_mode = df.groupby("shipping_mode", as_index=False).agg(tot=("total_shipments", "sum"), late=("late_shipments", "sum"))
    overall_mode["rate"] = (overall_mode["late"] / overall_mode["tot"] * 100).round(2)
    worst_mode = overall_mode.sort_values("rate", ascending=False).iloc[0]

    africa_tot = grouped[grouped["region_group"] == "Africa"]["total_shipments"].sum()
    africa_late = grouped[grouped["region_group"] == "Africa"]["late_shipments"].sum()
    other_tot = grouped[grouped["region_group"] == "Other Regions"]["total_shipments"].sum()
    other_late = grouped[grouped["region_group"] == "Other Regions"]["late_shipments"].sum()

    return {
        "worst_mode": worst_mode["shipping_mode"],
        "worst_mode_rate": worst_mode["rate"],
        "worst_mode_late": int(worst_mode["late"]),
        "worst_mode_tot": int(worst_mode["tot"]),
        "africa_rate": round(africa_late / africa_tot * 100, 2) if africa_tot else 0.0,
        "africa_tot": int(africa_tot),
        "other_rate": round(other_late / other_tot * 100, 2) if other_tot else 0.0,
    }


def analyze_q2_discounts(conn) -> dict:
    df = fetch_view_df(conn, "SELECT * FROM vw_ai_discount_profitability")
    band_summary = (
        df.groupby(["band_sort_order", "discount_band"], as_index=False)
        .agg(
            item_count=("item_count", "sum"),
            total_net_sales=("total_net_sales", "sum"),
            total_net_profit=("total_net_profit", "sum"),
            loss_item_count=("loss_item_count", "sum"),
        )
        .sort_values("band_sort_order")
    )
    band_summary["avg_line_profit"] = (band_summary["total_net_profit"] / band_summary["item_count"]).round(2)
    band_summary["loss_item_rate_pct"] = (band_summary["loss_item_count"] / band_summary["item_count"] * 100).round(2)

    print("\n" + "=" * 78)
    print("QUESTION 2: DISCOUNT BAND VS. PROFITABILITY CROSSOVER")
    print("=" * 78)
    print(band_summary.drop(columns=["band_sort_order"]).to_string(index=False))

    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(12, 5.0))
    colors_profit = ["#2F855A" if val >= 0 else "#C53030" for val in band_summary["avg_line_profit"]]
    bars1 = ax1.bar(band_summary["discount_band"], band_summary["avg_line_profit"], color=colors_profit)
    ax1.axhline(0, color="black", linewidth=1, linestyle="--")
    ax1.set_title("Average Net Profit ($) per Order Item by Discount Band", fontsize=11, fontweight="bold")
    ax1.set_xlabel("Promotional Discount Band", fontsize=9.5)
    ax1.set_ylabel("Average Net Profit ($ USD)", fontsize=9.5)
    ax1.tick_params(axis="x", rotation=25)
    ax1.bar_label(bars1, fmt="$%.2f", fontsize=8, padding=3)

    bars2 = ax2.bar(band_summary["discount_band"], band_summary["loss_item_rate_pct"], color="#DD6B20")
    ax2.set_title("Share of Loss-Making Items (Profit < $0) by Discount Band", fontsize=11, fontweight="bold")
    ax2.set_xlabel("Promotional Discount Band", fontsize=9.5)
    ax2.set_ylabel("Loss-Making Items (%)", fontsize=9.5)
    ax2.set_ylim(0, max(band_summary["loss_item_rate_pct"]) * 1.18)
    ax2.tick_params(axis="x", rotation=25)
    ax2.bar_label(bars2, fmt="%.1f%%", fontsize=8, padding=3)

    plt.suptitle("Q2: Promotional Discount Impact on Margin Erosion & Loss Crossover", fontsize=12.5, fontweight="bold")
    plt.tight_layout()
    plt.savefig(os.path.join(SCREENSHOT_DIR, "06_q2_discount_profitability.png"))
    plt.close()

    zero_disc = band_summary[band_summary["discount_band"] == "0% (No Discount)"].iloc[0]
    top_disc = band_summary.iloc[-1]
    return {
        "zero_disc_profit": zero_disc["avg_line_profit"],
        "zero_disc_loss_pct": zero_disc["loss_item_rate_pct"],
        "top_disc_band": top_disc["discount_band"],
        "top_disc_profit": top_disc["avg_line_profit"],
        "top_disc_loss_pct": top_disc["loss_item_rate_pct"],
    }


def analyze_q3_fraud(conn) -> dict:
    df = fetch_view_df(conn, "SELECT * FROM vw_ai_fraud_cancellations")
    pay_summary = (
        df.groupby("payment_type", as_index=False)
        .agg(total_orders=("total_orders", "sum"), fraud_orders=("suspected_fraud_orders", "sum"), cancelled_orders=("cancelled_orders", "sum"))
    )
    pay_summary["fraud_rate_pct"] = (pay_summary["fraud_orders"] / pay_summary["total_orders"] * 100).round(2)
    pay_summary["cancel_rate_pct"] = (pay_summary["cancelled_orders"] / pay_summary["total_orders"] * 100).round(2)
    pay_summary = pay_summary.sort_values("fraud_rate_pct", ascending=False)

    print("\n" + "=" * 78)
    print("QUESTION 3: SUSPECTED FRAUD & CANCELLATIONS BY PAYMENT TYPE & MARKET")
    print("=" * 78)
    print(pay_summary.to_string(index=False))

    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(12, 5.0))
    x = np.arange(len(pay_summary))
    w = 0.36
    b1 = ax1.bar(x - w / 2, pay_summary["fraud_rate_pct"], width=w, label="Suspected Fraud (%)", color="#C53030")
    b2 = ax1.bar(x + w / 2, pay_summary["cancel_rate_pct"], width=w, label="Cancelled Orders (%)", color="#4A5568")
    ax1.set_xticks(x)
    ax1.set_xticklabels(pay_summary["payment_type"])
    ax1.set_title("Fraud & Cancellation Rate (%) by Payment Type", fontsize=11, fontweight="bold")
    ax1.set_xlabel("Payment Method", fontsize=9.5)
    ax1.set_ylabel("Share of Orders (%)", fontsize=9.5)
    ax1.set_ylim(0, max(pay_summary["fraud_rate_pct"].max(), pay_summary["cancel_rate_pct"].max()) * 1.25)
    ax1.legend()
    ax1.bar_label(b1, fmt="%.2f%%", fontsize=8, padding=2)
    ax1.bar_label(b2, fmt="%.2f%%", fontsize=8, padding=2)

    market_summary = df.groupby("market", as_index=False).agg(total_orders=("total_orders", "sum"), risk_orders=("total_risk_orders", "sum"))
    market_summary["combined_risk_pct"] = (market_summary["risk_orders"] / market_summary["total_orders"] * 100).round(2)
    market_summary = market_summary.sort_values("combined_risk_pct", ascending=True)

    b3 = ax2.barh(market_summary["market"], market_summary["combined_risk_pct"], color="#805AD5")
    ax2.set_title("Combined Fraud + Cancellation Rate (%) by Market", fontsize=11, fontweight="bold")
    ax2.set_xlabel("Combined Risk Rate (% of Orders)", fontsize=9.5)
    ax2.set_ylabel("Geographic Market", fontsize=9.5)
    ax2.set_xlim(0, market_summary["combined_risk_pct"].max() * 1.2)
    ax2.bar_label(b3, fmt="%.2f%%", fontsize=8.5, padding=3)

    plt.suptitle("Q3: Fraud and Order Cancellation Concentration Across Payment Channels & Markets", fontsize=12, fontweight="bold")
    plt.tight_layout()
    plt.savefig(os.path.join(SCREENSHOT_DIR, "07_q3_fraud_cancellations.png"))
    plt.close()

    top_pay = pay_summary.iloc[0]
    top_mkt = market_summary.iloc[-1]
    return {
        "top_fraud_payment": top_pay["payment_type"],
        "top_fraud_pay_rate": top_pay["fraud_rate_pct"],
        "top_fraud_pay_orders": int(top_pay["fraud_orders"]),
        "top_risk_market": top_mkt["market"],
        "top_risk_market_pct": top_mkt["combined_risk_pct"],
    }


def analyze_q4_country_gaps(conn) -> dict:
    df = fetch_view_df(
        conn,
        """
        SELECT *
        FROM vw_ai_country_delay_gaps
        ORDER BY avg_delay_gap_days DESC, late_delivery_rate_pct DESC
        FETCH FIRST 12 ROWS ONLY
        """,
    )

    print("\n" + "=" * 78)
    print("QUESTION 4: TOP 12 DESTINATION COUNTRIES BY TRANSIT SLA GAP (MIN 50 SHIPMENTS)")
    print("=" * 78)
    print(df.to_string(index=False))

    plot_df = df.iloc[::-1]
    fig, ax = plt.subplots(figsize=(10, 5.6))
    labels = [f"{r.country} ({r.market})" for r in plot_df.itertuples()]
    bars = ax.barh(labels, plot_df["avg_delay_gap_days"], color="#2B6CB0")
    ax.axvline(0, color="black", linewidth=0.9)
    ax.set_title("Q4: Top 12 Countries with Widest Actual vs. Scheduled Transit Gap (Days)", fontsize=12, fontweight="bold")
    ax.set_xlabel("Average Transit Delay Gap (Actual Days - Scheduled SLA Days)", fontsize=10)
    ax.set_ylabel("Destination Country (Market)", fontsize=10)
    ax.set_xlim(0, plot_df["avg_delay_gap_days"].max() * 1.18)
    ax.bar_label(bars, fmt="+%.2f d", fontsize=8.5, padding=3)

    plt.tight_layout()
    plt.savefig(os.path.join(SCREENSHOT_DIR, "08_q4_country_delay_gaps.png"))
    plt.close()

    top_country = df.iloc[0]
    return {
        "top_country": top_country["country"],
        "top_country_market": top_country["market"],
        "top_country_gap": top_country["avg_delay_gap_days"],
        "top_country_late_pct": top_country["late_delivery_rate_pct"],
        "top_country_shipments": int(top_country["total_shipments"]),
    }


def calc_metrics(y_true: np.ndarray, y_pred: np.ndarray) -> tuple:
    mae = float(np.mean(np.abs(y_true - y_pred)))
    rmse = float(np.sqrt(np.mean((y_true - y_pred) ** 2)))
    return round(mae, 2), round(rmse, 2)


def forecast_series_two_methods(series: np.ndarray, test_len: int = 6, horizon: int = 3) -> dict:
    n = len(series)
    train_end = n - test_len
    train_y = series[:train_end]
    test_y = series[train_end:]

    ma_test_preds = np.array([float(np.mean(series[max(0, idx - 3) : idx])) for idx in range(train_end, n)])
    ma_future = []
    rolling_hist = list(series)
    for _ in range(horizon):
        nxt = float(np.mean(rolling_hist[-3:]))
        ma_future.append(round(nxt, 2))
        rolling_hist.append(nxt)

    slope, intercept = np.polyfit(np.arange(train_end, dtype=float), train_y, 1)
    lr_test_preds = slope * np.arange(train_end, n, dtype=float) + intercept
    lr_future = [round(float(val), 2) for val in (slope * np.arange(n, n + horizon, dtype=float) + intercept)]

    ma_mae, ma_rmse = calc_metrics(test_y, ma_test_preds)
    lr_mae, lr_rmse = calc_metrics(test_y, lr_test_preds)

    if ma_rmse <= lr_rmse:
        selected_method, selected_future = "3-Month Moving Average (MA-3)", ma_future
    else:
        selected_method, selected_future = "Linear Regression (OLS)", lr_future

    return {
        "train_end": train_end,
        "ma_test_preds": ma_test_preds,
        "lr_test_preds": lr_test_preds,
        "ma_mae": ma_mae,
        "ma_rmse": ma_rmse,
        "lr_mae": lr_mae,
        "lr_rmse": lr_rmse,
        "selected_method": selected_method,
        "selected_future": selected_future,
    }


def analyze_q5_forecasting(conn) -> dict:
    ts_df = fetch_view_df(conn, "SELECT * FROM vw_ai_monthly_demand_series ORDER BY year_month")
    pol_df = fetch_view_df(conn, "SELECT * FROM vw_ai_policy_thresholds")
    policies = dict(zip(pol_df["policy_key"], pol_df["policy_value"]))

    cap_ceiling = float(policies.get("HUB_MONTHLY_CAPACITY", 6000))
    late_ceiling = float(policies.get("HUB_MAX_LATE_PCT", 50.0))

    test_len = min(6, max(3, len(ts_df) // 4))
    ord_res = forecast_series_two_methods(ts_df["monthly_orders"].to_numpy(dtype=float), test_len=test_len, horizon=3)
    late_res = forecast_series_two_methods(ts_df["monthly_late_rate_pct"].to_numpy(dtype=float), test_len=test_len, horizon=3)

    last_ym = pd.Period(ts_df["year_month"].iloc[-1], freq="M")
    future_labels = [str(last_ym + i) for i in range(1, 4)]

    print("\n" + "=" * 78)
    print(f"QUESTION 5: NEXT-QUARTER FORECASTING & METHOD EVALUATION (TEST WINDOW = LAST {test_len} MONTHS)")
    print("=" * 78)
    print(f"Historical Series Span : {ts_df['year_month'].iloc[0]} to {ts_df['year_month'].iloc[-1]} ({len(ts_df)} complete months)")
    print(f"Training Period        : {ts_df['year_month'].iloc[0]} to {ts_df['year_month'].iloc[ord_res['train_end'] - 1]} ({ord_res['train_end']} months)")
    print(f"Testing Period         : {ts_df['year_month'].iloc[ord_res['train_end']]} to {ts_df['year_month'].iloc[-1]} ({test_len} months)\n")

    eval_table = pd.DataFrame([
        {"Target Metric": "Monthly Order Volume", "Method": "3-Month Moving Average", "MAE": ord_res["ma_mae"], "RMSE": ord_res["ma_rmse"], "Selected": "YES" if "Moving Average" in ord_res["selected_method"] else "NO"},
        {"Target Metric": "Monthly Order Volume", "Method": "Linear Regression (OLS)", "MAE": ord_res["lr_mae"], "RMSE": ord_res["lr_rmse"], "Selected": "YES" if "Linear Regression" in ord_res["selected_method"] else "NO"},
        {"Target Metric": "Monthly Late-Delivery Rate (%)", "Method": "3-Month Moving Average", "MAE": late_res["ma_mae"], "RMSE": late_res["ma_rmse"], "Selected": "YES" if "Moving Average" in late_res["selected_method"] else "NO"},
        {"Target Metric": "Monthly Late-Delivery Rate (%)", "Method": "Linear Regression (OLS)", "MAE": late_res["lr_mae"], "RMSE": late_res["lr_rmse"], "Selected": "YES" if "Linear Regression" in late_res["selected_method"] else "NO"},
    ])
    print(eval_table.to_string(index=False))

    print("\n--- NEXT-QUARTER (3-MONTH) OPERATIONAL FORECAST & WARNINGS ---")
    forecast_rows = []
    for idx, ym in enumerate(future_labels):
        pred_ord = round(ord_res["selected_future"][idx])
        pred_late = late_res["selected_future"][idx]
        warn_flags = []
        if pred_ord > cap_ceiling:
            warn_flags.append(f"VOLUME > {int(cap_ceiling)}")
        if pred_late > late_ceiling:
            warn_flags.append(f"LATE_RATE > {late_ceiling}%")
        forecast_rows.append({
            "Forecast Month": ym,
            "Pred Orders": pred_ord,
            "Capacity Ceiling": int(cap_ceiling),
            "Pred Late Rate (%)": pred_late,
            "Max Late Ceiling (%)": late_ceiling,
            "Operational Status": "WARNING: " + " & ".join(warn_flags) if warn_flags else "OK (Within Policy Limits)",
        })
    print(pd.DataFrame(forecast_rows).to_string(index=False))

    fig, (ax1, ax2) = plt.subplots(2, 1, figsize=(11.5, 8.2))
    all_labels = list(ts_df["year_month"]) + future_labels
    x_hist = np.arange(len(ts_df))
    x_test = np.arange(ord_res["train_end"], len(ts_df))
    x_fut = np.arange(len(ts_df), len(ts_df) + 3)

    ax1.plot(x_hist, ts_df["monthly_orders"], marker="o", markersize=4, color="#1A365D", label="Actual Monthly Orders")
    ax1.plot(x_test, ord_res["ma_test_preds"], linestyle="--", marker="s", markersize=4, color="#2F855A", label=f"Moving Avg Test (RMSE={ord_res['ma_rmse']})")
    ax1.plot(x_test, ord_res["lr_test_preds"], linestyle=":", marker="^", markersize=4, color="#D69E2E", label=f"Linear Reg Test (RMSE={ord_res['lr_rmse']})")
    ax1.plot(x_fut, ord_res["selected_future"], marker="D", markersize=6, linewidth=2.2, color="#C53030", label=f"Next-Quarter Forecast ({ord_res['selected_method']})")
    ax1.axhline(cap_ceiling, color="#E53E3E", linestyle="-.", linewidth=1.2, label=f"Hub Capacity Ceiling ({int(cap_ceiling)} orders)")
    ax1.set_title("Q5A: Monthly Order Volume — Historical Fit, Method Comparison & Next-Quarter Forecast", fontsize=11.5, fontweight="bold")
    ax1.set_ylabel("Monthly Orders (Count)", fontsize=9.5)
    ax1.set_xticks(np.arange(0, len(all_labels), 3))
    ax1.set_xticklabels([all_labels[i] for i in range(0, len(all_labels), 3)], rotation=30)
    ax1.legend(loc="upper left", fontsize=8.5, ncol=2)

    ax2.plot(x_hist, ts_df["monthly_late_rate_pct"], marker="o", markersize=4, color="#2B6CB0", label="Actual Late-Delivery Rate (%)")
    ax2.plot(x_test, late_res["ma_test_preds"], linestyle="--", marker="s", markersize=4, color="#2F855A", label=f"Moving Avg Test (RMSE={late_res['ma_rmse']}%)")
    ax2.plot(x_test, late_res["lr_test_preds"], linestyle=":", marker="^", markersize=4, color="#D69E2E", label=f"Linear Reg Test (RMSE={late_res['lr_rmse']}%)")
    ax2.plot(x_fut, late_res["selected_future"], marker="D", markersize=6, linewidth=2.2, color="#C53030", label=f"Next-Quarter Forecast ({late_res['selected_method']})")
    ax2.axhline(late_ceiling, color="#E53E3E", linestyle="-.", linewidth=1.2, label=f"Max Late-Rate Ceiling ({late_ceiling}%)")
    ax2.set_title("Q5B: Monthly Late-Delivery Rate (%) — Historical Fit, Method Comparison & Next-Quarter Forecast", fontsize=11.5, fontweight="bold")
    ax2.set_xlabel("Order Year-Month", fontsize=9.5)
    ax2.set_ylabel("Late-Delivery Rate (%)", fontsize=9.5)
    ax2.set_xticks(np.arange(0, len(all_labels), 3))
    ax2.set_xticklabels([all_labels[i] for i in range(0, len(all_labels), 3)], rotation=30)
    ax2.legend(loc="lower left", fontsize=8.5, ncol=2)

    plt.tight_layout()
    plt.savefig(os.path.join(SCREENSHOT_DIR, "09_q5_forecast_evaluation.png"))
    plt.close()

    return {
        "ord_selected": ord_res["selected_method"],
        "ord_next_q_avg": round(float(np.mean(ord_res["selected_future"]))),
        "late_selected": late_res["selected_method"],
        "late_next_q_avg": round(float(np.mean(late_res["selected_future"])), 2),
        "cap_ceiling": int(cap_ceiling),
        "late_ceiling": late_ceiling,
        "future_labels": future_labels,
    }


def main():
    print("Connecting to Oracle Database STFL-RMS read-only views...")
    conn = get_connection()
    try:
        q1 = analyze_q1_shipping(conn)
        q2 = analyze_q2_discounts(conn)
        q3 = analyze_q3_fraud(conn)
        q4 = analyze_q4_country_gaps(conn)
        q5 = analyze_q5_forecasting(conn)

        print("\n" + "=" * 78)
        print("SUMMARY OF 4 REAL DATA-DRIVEN FINDINGS FOR MANAGEMENT & REPORT")
        print("=" * 78)
        print(
            f"1. [Shipping SLA Bottleneck] '{q1['worst_mode']}' suffers the highest overall late-delivery "
            f"rate at {q1['worst_mode_rate']}% ({q1['worst_mode_late']:,} of {q1['worst_mode_tot']:,} shipments). "
            f"Across regions, Africa records a {q1['africa_rate']}% late-delivery rate across {q1['africa_tot']:,} shipments "
            f"compared to {q1['other_rate']}% across Other Regions."
        )
        print(
            f"2. [Discount Margin Erosion] Un-discounted items (0%) generate an average profit of ${q2['zero_disc_profit']:.2f} "
            f"with a {q2['zero_disc_loss_pct']}% loss-item rate, whereas items in the '{q2['top_disc_band']}' discount band "
            f"drop to ${q2['top_disc_profit']:.2f} average profit with {q2['top_disc_loss_pct']}% of line items losing money."
        )
        print(
            f"3. [Payment & Market Fraud Concentration] '{q3['top_fraud_payment']}' exhibits the highest suspected fraud "
            f"concentration at {q3['top_fraud_pay_rate']}% ({q3['top_fraud_pay_orders']:,} suspected fraud orders), while "
            f"'{q3['top_risk_market']}' leads all markets with a {q3['top_risk_market_pct']}% combined fraud/cancellation rate."
        )
        print(
            f"4. [Country SLA Transit Gap & Next-Quarter Outlook] '{q4['top_country']}' ({q4['top_country_market']}) "
            f"posts the widest average transit gap at +{q4['top_country_gap']:.2f} days over scheduled SLA "
            f"({q4['top_country_late_pct']}% late across {q4['top_country_shipments']:,} shipments). For next quarter "
            f"({q5['future_labels'][0]} to {q5['future_labels'][-1]}), {q5['ord_selected']} projects ~{q5['ord_next_q_avg']:,} "
            f"orders/month (ceiling: {q5['cap_ceiling']:,}) and {q5['late_selected']} projects a {q5['late_next_q_avg']}% "
            f"late-delivery rate (ceiling: {q5['late_ceiling']}%)."
        )
        print("\n>>> All 5 charts saved cleanly inside screenshots/ (05_q1 through 09_q5).")
    finally:
        conn.close()


if __name__ == "__main__":
    main()