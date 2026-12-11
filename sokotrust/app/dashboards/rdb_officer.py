"""RDB officer: verify, reject, suspend and reinstate business licences."""
import pandas as pd
import streamlit as st

import charts
import ui
from dashboards import shared
from dashboards.shared import me
from db import act, cached

COLUMNS = ["licence_id", "business_name", "seller_rdb_number", "licence_number", "submitted_at", "licence_status", "expiry_date",
           "seller_status", "district_name"]


def licences():
    return cached("SELECT * FROM v_licence_applications ORDER BY submitted_at DESC, licence_id DESC")


def expiring(df):
    """Verified licences that expire within the warning period set in Oracle."""
    now = pd.Timestamp.now().normalize()
    return df[(df.licence_status == "VERIFIED") & df.expiry_date.between(now, now + pd.Timedelta(days=shared.config()["LICENCE_WARNING_DAYS"]))]


def verify(lid, note):
    act("proc", "SELLER_PKG.VERIFY_LICENCE", me(), lid, note, success="Licence verified. The seller can now sell.")


def reject(lid, note):
    act("proc", "SELLER_PKG.REJECT_LICENCE", me(), lid, note, success="Licence rejected. The seller can see your reason.")


def suspend(lid, note):
    act("proc", "SELLER_PKG.SUSPEND_LICENCE", me(), lid, note, success="Licence suspended. The seller's products are hidden.")


def reinstate(lid, note):
    act("proc", "SELLER_PKG.REINSTATE_LICENCE", me(), lid, note, success="Licence reinstated. The seller can sell again.")


def review(df, key):
    """Search box, list, and the details of one licence with the decisions its status allows."""
    text = st.text_input("Search business, RDB number or licence number", icon=":material/search:", key=f"{key}_text")
    df = ui.search(df, text, "business_name", "seller_rdb_number", "licence_number")
    ui.table(df[COLUMNS], empty_text="No licences to show")
    if df.empty:
        return
    lid = ui.pick("Choose a licence", df, "licence_id", "business_name", "licence_number", "licence_status", key=f"{key}_pick")
    x = df[df.licence_id == lid].iloc[0]
    with ui.card("licence"):
        ui.facts([("Business", x.business_name), ("District", x.district_name), ("Licence status", (ui.pill(x.licence_status),)),
                  ("Seller status", (ui.pill(x.seller_status),)), ("RDB number of the seller", x.seller_rdb_number),
                  ("RDB number on the licence", x.licence_rdb_number), ("Licence number", x.licence_number),
                  ("Issued", ui.day(x.issue_date)), ("Expires", ui.day(x.expiry_date)), ("Applied", ui.day(x.submitted_at)),
                  ("Decided by", x.officer_name), ("Decided on", ui.day(x.decision_at))])
        if not ui.missing(x.decision_note):
            st.caption(f"Decision note: {x.decision_note}")
        if x.is_simulated == "Y":
            st.caption("Simulated licence: it was generated for an imported Olist seller.")
        if x.licence_status == "SUBMITTED":
            if x.seller_rdb_number != x.licence_rdb_number:
                ui.banner("bad", "The RDB numbers do not match", "Oracle will refuse to verify this licence.")
            a, b = st.columns(2)
            if a.button("Verify licence", type="primary", icon=":material/verified:", width="stretch", key=f"{key}_verify"):
                ui.confirm(f"Verify the licence of {x.business_name}? They will be able to sell immediately.", "Verify licence",
                           lambda note: verify(lid, note), reason="optional")
            if b.button("Reject", icon=":material/block:", width="stretch", key=f"{key}_reject"):
                ui.confirm(f"Reject the licence of {x.business_name}?", "Reject licence", lambda note: reject(lid, note), reason="required")
        elif x.licence_status == "VERIFIED":
            if st.button("Suspend licence", icon=":material/pause_circle:", key=f"{key}_suspend"):
                ui.confirm(f"Suspend the licence of {x.business_name}? Their products will be hidden and sales will stop.",
                           "Suspend licence", lambda note: suspend(lid, note), reason="required")
        elif x.licence_status == "SUSPENDED":
            if st.button("Reinstate licence", type="primary", icon=":material/restart_alt:", key=f"{key}_reinstate"):
                ui.confirm(f"Reinstate the licence of {x.business_name}?", "Reinstate licence", lambda note: reinstate(lid, note), reason="optional")


def overview():
    df = licences()
    n = df.licence_status.value_counts()
    pending, soon = int(n.get("SUBMITTED", 0)), len(expiring(df))
    ui.stats([("Total applications", len(df), "folder_open"),
              ("Pending verification", pending, "pending_actions", "", "warn" if pending else ""),
              ("Verified licences", int(n.get("VERIFIED", 0)), "verified"), ("Rejected", int(n.get("REJECTED", 0)), "block"),
              ("Suspended", int(n.get("SUSPENDED", 0)), "pause_circle"), ("Expired", int(n.get("EXPIRED", 0)), "event_busy"),
              ("Expiring soon", soon, "event_upcoming", f"Within {int(shared.config()['LICENCE_WARNING_DAYS'])} days", "warn" if soon else "")])
    c1, c2 = st.columns(2)
    with c1:
        charts.bar(n.rename_axis("licence_status").reset_index(name="licences"), "licence_status", "licences", "Licences by status")
    with c2:
        wait = df[df.licence_status == "SUBMITTED"].district_name.value_counts().head(8).rename_axis("district_name").reset_index(name="applications")
        charts.bar(wait, "district_name", "applications", "Pending applications by district", horizontal=True)
    ui.section("Waiting longest", "Oldest applications that still need a decision")
    ui.table(df[df.licence_status == "SUBMITTED"].sort_values("submitted_at").head(6)[COLUMNS], empty_text="No pending applications")
    st.button("Open Pending Verification", type="primary", on_click=ui.go, args=["Pending Verification"])


def applications():
    df = licences()
    status = st.multiselect("Licence status", ["SUBMITTED", "VERIFIED", "REJECTED", "SUSPENDED", "EXPIRED"], format_func=ui.words, placeholder="All")
    review(df[df.licence_status.isin(status)] if status else df, "all")


def only(status, key, ascending=False):
    def page():
        df = licences()
        review(df[df.licence_status == status].sort_values("submitted_at", ascending=ascending), key)
    return page


def expiring_page():
    df = licences()
    days = int(shared.config()["LICENCE_WARNING_DAYS"])
    t1, t2 = st.tabs([f"Expiring within {days} days", "Already expired"])
    with t1:
        review(expiring(df).sort_values("expiry_date"), "soon")
    with t2:
        ui.table(df[df.licence_status == "EXPIRED"].sort_values("expiry_date", ascending=False)[COLUMNS], empty_text="No expired licences")


def history():
    t1, t2 = st.tabs(["Licence decisions", "Seller file"])
    with t1:
        df = cached("SELECT decided_at, business_name, decision_type, decided_by_name, reason FROM v_rica_decisions "
                    "WHERE decision_type LIKE 'LICENCE%' ORDER BY decision_id DESC")
        text = st.text_input("Search business, officer or reason", icon=":material/search:")
        ui.table(ui.search(df, text, "business_name", "decided_by_name", "reason"), empty_text="No decisions found")
    with t2:
        s = shared.choose_seller("rdb_seller")
        if s is not None:
            shared.seller_file(s.seller_id)


def notifications():
    df = licences()
    pending, soon = int((df.licence_status == "SUBMITTED").sum()), len(expiring(df))
    return [n for n in [pending and (f"{pending} application(s) to verify", "pending_actions", "Pending Verification"),
                        soon and (f"{soon} licence(s) expiring soon", "event_upcoming", "Expiring Licences")] if n]


PAGES = [
    ("Overview", "dashboard", "Business licence verification", overview),
    ("Licence Applications", "folder_open", "All licences; suspend or reinstate them here", applications),
    ("Pending Verification", "pending_actions", "Applications that need your decision, oldest first", only("SUBMITTED", "pend", True)),
    ("Verified Sellers", "verified", "Businesses that are allowed to sell", only("VERIFIED", "ver")),
    ("Rejected Applications", "block", "Applications that were refused, with the reason", only("REJECTED", "rej")),
    ("Expiring Licences", "event_upcoming", "Licences to renew", expiring_page),
    ("Verification History", "history", "Past decisions and seller files", history),
    shared.AI_PAGE,
]
