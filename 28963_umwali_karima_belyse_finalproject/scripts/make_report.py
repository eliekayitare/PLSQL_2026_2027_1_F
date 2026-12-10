#!/usr/bin/env python
"""
Build the short final-report PDF for WaterLossGuard.

Usage:
    python scripts/make_report.py
Output:
    docs/WaterLossGuard_Report.pdf
"""

import os
from pathlib import Path

from db import oracledb
from PIL import Image as PILImage
from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER, TA_JUSTIFY
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import cm
from reportlab.platypus import (
    BaseDocTemplate, Frame, Image, KeepTogether, PageBreak, PageTemplate,
    Paragraph, Spacer, Table, TableStyle,
)

DB_USER = os.getenv("WLG_DB_USER", "WATERLOSS_GUARD")
DB_PASS = os.getenv("WLG_DB_PASS", "WaterGuard#2026")
DB_DSN = os.getenv("WLG_DB_DSN", "localhost:1521/XEPDB1")

PROJECT = Path(__file__).resolve().parent.parent
CHARTS = PROJECT / "docs" / "charts"
OUT = PROJECT / "docs" / "WaterLossGuard_Report.pdf"

NAVY = colors.HexColor("#12355b")
BLUE = colors.HexColor("#1f77b4")
LIGHT = colors.HexColor("#eef3f8")
GREY = colors.HexColor("#5b6770")


def connect():
    return oracledb.connect(user=DB_USER, password=DB_PASS, dsn=DB_DSN)


def fetch_one(cur, sql):
    cur.execute(sql)
    return cur.fetchone()


def load_metrics():
    conn = connect()
    cur = conn.cursor()
    m = {}
    row = fetch_one(cur, """
        SELECT (SELECT COUNT(*) FROM water_zones),
               (SELECT COUNT(*) FROM reporting_periods),
               (SELECT COUNT(*) FROM water_records),
               (SELECT COUNT(*) FROM leak_alerts),
               (SELECT COUNT(*) FROM field_inspections),
               (SELECT COUNT(*) FROM forecast_runs),
               (SELECT COUNT(*) FROM stg_aguah_raw),
               (SELECT COUNT(*) FROM etl_rejected_rows),
               (SELECT COUNT(*) FROM audit_log)
          FROM dual
    """)
    (m["zones"], m["periods"], m["records"], m["alerts"], m["inspections"],
     m["forecasts"], m["staging"], m["rejected"], m["audit"]) = row

    m["batch"] = fetch_one(cur, """
        SELECT batch_id, rows_read, rows_loaded, rows_rejected,
               ROUND(rows_loaded / rows_read * 100, 2)
          FROM etl_batches ORDER BY started_at DESC FETCH FIRST 1 ROWS ONLY
    """)
    m["top_zone"] = fetch_one(cur, """
        SELECT zone_code, avg_loss_pct, max_loss_pct, total_loss_m3, active_alert_count
          FROM vw_zone_kpis ORDER BY avg_loss_pct DESC FETCH FIRST 1 ROWS ONLY
    """)
    m["worst_period"] = fetch_one(cur, """
        SELECT zone_code, period_code, loss_vol, loss_pct
          FROM vw_zone_period_loss ORDER BY loss_vol DESC FETCH FIRST 1 ROWS ONLY
    """)
    m["dq"] = fetch_one(cur, """
        SELECT ROUND(SUM(meters_missing)/SUM(meters_observed)*100,2),
               ROUND(SUM(meters_zero)/SUM(meters_observed)*100,2),
               ROUND(SUM(loss_vol)/SUM(supplied_vol)*100,2)
          FROM water_records
    """)
    m["forecast"] = {}
    cur.execute("""
        SELECT method_name, COUNT(*), ROUND(AVG(mae),2), ROUND(AVG(mape),2),
               SUM(CASE WHEN risk_flag = 'HIGH_RISK' THEN 1 ELSE 0 END)
          FROM forecast_runs GROUP BY method_name ORDER BY method_name
    """)
    for name, n, mae, wape, high in cur.fetchall():
        m["forecast"][name] = {"n": n, "mae": mae, "wape": wape, "high": high}
    m["top_predictions"] = []
    cur.execute("""
        SELECT zone_code, target_period, method_name, predicted_loss_pct, risk_flag
          FROM vw_forecast_comparison
         WHERE target_period = (SELECT MAX(period_code) FROM reporting_periods)
         ORDER BY predicted_loss_pct DESC, zone_code, method_name
         FETCH FIRST 6 ROWS ONLY
    """)
    for r in cur.fetchall():
        m["top_predictions"].append({
            "zone": r[0], "period": r[1], "method": r[2],
            "loss": r[3], "risk": r[4],
        })
    cur.close()
    conn.close()
    return m


def styles():
    s = getSampleStyleSheet()
    s.add(ParagraphStyle(
        "CoverTitle", parent=s["Title"], fontName="Helvetica-Bold",
        fontSize=26, leading=32, textColor=NAVY, alignment=TA_CENTER,
        spaceAfter=8,
    ))
    s.add(ParagraphStyle(
        "CoverSub", parent=s["Normal"], fontName="Helvetica",
        fontSize=12, leading=17, textColor=GREY, alignment=TA_CENTER,
        spaceAfter=4,
    ))
    s.add(ParagraphStyle(
        "H1", parent=s["Heading1"], fontName="Helvetica-Bold",
        fontSize=15, leading=19, textColor=NAVY, spaceBefore=10, spaceAfter=6,
    ))
    s.add(ParagraphStyle(
        "H2", parent=s["Heading2"], fontName="Helvetica-Bold",
        fontSize=11, leading=14, textColor=BLUE, spaceBefore=7, spaceAfter=4,
    ))
    s.add(ParagraphStyle(
        "Body2", parent=s["BodyText"], fontName="Helvetica", fontSize=9.4,
        leading=13, alignment=TA_JUSTIFY, spaceAfter=5,
    ))
    s.add(ParagraphStyle(
        "Small2", parent=s["BodyText"], fontName="Helvetica", fontSize=8,
        leading=10, textColor=GREY, spaceAfter=3,
    ))
    s.add(ParagraphStyle(
        "Bullet2", parent=s["BodyText"], fontName="Helvetica", fontSize=9.2,
        leading=12.5, leftIndent=12, bulletIndent=3, spaceAfter=3,
    ))
    s.add(ParagraphStyle(
        "Cell", parent=s["BodyText"], fontName="Helvetica", fontSize=7.8,
        leading=9.5, spaceAfter=0,
    ))
    s.add(ParagraphStyle(
        "CellHead", parent=s["BodyText"], fontName="Helvetica-Bold",
        fontSize=7.8, leading=9.5, textColor=colors.white, spaceAfter=0,
    ))
    return s


_STYLES = None


def para(text, style, esc=True):
    global _STYLES
    if isinstance(style, str):
        if _STYLES is None:
            _STYLES = styles()
        style = _STYLES[style]
    if esc:
        text = text.replace("&", "&amp;")
    return Paragraph(text, style)


def chart(path, caption, width=16.6 * cm):
    if not Path(path).exists():
        return []
    w, h = PILImage.open(path).size
    height = width * h / w
    return [
        Image(str(path), width=width, height=height),
        para(caption, "Small2"),
        Spacer(1, 4),
    ]


def table(rows, widths, style):
    data = []
    for i, row in enumerate(rows):
        data.append([
            para(str(cell), "CellHead" if i == 0 else "Cell")
            for cell in row
        ])
    t = Table(data, colWidths=widths, repeatRows=1)
    t.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), NAVY),
        ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
        ("GRID", (0, 0), (-1, -1), 0.4, colors.HexColor("#c9d4df")),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, LIGHT]),
        ("LEFTPADDING", (0, 0), (-1, -1), 4),
        ("RIGHTPADDING", (0, 0), (-1, -1), 4),
        ("TOPPADDING", (0, 0), (-1, -1), 3),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 3),
    ] + style))
    return t


def header_footer(canvas, doc):
    canvas.saveState()
    canvas.setFont("Helvetica", 7.5)
    canvas.setFillColor(GREY)
    canvas.drawString(2.1 * cm, A4[1] - 1.25 * cm,
                      "INSY 8311 - WaterLossGuard - Umwali Karima Belyse (28963)")
    canvas.drawRightString(A4[0] - 2.1 * cm, A4[1] - 1.25 * cm,
                           "PL/SQL final project")
    canvas.setStrokeColor(colors.HexColor("#c9d4df"))
    canvas.line(2.1 * cm, A4[1] - 1.45 * cm, A4[0] - 2.1 * cm, A4[1] - 1.45 * cm)
    canvas.drawString(2.1 * cm, 1.05 * cm, "WaterLossGuard report")
    canvas.drawRightString(A4[0] - 2.1 * cm, 1.05 * cm, f"Page {doc.page}")
    canvas.restoreState()


def build():
    m = load_metrics()
    st = styles()
    doc = BaseDocTemplate(
        str(OUT), pagesize=A4,
        leftMargin=2.1 * cm, rightMargin=2.1 * cm,
        topMargin=1.8 * cm, bottomMargin=1.6 * cm,
        title="WaterLossGuard - Non-Revenue Water & Leak-Risk Monitor",
        author="Umwali Karima Belyse (28963)",
        subject="INSY 8311 PL/SQL final project",
    )
    frame = Frame(doc.leftMargin, doc.bottomMargin, doc.width, doc.height, id="main")
    doc.addPageTemplates([PageTemplate(id="all", frames=[frame],
                                       onPage=header_footer)])

    story = []

    # ---------------- Cover -------------------------------------------------
    story += [Spacer(1, 2.2 * cm)]
    story += [para("WaterLossGuard", "CoverTitle")]
    story += [para("Non-Revenue Water & Leak-Risk Monitor", "CoverSub")]
    story += [Spacer(1, 0.5 * cm)]
    story += [para("INSY 8311 - Database Development with PL/SQL", "CoverSub")]
    story += [para("Final Project Report", "CoverSub")]
    story += [Spacer(1, 1.2 * cm)]
    story += [para("Umwali Karima Belyse", "CoverSub")]
    story += [para("Student ID: 28963", "CoverSub")]
    story += [para("Oracle 21c XE  |  SQL*Plus  |  Python 3", "CoverSub")]
    story += [Spacer(1, 1.2 * cm)]

    cover = [
        ["Deliverable", "Implementation"],
        ["Interface choice", "Option B - PL/SQL package interface, no website"],
        ["Database schema", "WATERLOSS_GUARD, 13 related tables, 8 read-only views"],
        ["Raw data", "AguaH.csv (Kaggle public water-meter dataset), 178,597 meters"],
        ["Sample loaded", f"{m['staging']:,} staging rows (3,000 meters x 84 months)"],
        ["Cleaning result", f"{int(m['batch'][2]):,} clean rows, {int(m['batch'][3]):,} rejected rows"],
        ["Prediction", "MOVING_AVG_3 and LINEAR_REGRESSION, back-tested with MAE and WAPE"],
        ["AI layer", "Python assistant + Ollama, read-only VW_* views only"],
    ]
    story += [table(cover, [4.2 * cm, 12.4 * cm], [])]
    story += [Spacer(1, 0.8 * cm)]
    story += [para(
        "This project turns a real, messy municipal water-meter file into an "
        "auditable non-revenue-water monitoring system.  It demonstrates "
        "schema design, PL/SQL ETL with BULK COLLECT and FORALL, role-based "
        "security, custom exceptions, automatic triggers, immutable history, "
        "two-method forecasting and a read-only natural-language assistant.",
        "Body2")]
    story += [PageBreak()]

    # ---------------- 1. Summary -------------------------------------------
    story += [para("1. Executive summary", "H1")]
    story += [para(
        f"The system monitors {m['zones']} water zones over {m['periods']} monthly "
        f"periods and produces {m['records']:,} zone-period NRW records.  "
        f"The ETL read {int(m['batch'][1]):,} raw staging rows, loaded "
        f"{int(m['batch'][2]):,} ({m['batch'][4]:.2f}%) and rejected "
        f"{int(m['batch'][3]):,} rows with a stored reason.  It created "
        f"{m['alerts']:,} alerts, {m['forecasts']} forecast rows and "
        f"{m['audit']:,} audit events.", "Body2")]
    story += [para(
        f"The worst zone by average apparent loss is {m['top_zone'][0]} at "
        f"{m['top_zone'][1]:.2f}% (maximum {m['top_zone'][2]:.2f}%).  Across all "
        f"loaded records the estimated network loss is {m['dq'][2]:.2f}%.  "
        f"Data quality is a major driver: {m['dq'][0]:.2f}% of observed "
        f"meter-months are missing and {m['dq'][1]:.2f}% read zero.", "Body2")]
    story += [para(
        f"The moving-average model has the lower average MAE "
        f"({m['forecast']['MOVING_AVG_3']['mae']:.2f} loss points) than linear "
        f"regression ({m['forecast']['LINEAR_REGRESSION']['mae']:.2f}).  Both "
        f"methods flag {m['top_zone'][0]} and DOMESTICO_BAJA_H1 as HIGH_RISK "
        f"for the next period, which automatically creates FORECAST_RISK alerts.",
        "Body2")]

    bullets = [
        "13 related tables with primary keys, foreign keys, unique keys and check constraints.",
        "PL/SQL ETL package with an explicit cursor, BULK COLLECT, FORALL, MERGE and a rejection quarantine.",
        "Three roles and five accounts; inactive accounts and wrong roles are blocked by custom exceptions.",
        "Seven triggers: calculated loss, automatic alerts, inspection synchronisation, forecast alerts and immutable audit.",
        "Two forecasting methods back-tested and stored, then used to create operational risk alerts.",
        "Read-only AI assistant restricted to eight analytical views in a READ ONLY transaction.",
    ]
    for b in bullets:
        story.append(Paragraph(b, st["Bullet2"], bulletText="\u2022"))

    # ---------------- 2. Data ----------------------------------------------
    story += [para("2. Problem, data source and scope", "H1")]
    story += [para(
        "Non-revenue water (NRW) is the difference between water put into the "
        "network and water billed to customers.  Utilities need to know where "
        "loss is concentrated, whether the cause is physical leakage or bad "
        "meter data, and which zones are likely to cross a risk threshold next "
        "month.  WaterLossGuard answers those questions with a database, not a "
        "website: the user runs one PL/SQL procedure per action and reads the "
        "result in DBMS_OUTPUT.", "Body2")]
    story += [para(
        "The source is the public AguaH.csv municipal water-meter dataset "
        "(178,597 meter rows, 84 monthly reading columns from 2009-01 to "
        "2015-12, with meter model M and reading unit UL).  The file has no "
        "geography, so the project derives zones from the real tariff (TU) and "
        "use (USO2013) combinations, for example COMERCIAL_IRM or "
        "DOMESTICO_BAJA_H1.  The loader samples 3,000 meters and deliberately "
        "copies about 8.6% of them to reproduce the duplicate rate observed in "
        "the real file, producing 252,000 staging rows.  All validation and "
        "cleaning is done later by PL/SQL.", "Body2")]

    ds = [
        ["Dataset fact", "Value"],
        ["Meter rows in AguaH.csv", "178,597"],
        ["Monthly columns per meter", "84 (2009-01 to 2015-12)"],
        ["Blank readings in full file", "1,309,971"],
        ["Zero readings in full file", "815,803"],
        ["Exact duplicate rows in full file", "15,310"],
        ["Meters sampled for the project", "3,000"],
        ["Staging rows loaded", f"{m['staging']:,}"],
    ]
    story += [table(ds, [8 * cm, 8.6 * cm], [])]
    story += [para(
        "Supply is not measured in this dataset, so supplied_vol is estimated "
        "as billed_vol plus the average valid reading for every missing or zero "
        "meter in the zone-period.  The resulting loss is therefore an "
        "estimate of apparent loss (real leakage plus metering/reading error), "
        "not a metered supply figure.  This is stated in the report and in "
        "the README.", "Body2")]

    # ---------------- 3. Schema --------------------------------------------
    story += [para("3. Database design", "H1")]
    story += [para(
        "The schema has 13 tables.  The core is WATER_ZONES and "
        "REPORTING_PERIODS feeding WATER_RECORDS (one row per zone-period), "
        "with LEAK_ALERTS, FIELD_INSPECTIONS and FORECAST_RUNS hanging off "
        "them.  Staging and quality tables (STG_AGUAH_RAW, ETL_BATCHES, "
        "ETL_REJECTED_ROWS) isolate raw data from the clean model, and "
        "SYS_ROLES, SYS_USERS, SYS_PARAMETERS and AUDIT_LOG provide security, "
        "configuration and immutable history.", "Body2")]

    tables = [
        ["Table", "Purpose"],
        ["SYS_ROLES", "Three application roles"],
        ["SYS_USERS", "Five accounts, including one inactive account"],
        ["SYS_PARAMETERS", "Thresholds and data-quality parameters"],
        ["WATER_ZONES", "Zones derived from real tariff x use combinations"],
        ["REPORTING_PERIODS", "85 monthly periods"],
        ["WATER_RECORDS", "Aggregated billed/supplied/loss per zone-period"],
        ["LEAK_ALERTS", "HIGH_LOSS, SUDDEN_DROP and FORECAST_RISK alerts"],
        ["FIELD_INSPECTIONS", "Field visits and outcomes"],
        ["FORECAST_RUNS", "Two methods per zone and target period"],
        ["STG_AGUAH_RAW", "Raw one-row-per-meter-month staging"],
        ["ETL_BATCHES", "One header per ETL run"],
        ["ETL_REJECTED_ROWS", "Quarantine with a reason for every rejected row"],
        ["AUDIT_LOG", "Append-only who/what/when history"],
    ]
    story += [table(tables, [4.3 * cm, 12.3 * cm], [])]
    story += [para(
        "The complete data dictionary, including every column type, nullability, "
        "default, primary key, foreign key and check constraint, is generated "
        "from Oracle metadata in docs/data_dictionary.md.", "Body2")]

    # ---------------- 4. ETL ------------------------------------------------
    story += [para("4. PL/SQL ETL and data-quality quarantine", "H1")]
    story += [para(
        "WLG_ETL_PKG opens an explicit cursor over the pending staging rows, "
        "BULK COLLECTs them in batches, validates each row in PL/SQL, and uses "
        "FORALL to insert good rows into a temporary collection-driven path and "
        "bad rows into ETL_REJECTED_ROWS.  Clean rows are aggregated with MERGE "
        "into WATER_RECORDS, so re-running a batch is idempotent.  Rejections "
        "cover duplicates, missing readings, non-numeric/negative values, "
        "unknown periods and invalid meters.  The batch header stores read, "
        "loaded and rejected counts and the report procedure prints them.",
        "Body2")]
    story += chart(CHARTS / "07_etl_quality.png",
                   "Figure 1. ETL batch: 80.76% loaded and 19.24% rejected, "
                   "split between duplicate and missing readings.")

    etl = m["batch"]
    rows = [
        ["ETL metric", "Value"],
        ["Batch", str(etl[0])],
        ["Rows read", f"{int(etl[1]):,}"],
        ["Rows loaded", f"{int(etl[2]):,} ({etl[4]:.2f}%)"],
        ["Rows rejected", f"{int(etl[3]):,}"],
        ["Main rejection reasons", "DUPLICATE 29,904; MISSING_READING 18,575"],
        ["Zone-period records produced", f"{m['records']:,}"],
    ]
    story += [table(rows, [7 * cm, 9.6 * cm], [])]
    story += [para(
        "Every rejected row keeps its batch, row hash, meter attributes, period, "
        "raw reading and reason, so the decision can be audited rather than "
        "silently discarded.  If a batch fails, the package rolls back partial "
        "DML and marks the batch FAILED in a clean transaction.", "Body2")]

    # ---------------- 5. Rules / security ----------------------------------
    story += [para("5. Business rules, roles and security", "H1")]
    story += [para(
        "WLG_CORE_PKG centralises authentication and configuration.  Every "
        "public action starts with assert_access, which checks that the account "
        "exists, is ACTIVE, and has one of the allowed roles.  Custom exceptions "
        "map to named Oracle errors so the caller gets a clear message.", "Body2")]

    rules = [
        ["#", "Rule", "Error / action"],
        ["BR1", "Inactive or unknown account cannot act", "ORA-20001"],
        ["BR1", "Role must be allowed for the action", "ORA-20002"],
        ["BR2", "Billed and supplied volumes are required, non-negative, supplied >= billed", "ORA-20004"],
        ["BR3", "Reporting period must exist and be within 2009-01..2016-01", "ORA-20003"],
        ["BR4", "Loss % above the zone threshold creates HIGH_LOSS alert", "Trigger"],
        ["BR5", "Billed-volume drop above the parameter creates SUDDEN_DROP alert", "Trigger"],
        ["BR6", "Audit log cannot be updated or deleted", "ORA-20005"],
        ["BR7", "Duplicate raw rows are rejected, not loaded", "DUPLICATE"],
        ["BR8", "Missing/blank readings are rejected, not loaded", "MISSING_READING"],
        ["BR9", "Risky forecast creates FORECAST_RISK alert", "Trigger"],
        ["BR10", "Inspection completion resolves the alert; dismissal needs a reason", "ORA-20006"],
        ["BR11", "Invalid state or missing parameter is rejected", "ORA-20006 / ORA-20007"],
    ]
    story += [table(rules, [1.4 * cm, 11.3 * cm, 3.9 * cm], [])]
    story += [para(
        "Roles: ADMIN (ETL, users, forecasts, all reports), ANALYST (KPIs, "
        "trends, forecasts, answers) and FIELD_OFFICER (active alerts, "
        "inspections, resolution).  The demo proves that inactive.user is "
        "blocked, field.ops1 cannot run the ETL and analyst.nrw cannot complete "
        "an inspection.", "Body2")]

    # ---------------- 6. Triggers -------------------------------------------
    story += [para("6. Automatic actions and immutable history", "H1")]
    story += [para(
        "Seven triggers turn data changes into automatic actions.  This is the "
        "core of the 'automatic action' requirement and it keeps the rules in "
        "the database rather than in the interface.", "Body2")]
    trig = [
        ["Trigger", "Automatic action"],
        ["trg_wrec_calc", "Calculates loss volume and loss %, validates volumes"],
        ["trg_wrec_alerts", "Creates HIGH_LOSS and SUDDEN_DROP alerts"],
        ["trg_inspection_sync", "Moves an alert to IN_PROGRESS or RESOLVED"],
        ["trg_forecast_alert", "Creates a FORECAST_RISK alert for risky predictions"],
        ["trg_alert_audit", "Writes every alert insert/update/delete to audit_log"],
        ["trg_inspection_audit", "Writes every inspection change to audit_log"],
        ["trg_audit_immutable", "Blocks UPDATE and DELETE on audit_log"],
    ]
    story += [table(trig, [5.1 * cm, 11.5 * cm], [])]
    story += [para(
        f"AUDIT_LOG now holds {m['audit']:,} events.  The demo attempts to update "
        "it and receives ORA-20005, proving the history is append-only.", "Body2")]

    # ---------------- 7. Forecasting ---------------------------------------
    story += [para("7. Two-method prediction used in the system", "H1")]
    story += [para(
        "WLG_FORECAST_PKG scores every zone with at least eight complete "
        "periods.  MOVING_AVG_3 averages the last three loss observations; "
        "LINEAR_REGRESSION fits a least-squares line over the last twelve "
        "points and extrapolates one period.  Both methods are back-tested on "
        "the last three periods using MAE and weighted MAPE, then the next "
        "period's loss and billed volume are stored in FORECAST_RUNS.  A "
        "trigger converts WARNING/HIGH_RISK forecasts into FORECAST_RISK alerts, "
        "so the prediction is actually used by the field workflow.",
        "Body2")]
    story += chart(CHARTS / "05_forecast_comparison.png",
                   "Figure 2. Both methods forecast the next period for the ten "
                   "riskiest zones; the dashed line is the HIGH_RISK threshold.")
    fr = m["forecast"]
    rows = [["Method", "Zones", "Avg MAE", "Avg weighted MAPE", "HIGH_RISK rows"]]
    for name in ("MOVING_AVG_3", "LINEAR_REGRESSION"):
        f = fr[name]
        rows.append([name, f["n"], f"{f['mae']:.2f}", f"{f['wape']:.2f}%", f["high"]])
    story += [table(rows, [5 * cm, 2.2 * cm, 3 * cm, 3.6 * cm, 3 * cm], [])]
    story += [para(
        "MAE is the primary comparison because several zones have near-zero "
        "measured loss, which inflates percentage errors.  The moving average "
        "has the lower MAE on this sample; both methods agree on the two most "
        "dangerous zones, which is a useful stability check.", "Body2")]

    # ---------------- 8. AI -------------------------------------------------
    story += [para("8. 'Ask your system' AI - read-only by construction", "H1")]
    story += [para(
        "scripts/ask_system.py is the natural-language layer.  It never accepts "
        "user SQL: the question is mapped to a fixed whitelist of eight VW_* "
        "views, canned SELECT statements are executed inside SET TRANSACTION "
        "READ ONLY, and the resulting rows are sent to a local Ollama model.  "
        "The model is instructed to answer only from the supplied evidence.  "
        "If Ollama is not installed, the script prints a deterministic evidence "
        "summary and labels it clearly, so the AI can still be demonstrated "
        "without a model download.", "Body2")]
    story += [para(
        "Allowed views: VW_ZONE_PERIOD_LOSS, VW_ZONE_KPIS, VW_ACTIVE_ALERTS, "
        "VW_FORECAST_COMPARISON, VW_ETL_BATCH_SUMMARY, VW_REJECTION_REASONS, "
        "VW_MONTHLY_OVERVIEW, VW_ALERT_SUMMARY.  No INSERT, UPDATE, DELETE or "
        "DDL path exists in the assistant.", "Body2")]

    # ---------------- 9. Answers -------------------------------------------
    story += [para("9. Answers to the five proposal questions", "H1")]
    qa = [
        ("Q1. Highest loss volume and percentage?",
         f"{m['top_zone'][0]} has the highest average loss ({m['top_zone'][1]:.2f}%, "
         f"max {m['top_zone'][2]:.2f}%). {m['worst_period'][0]} in "
         f"{m['worst_period'][1]} has the largest single-period loss volume "
         f"({m['worst_period'][2]:,.2f} m3, {m['worst_period'][3]:.2f}%)."),
        ("Q2. Where and when do alerts occur most?",
         "1,075 alerts were created: 886 HIGH_LOSS, 184 SUDDEN_DROP and 5 "
         "FORECAST_RISK. COMERCIAL_EQ and DOMESTICO_BAJA_MX have the most "
         "HIGH_LOSS alerts (74 each), and alerts fall from 160 HIGH_LOSS in "
         "2009 to 48 in 2015."),
        ("Q3. How do supply, consumption and loss compare?",
         f"Estimated network loss is {m['dq'][2]:.2f}%; the monthly rate falls "
         "from 22.03% in 2009-01 to 8.50% in 2015-12, with a low of 7.78% in "
         "2015-10. Zone averages range from 38.89% down to below 5%."),
        ("Q4. How many rows were loaded or rejected?",
         f"{int(m['batch'][1]):,} rows read, {int(m['batch'][2]):,} loaded "
         f"({m['batch'][4]:.2f}%), {int(m['batch'][3]):,} rejected. The top "
         "reasons are DUPLICATE (29,904) and MISSING_READING (18,575)."),
        ("Q5. What does the forecast say and who is at risk?",
         f"MOVING_AVG_3 has MAE {fr['MOVING_AVG_3']['mae']:.2f}; "
         f"LINEAR_REGRESSION has MAE {fr['LINEAR_REGRESSION']['mae']:.2f}. "
         "COMERCIAL_IRM is predicted at 33.33% loss and DOMESTICO_BAJA_H1 at "
         "22.22% by both methods, both HIGH_RISK for 2016-01."),
    ]
    for q, a in qa:
        story += [para(q, "H2"), para(a, "Body2")]
    story += chart(CHARTS / "01_top_zones_avg_loss.png",
                   "Figure 3. Top ten zones by average apparent loss.")
    story += chart(CHARTS / "02_monthly_loss_trend.png",
                   "Figure 4. Network volume and loss percentage over 84 months.")

    # ---------------- 10. Findings -----------------------------------------
    story += [para("10. Findings and recommendations", "H1")]
    findings = [
        ("Finding 1 - losses are concentrated.",
         f"{m['top_zone'][0]} averages {m['top_zone'][1]:.2f}% loss and reaches "
         f"{m['top_zone'][2]:.2f}%, while {m['worst_period'][0]} in "
         f"{m['worst_period'][1]} loses {m['worst_period'][2]:,.2f} m3 in one "
         "month. Targeting a short list of zones is more effective than a "
         "network-wide campaign."),
        ("Finding 2 - data quality drives apparent loss.",
         f"{m['dq'][0]:.2f}% of observed meter-months are missing and "
         f"{m['dq'][1]:.2f}% read zero; 19.24% of staging rows were rejected. "
         "The highest-loss zones should be checked for meter/reading faults "
         "before assuming physical leakage."),
        ("Finding 3 - the two models agree on the riskiest zones.",
         f"The moving average has the lower MAE "
         f"({fr['MOVING_AVG_3']['mae']:.2f} vs {fr['LINEAR_REGRESSION']['mae']:.2f}) "
         "and both methods flag COMERCIAL_IRM and DOMESTICO_BAJA_H1 as "
         "HIGH_RISK. Converting forecasts into FORECAST_RISK alerts makes the "
         "prediction actionable."),
    ]
    for title, text in findings:
        story += [para(title, "H2"), para(text, "Body2")]
    story += [para(
        "Recommendation: inspect the top five loss zones first, fix metering "
        "and duplicate-capture problems at source, and use the forecast alerts "
        "as a weekly field-work queue.", "Body2")]

    # ---------------- 11. Verification -------------------------------------
    story += [para("11. Verification, limitations and reproducibility", "H1")]
    inspection_word = "inspection" if m["inspections"] == 1 else "inspections"
    story += [para(
        f"All objects compile VALID.  The database currently holds "
        f"{m['staging']:,} staging rows, {int(m['batch'][2]):,} clean rows, "
        f"{m['records']:,} zone-period records, {m['alerts']:,} alerts, "
        f"{m['inspections']} {inspection_word} and {m['audit']:,} audit events.  "
        "Security tests prove that inactive accounts and unauthorized roles are "
        "blocked, negative or inconsistent volumes are rejected, and audit "
        "history cannot be changed.  The Option B demo runs end to end from "
        "sql/09_run_etl.sql and sql/10_demo.sql.", "Body2")]
    story += [para(
        "Limitations: the dataset has no geography, so zones are derived from "
        "tariff/use codes; supply is estimated rather than metered; only 3,000 "
        "of 178,597 meters are sampled; and Ollama may not be installed on the "
        "marking machine, in which case the assistant falls back to a labelled "
        "evidence summary.  The SQL, Python and chart scripts are all included "
        "so every number can be reproduced.", "Body2")]
    story += [para("Reproduction commands", "H2")]
    code = [
        "cd 28963_umwali_karima_belyse_finalproject",
        "sqlplus WATERLOSS_GUARD/WaterGuard#2026@localhost:1521/XEPDB1 @sql/run_all.sql",
        "python scripts/charts.py",
        "python scripts/ask_system.py --question \"Which zones have the highest loss?\"",
    ]
    for line in code:
        story += [para(f"<font name='Courier' size='8'>{line}</font>", "Body2")]

    doc.build(story)
    print(f"Wrote {OUT}")


if __name__ == "__main__":
    build()
