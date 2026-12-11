"""
SokoTrust design system: colours, page styling, wording and reusable components.

Presentation only - nothing here reads or changes the database.
Forest green = structure and main buttons; champagne gold = accents only.
Streamlit's own theme colours are in .streamlit/config.toml, the CSS in style.css.
"""
import re
from html import escape
from pathlib import Path

import pandas as pd
import streamlit as st

from pictures import picture

CSS_FILE = Path(__file__).with_name("style.css")

# ------------------------------------------------------------------ wording
LABELS = {
    "purchase_ts": "Ordered", "approved_ts": "Approved", "shipped_ts": "Shipped", "delivered_ts": "Delivered",
    "estimated_delivery_date": "Expected by", "order_total_rwf": "Total (RWF)", "paid_rwf": "Paid (RWF)",
    "amount_rwf": "Amount (RWF)", "unit_price_rwf": "Price (RWF)", "line_total_rwf": "Line total (RWF)",
    "sales_rwf": "Sales (RWF)", "stock_qty": "In stock", "is_late": "Late?", "late_days": "Days late",
    "main_seller_id": "Seller ID", "review_count": "Reviews", "business_name": "Seller", "district_name": "District",
    "category_name": "Category", "product_name": "Product", "current_trust_score": "Trust Score",
    "score_value": "Trust Score", "trust_score_at_time": "Trust Score then",
    "seller_status_at_time": "Seller status then", "current_seller_status": "Seller status now",
    "latest_licence_status": "Licence status", "can_sell": "Can sell?", "is_visible": "Visible?",
    "is_simulated": "Simulated?", "filed_at": "Filed", "ack_deadline": "Acknowledge by",
    "response_deadline": "Respond by", "acknowledged_at": "Acknowledged", "responded_at": "Responded",
    "response_text": "Seller response", "hours_left_to_ack": "Hours left to acknowledge",
    "days_left_to_respond": "Days left to respond", "ack_missed": "72-hour deadline missed?",
    "response_missed": "15-day deadline missed?", "missed_ack": "Missed 72-hour acknowledgement",
    "missed_response": "Missed 15-day response", "complaint_text": "Complaint", "recorded_by_name": "Recorded by",
    "decided_by_name": "Decided by", "seller_rdb_number": "RDB registration", "rdb_reg_number": "RDB registration",
    "licence_rdb_number": "RDB number on licence", "officer_name": "Officer", "submitted_at": "Applied",
    "complaint_rate_pct": "Orders with a complaint (%)", "late_pct": "Late (%)", "pct_1_2_star": "1-2 star reviews (%)",
    "avg_review_score": "Average review score", "corr_days_late_vs_score": "Correlation: days late vs review score",
    "mae": "Average error (MAE)", "abs_error": "Error", "action_ts": "When", "app_username": "User",
    "db_user": "Database user", "month_start": "Month", "target_month": "Month", "band": "Trust Score band",
    "bucket": "Delivery", "delivery_group": "Delivery", "ma_window": "Moving-average window", "customer_name": "Customer",
}


def label(col):
    """Database column name -> heading a person can read."""
    if col in LABELS:
        return LABELS[col]
    text = " ".join("ID" if w == "id" else "RDB" if w == "rdb" else "(RWF)" if w == "rwf" else w
                    for w in str(col).split("_"))
    return text[:1].upper() + text[1:]


def words(code):
    """'RESPONSE_DEADLINE_MISSED' -> 'Response deadline missed'. Other text is returned unchanged."""
    if isinstance(code, str) and re.fullmatch(r"[A-Z][A-Z0-9]*([_ ][A-Z0-9]+)*", code):
        return re.sub(r"\b(rdb|rica)\b", lambda m: m.group().upper(), code.replace("_", " ").capitalize(), flags=re.I)
    return code


def category(name):
    return str(name).replace("_", " ").capitalize()


def missing(v):
    return v is None or (not isinstance(v, str) and pd.isna(v))


def rwf(v):
    return "-" if missing(v) else f"{int(v):,} RWF"


def day(v):
    return "-" if missing(v) else f"{v.day} {v:%b %Y}"


# ------------------------------------------------------------ status labels
# (background, text) pairs; every pair has at least 7:1 contrast
GOOD, WAIT, BAD, OFF = ("#DDEFE2", "#1D5233"), ("#FBEFD2", "#664600"), ("#F8E1DD", "#86271D"), ("#E9ECE7", "#4A544C")
STATUS_COLOR = {
    **dict.fromkeys(["ACTIVE", "VERIFIED", "DELIVERED", "RESOLVED", "RESPONDED", "PAID", "SUCCESS", "COMPLETED", "LOW",
                     "ON_TRACK", "VISIBLE"], GOOD),
    **dict.fromkeys(["PENDING", "SUBMITTED", "CREATED", "APPROVED", "SHIPPED", "REQUESTED", "OPEN", "ACKNOWLEDGED",
                     "INVESTIGATING", "MEDIUM", "NOT_PAID"], WAIT),
    **dict.fromkeys(["SUSPENDED", "BLOCKED", "REJECTED", "EXPIRED", "CONFIRMED", "DENIED", "FAILED", "HIGH", "CRITICAL",
                     "OVERDUE"], BAD),
    **dict.fromkeys(["CLOSED", "CANCELLED", "DISMISSED", "INACTIVE", "HIDDEN", "REFUNDED"], OFF),
}
STATUS_COLS = re.compile(r"(status(_at_time)?|severity|outcome|^deadline)$")
CODE_COLS = re.compile(r"(_type|^method|^best_method|^trigger_event|^delivery_group|^prediction_kind|_source|^action|^role_code)$")
SCORE_COLS = {"current_trust_score", "score_value", "trust_score_at_time"}


def is_code(col):
    """True for columns that hold codes such as ACTIVE or FAKE_REVIEWS (never names or free text)."""
    return bool(STATUS_COLS.search(col) or CODE_COLS.search(col))


def icon(name):
    return f'<span class="ic" aria-hidden="true">{name}</span>'


def pill(code):
    bg, ink = STATUS_COLOR.get(code, OFF)
    return f'<span class="sk-pill" style="background:{bg};color:{ink}">{escape(str(words(code) or "None"))}</span>'


def verified():
    return f'<span class="sk-pill sk-verified">{icon("verified")}RDB verified</span>'


# ------------------------------------------------------------ page elements
def style():
    st.html(f"<style>{CSS_FILE.read_text(encoding='utf-8')}</style>")


def brand():
    st.html(f'<div class="sk-brand"><span class="mark">{icon("verified_user")}</span>'
            "<div><b>SokoTrust</b><small>Shop confidently. Sell responsibly.</small></div></div>")


def title(text, subtitle=""):
    st.html(f'<div class="sk-title"><h1>{escape(text)}</h1><p>{escape(subtitle)}</p></div>')


def section(text, subtitle=""):
    st.html(f'<div class="sk-sec"><h2>{escape(text)}</h2>' + (f"<p>{escape(subtitle)}</p>" if subtitle else "") + "</div>")


def card(name):
    """White rounded container. name must be unique on the page."""
    return st.container(border=True, key=f"card_{name}")


def stats(items):
    """Statistic cards. items: (label, value, icon[, note[, 'warn' or 'bad']])."""
    html = ""
    for text, value, ic, *more in items:
        note, tone = (more + ["", ""])[:2]
        if isinstance(value, str):
            shown = escape(value)
        else:
            shown = f"{int(value):,}" if float(value).is_integer() else f"{value:,.1f}"
        html += (f'<div class="sk-stat {tone}">{icon(ic)}<div><small>{escape(text)}</small><b>{shown}</b>'
                 + (f"<em>{escape(note)}</em>" if note else "") + "</div></div>")
    st.html(f'<div class="sk-stats">{html}</div>')


def banner(tone, heading, text=""):
    """tone: info, good, warn or bad."""
    ic = {"info": "info", "good": "check_circle", "warn": "warning", "bad": "gpp_bad"}[tone]
    st.html(f'<div class="sk-banner {tone}" role="status">{icon(ic)}<div><b>{escape(heading)}</b>'
            f'<span class="t">{escape(text)}</span></div></div>')


def empty(heading, text="", ic="inbox"):
    st.html(f'<div class="sk-empty">{icon(ic)}<b>{escape(heading)}</b>{escape(text)}</div>')


def facts(items):
    """Label/value grid. Plain values are escaped; a one-item tuple holds ready-made HTML such as (pill(...),)."""
    out = ""
    for name, value in items:
        shown = value[0] if isinstance(value, tuple) else f"<b>{'-' if missing(value) else escape(str(value))}</b>"
        out += f"<div><small>{escape(name)}</small>{shown}</div>"
    st.html(f'<div class="sk-facts">{out}</div>')


def steps(current):
    """Order progress: Created > Approved > Shipped > Delivered."""
    if current == "CANCELLED":
        st.html(pill("CANCELLED"))
        return
    order = ["CREATED", "APPROVED", "SHIPPED", "DELIVERED"]
    at = order.index(current)
    st.html('<div class="sk-steps">' + "".join(
        f'<span class="{"now" if i == at else "done" if i < at else ""}">{words(s)}</span>'
        for i, s in enumerate(order)) + "</div>")


def go(page):
    """Open another page of the same role. Use it as a button's on_click."""
    st.session_state.page = page


# ------------------------------------------------------------------- tables
def table(df, height=None, empty_text="Nothing to show here yet", **kw):
    """Show a DataFrame with readable headings, dates, amounts and coloured statuses."""
    if df is None or df.empty:
        empty(empty_text)
        return
    view, cfg = df.copy(), {}
    cc = st.column_config
    for col in df.columns:
        s, name = df[col], label(col)
        present = s.dropna()
        cfg[col] = cc.Column(name)
        if present.empty:
            view[col] = pd.Series([""] * len(df), index=df.index, dtype=object)
        elif STATUS_COLS.search(col) and present.map(lambda v: isinstance(v, str)).all():
            codes = sorted(present.unique())
            view[col] = pd.Series([[] if pd.isna(v) else [v] for v in s], index=df.index, dtype=object)
            cfg[col] = cc.MultiselectColumn(name, options=codes, format_func=words,
                                            color=[STATUS_COLOR.get(c, OFF)[0] for c in codes])
        elif set(present.unique()) <= {"Y", "N"}:
            view[col] = s.map({"Y": "Yes", "N": "No"})
        elif pd.api.types.is_datetime64_any_dtype(s):
            if col in ("month_start", "target_month", "first_month", "last_month"):
                cfg[col] = cc.DateColumn(name, format="MMM YYYY")
            elif col.endswith(("_date", "_day")):
                cfg[col] = cc.DateColumn(name, format="D MMM YYYY")
            else:
                cfg[col] = cc.DatetimeColumn(name, format="D MMM YYYY, HH:mm")
        elif col in SCORE_COLS:
            cfg[col] = cc.ProgressColumn(name, min_value=0, max_value=100, format="%.1f", color="#2E7D55")
        elif pd.api.types.is_numeric_dtype(s):
            fmt = "%d" if col.endswith("_id") else "%.4f" if col.startswith("corr_") else "localized"
            cfg[col] = cc.NumberColumn(name, format=fmt)
        elif CODE_COLS.search(col):
            view[col] = s.map(words)
        elif col == "category_name":
            view[col] = s.map(category)
    st.dataframe(view, width="stretch", hide_index=True, height=height or "auto", column_config=cfg, placeholder="-", **kw)


def pick(title, df, id_col, *detail_cols, key=None):
    """Select box over the rows of df that shows 'No. 12 · Open · Seller name' and returns the id.

    The choice is remembered as "pick_<key>", so the same row stays open after an action changes its
    status. The widget itself has no key: Streamlit would then keep showing the old status text.
    """
    key = f"pick_{key or title}"      # own prefix, so it can never clash with the key of a widget
    rows = df.drop_duplicates(id_col).set_index(id_col)

    def show(i):
        bits = [str(words(rows.at[i, c]) if is_code(c) else rows.at[i, c])
                for c in detail_cols if not missing(rows.at[i, c])]
        return " · ".join([f"No. {i}"] + bits)
    ids = [int(i) for i in rows.index]
    last = st.session_state.get(key)
    st.session_state[key] = st.selectbox(title, ids, index=ids.index(last) if last in ids else 0, format_func=show)
    return st.session_state[key]


def search(df, text, *cols):
    """Rows where any of cols contains text (ignoring case)."""
    if not text:
        return df
    hit = pd.Series(False, index=df.index)
    for c in cols:
        hit |= df[c].astype(str).str.contains(text.strip(), case=False, regex=False, na=False)
    return df[hit]


def year_filter(df, col, key):
    """Year selector for monthly charts. The data has imported history (2016-2018) and live
    activity (2026), so one axis for everything would be mostly empty space."""
    years = sorted((int(y) for y in df[col].dt.year.unique()), reverse=True)
    if len(years) < 2:
        return df
    busiest = int(df.groupby(df[col].dt.year)[col].nunique().sort_index(ascending=False).idxmax())
    year = st.selectbox("Year", ["All years"] + years, index=1 + years.index(busiest), key=key, width=180)
    return df if year == "All years" else df[df[col].dt.year == year]


@st.dialog("Please confirm")
def confirm(question, button, action, reason=None):
    """Ask before an important action. action(reason_text) runs it.
    reason: None = no text box, 'optional' or 'required'."""
    st.write(question)
    note = ""
    if reason:
        note = st.text_area(f"Reason ({reason})", key="confirm_reason")
    if st.button(button, type="primary", width="stretch", key="confirm_yes"):
        if reason == "required" and not note.strip():
            st.error("Please write a reason. It is kept in the decision history.")
        else:
            action(note.strip() or None)


# -------------------------------------------------------------- Trust Score
def score_band(score):
    """Wording and colour only. The suspension threshold itself is applied by Oracle (Rule 8)."""
    if score < 40:
        return "Very low", "#B0472F"
    if score < 60:
        return "Low", "#C28A24"
    if score < 80:
        return "Fair", "#C28A24"
    return ("Good" if score < 90 else "Excellent"), "#2E7D55"


def trust(score, losses=()):
    """Score ring plus the points lost per reason. losses: (reason, points lost, most points, detail)."""
    word, color = score_band(score)
    rows = "".join(
        f'<div class="row"><span>{escape(name)} <small>({escape(detail)})</small></span><b>{f"-{float(lost):.1f}" if float(lost) >= 0.05 else "0"}</b>'
        f'<div class="bar"><i style="width:{min(100, 100 * float(lost) / most) if most else 0:.0f}%"></i></div></div>'
        for name, lost, most, detail in losses)
    st.html(f'<div class="sk-trust"><div class="sk-ring" style="--v:{score:.1f};--c:{color}"><div><b>{score:.1f}</b>'
            f"<small>out of 100</small><small><strong>{word}</strong></small></div></div>"
            + (f'<div class="sk-loss">{rows}</div>' if rows else "") + "</div>")


# ----------------------------------------------------------------- products
# Icons for the category buttons, and for products if the photo files are missing. First match wins.
CATEGORY_ICONS = [
    ("pet", "pets"), ("baby", "child_care"), ("toy", "toys"), ("shoe", "steps"), ("bag", "shopping_bag"),
    ("luggage", "luggage"), ("fashio", "apparel"), ("cloth", "apparel"), ("watch", "watch"), ("perfume", "spa"),
    ("health", "spa"), ("book", "menu_book"), ("stationery", "edit_note"), ("music", "music_note"), ("cd", "album"),
    ("dvd", "album"), ("audio", "headphones"), ("game", "sports_esports"), ("computer", "computer"), ("pc", "computer"),
    ("tablet", "tablet"), ("print", "print"), ("teleph", "smartphone"), ("electronic", "devices"),
    ("coffee", "coffee_maker"), ("drink", "local_cafe"), ("food", "restaurant"), ("kitchen", "kitchen"), ("bed", "bed"),
    ("furniture", "chair"), ("office", "desk"), ("garden", "yard"), ("flower", "local_florist"),
    ("construction", "construction"), ("tool", "handyman"), ("light", "lightbulb"), ("air_cond", "mode_fan"),
    ("appliance", "blender"), ("house", "home"), ("home", "home"), ("auto", "directions_car"), ("sport", "sports_soccer"),
    ("handicraft", "palette"), ("art", "palette"), ("agro", "agriculture"), ("industry", "factory"),
    ("security", "security"), ("party", "celebration"), ("christmas", "celebration"), ("cool", "star"),
]


def category_icon(name):
    return next((ic for key, ic in CATEGORY_ICONS if key in str(name).lower()), "inventory_2")


def product_html(p, large=False):
    photo = picture(p.photo_no, p.product_name, p.category_name)
    shown = f'<img src="{photo}" alt="" loading="lazy">' if photo else icon(category_icon(p.category_name))
    st.html(f"""<div class="sk-prod{' large' if large else ''}"><div class="pic">{verified()}{shown}</div>
      <div class="cat">{escape(category(p.category_name))}</div><div class="name">{escape(str(p.product_name))}</div>
      <div class="price">{rwf(p.unit_price_rwf)}</div><div class="meta">{escape(str(p.business_name))} · {escape(str(p.district_name))}</div>
      <div class="meta">Seller Trust Score <b>{p.current_trust_score:.0f}</b>/100</div></div>""")
