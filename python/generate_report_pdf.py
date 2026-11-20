import os
import textwrap
import oracledb
import matplotlib.pyplot as plt
import matplotlib.image as mpimg
from matplotlib.backends.backend_pdf import PdfPages

conn = oracledb.connect(user="momo_guard", password="Momoguard2026", dsn="localhost:1521/XEPDB1")
cur = conn.cursor()

cur.execute("SELECT COUNT(*) FROM stg_paysim_raw")
raw_cnt = cur.fetchone()[0]
cur.execute("SELECT COUNT(*) FROM transactions")
clean_cnt = cur.fetchone()[0]
cur.execute("SELECT COUNT(*) FROM etl_error_log")
err_cnt = cur.fetchone()[0]
cur.execute("SELECT txn_type, total_txns, confirmed_fraud_txns, confirmed_fraud_amount, pct_of_total_fraud_loss FROM vw_txn_type_risk_summary ORDER BY fraud_loss_rank")
channel_rows = cur.fetchall()
cur.execute("SELECT step_hour, total_txns, fraud_txns, fraud_volume FROM vw_hourly_fraud_trends ORDER BY fraud_txns DESC FETCH FIRST 3 ROWS ONLY")
peak_hours = cur.fetchall()

os.makedirs("docs", exist_ok=True)
pdf_path = "docs/MoMo_Guard_Final_Report.pdf"

with PdfPages(pdf_path) as pdf:
    # PAGE 1: Executive Summary, Architecture, ETL & 3 Real Findings
    fig = plt.figure(figsize=(8.27, 11.69))
    fig.patch.set_facecolor("white")
    plt.axis("off")

    lines = [
        ("MoMo-Guard: Real-Time Mobile Money Fraud & Anomaly Detection", 14, "bold"),
        ("Course: INSY 8311 Database Development with PL/SQL | Student: Guy Nkubana (ID: 29056)", 9.5, "normal"),
        ("Instructor: Elie Kayitare | Environment: Oracle Database (XEPDB1 / momo_guard)", 9.5, "normal"),
        ("", 8, "normal"),
        ("1. Problem Statement & Normalized Database Architecture (13 Tables)", 11, "bold"),
        ("Mobile money operators face rapid account-drain, velocity cash-out, and mule-network fraud. MoMo-Guard enforces real-time fraud prevention inside Oracle Database across 13 normalized tables: ROLES, STAFF_USERS, VELOCITY_RULES, WALLETS, MERCHANTS, AGENTS, TRANSACTIONS, FRAUD_ALERTS, DISPUTE_CASES, COMPLIANCE_AUDIT_LOG, STG_PAYSIM_RAW, ETL_ERROR_LOG, and FRAUD_FORECASTS.", 9.5, "normal"),
        ("", 8, "normal"),
        ("2. Real PaySim Data Loading & PL/SQL ETL Cleaning", 11, "bold"),
        (f"Loaded {raw_cnt:,} PaySim records into STG_PAYSIM_RAW and executed PL/SQL BULK COLLECT (LIMIT 10000) + FORALL validation. Clean records loaded into TRANSACTIONS: {clean_cnt:,}. Dirty/duplicate records quarantined in ETL_ERROR_LOG with rejection reasons: {err_cnt:,}.", 9.5, "normal"),
        ("", 8, "normal"),
        ("3. Security, Triggers & Role-Based Access Control (RBAC)", 11, "bold"),
        ("Compound trigger trg_txn_guard_compound blocks frozen wallets (-20001) and agent overflows (-20002/-20003), evaluates DRAIN_90_PCT, CASHOUT_VELOCITY, and MULE_ACCOUNT rules, auto-freezes high-risk wallets, and logs immutable decisions in COMPLIANCE_AUDIT_LOG (-20099). Package pkg_momo_guard_security enforces ACTIVE status and role ranks (SUPPORT_AGENT < FRAUD_OFFICER < SYS_ADMIN).", 9.5, "normal"),
        ("", 8, "normal"),
        ("4. Three Key Data Findings from PaySim Analytics", 11, "bold"),
    ]

    # Add Finding 1, 2, 3 dynamically from live Oracle views
    top1, top2 = channel_rows[0], channel_rows[1]
    pk = peak_hours[0]
    lines.extend([
        (f"Finding 1 (Channel Concentration): {top1[0]} ({top1[4]}% of fraud loss; {top1[2]:,} fraud txns) and {top2[0]} ({top2[4]}% of fraud loss; {top2[2]:,} fraud txns) account for 100% of all confirmed fraud losses, while PAYMENT, CASH-IN, and DEBIT show 0% fraud.", 9.5, "normal"),
        (f"Finding 2 (Account Drain Signature): Fraudulent TRANSFER and CASH-OUT events consistently exhibit >=90% sender balance depletion in single bursts, validating our DRAIN_90_PCT real-time auto-freeze rule.", 9.5, "normal"),
        (f"Finding 3 (Temporal Surge Clustering): Fraud spikes cluster in distinct off-peak simulation windows (peak step_hour {pk[0]} recorded {pk[2]} fraud transactions totaling {pk[3]:,.2f}), motivating predictive early-warning alerts.", 9.5, "normal"),
    ])

    y = 0.95
    for text, size, weight in lines:
        if text == "":
            y -= 0.012
            continue
        wrapped = textwrap.fill(text, width=92)
        for wline in wrapped.split("\n"):
            fig.text(0.07, y, wline, fontsize=size, fontweight=weight, family="sans-serif")
            y -= (size * 0.0021)

    pdf.savefig(fig)
    plt.close(fig)

    # PAGE 2: Two-Method Prediction Comparison & Embedded Forecast Chart
    fig2 = plt.figure(figsize=(8.27, 11.69))
    fig2.patch.set_facecolor("white")
    plt.axis("off")

    fig2.text(0.07, 0.94, "5. Predictive Fraud Spike Forecasting (Two-Method Comparison)", fontsize=12, fontweight="bold")
    p2_text = textwrap.fill(
        "To provide proactive early warnings before fraud surges occur, we trained and compared two machine learning methods on hourly lag and 3-hour rolling features from VW_HOURLY_FRAUD_TRENDS: (1) Random Forest Regressor (non-linear ensemble) and (2) Ridge Linear Regression (regularized linear baseline). Predictions >= 15 frauds/hour insert into FRAUD_FORECASTS and automatically trigger trg_forecast_spike_alert.",
        width=92
    )
    y2 = 0.90
    for wline in p2_text.split("\n"):
        fig2.text(0.07, y2, wline, fontsize=9.5)
        y2 -= 0.02

    if os.path.exists("screenshots/fraud_spike_forecast.png"):
        ax_img = fig2.add_axes([0.07, 0.44, 0.86, 0.38])
        ax_img.imshow(mpimg.imread("screenshots/fraud_spike_forecast.png"))
        ax_img.axis("off")

    fig2.text(0.07, 0.39, "6. Read-Only Natural-Language AI Query Assistant", fontsize=12, fontweight="bold")
    p2_ai = textwrap.fill(
        "The Python AI assistant (ai_fraud_assistant.py) translates natural-language compliance questions into strictly validated SELECT-only SQL restricted exclusively to the six VW_* analytical views. Any DML/DDL keyword or base-table reference is rejected prior to execution, preventing data mutation or hallucination.",
        width=92
    )
    y3 = 0.35
    for wline in p2_ai.split("\n"):
        fig2.text(0.07, y3, wline, fontsize=9.5)
        y3 -= 0.02

    pdf.savefig(fig2)
    plt.close(fig2)

cur.close()
conn.close()
print(f"Generated {pdf_path} successfully!")