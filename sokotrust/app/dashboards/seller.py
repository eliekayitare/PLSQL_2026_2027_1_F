"""Seller: products, orders, complaints, Trust Score, licence and sales figures."""
import datetime as dt
from functools import wraps

import pandas as pd
import streamlit as st

import charts
import ui
from dashboards import shared
from dashboards.shared import me
from db import act, cached


def my_shop():
    """This user's seller profile, or None before the business is registered."""
    df = cached("SELECT * FROM v_seller_directory WHERE user_id = :1", [me()])
    return None if df.empty else df.iloc[0]


def needs_shop(render):
    """Show the business registration form until the user has a seller profile."""
    @wraps(render)
    def page():
        shop = my_shop()
        if shop is None:
            register_business()
        else:
            render(shop)
    return page


def register_business():
    ui.banner("info", "Register your business first", "You need your 9-digit RDB registration number.")
    with st.form("seller_reg"):
        name = st.text_input("Business name", max_chars=150)
        rdb = st.text_input("RDB registration number (9 digits)", max_chars=9)
        d = shared.districts()
        dist = st.selectbox("District", d.district_id.tolist(), format_func=d.set_index("district_id").district_name.get)
        if st.form_submit_button("Register business", type="primary"):
            if not name.strip():
                st.error("Please enter the business name.")
            else:
                act("func", "SELLER_PKG.REGISTER_SELLER", me(), name, rdb.strip(), int(dist),
                    success="Business registered. Next, submit your licence for verification.")


def selling_notice(shop):
    """Explain why selling is blocked. Oracle enforces it (Rule 1); this only tells the seller."""
    if shop.can_sell == "Y":
        return
    lic = shop.latest_licence_status
    if shop.seller_status == "SUSPENDED":
        text, tone = "A Compliance Officer must lift the suspension.", "bad"
    elif ui.missing(lic):
        text, tone = "Submit your business licence on the Licence Status page so RDB can verify it.", "warn"
    else:
        text, tone = {
            "SUBMITTED": ("RDB is still checking your licence. You can sell as soon as it is verified.", "warn"),
            "REJECTED": ("RDB rejected your licence. Read the reason on the Licence Status page and submit a new one.", "bad"),
            "SUSPENDED": ("RDB suspended your licence. Contact RDB to have it reinstated.", "bad"),
            "EXPIRED": ("Your licence has expired. Submit your renewed licence on the Licence Status page.", "bad"),
        }.get(lic, ("Your account or licence is not valid for selling.", "bad"))
    reason = "" if ui.missing(shop.status_reason) else f" Status reason: {shop.status_reason}."
    ui.banner(tone, "You cannot sell at the moment", f"{text}{reason} Your products are hidden and new sales are refused.")


# --------------------------------------------------------------------- data
def products(sid):
    return cached("SELECT product_id, product_name, category_name, unit_price_rwf, stock_qty, is_visible, hidden_reason, created_at "
                  "FROM v_seller_products WHERE seller_id = :1 ORDER BY product_id DESC", [int(sid)])


def lines(sid):
    """Order lines of this seller only (an imported order can also contain other sellers' products)."""
    return cached("SELECT order_id, product_id, product_name, quantity, line_total_rwf FROM v_order_items_detail WHERE seller_id = :1",
                  [int(sid)])


def orders(sid):
    df = cached("SELECT order_id, order_status, customer_name, purchase_ts, estimated_delivery_date, delivered_ts, order_total_rwf, "
                "paid_rwf, is_late, late_days, refund_status FROM v_order_details WHERE order_id IN "
                "(SELECT order_id FROM v_order_items_detail WHERE seller_id = :1) ORDER BY order_id DESC", [int(sid)])
    it = lines(sid)
    names = (it.quantity.astype(str) + " x " + it.product_name).groupby(it.order_id).agg(", ".join)
    df["products"] = df.order_id.map(names)
    df["sales_rwf"] = df.order_id.map(it.groupby("order_id").line_total_rwf.sum())
    df["payment_status"] = [shared.payment_status(o) for o in df.itertuples()]
    return df


def complaints(sid):
    df = cached("SELECT complaint_id, order_id, complaint_status, filed_at, ack_deadline, response_deadline, hours_left_to_ack, "
                "days_left_to_respond, ack_missed, response_missed, complaint_text, response_text FROM v_complaint_status "
                "WHERE seller_id = :1 ORDER BY complaint_id DESC", [int(sid)])
    if not df.empty:
        df.insert(3, "deadline", shared.deadline_state(df))
    return df


def refunds(sid):
    return cached("SELECT refund_id, order_id, amount_rwf, refund_status, requested_at, late_days FROM v_refunds "
                  "WHERE seller_id = :1 ORDER BY refund_id DESC", [int(sid)])


def sales(df):
    return df[df.order_status != "CANCELLED"]


def monthly(df):
    """Orders and sales per month, without cancelled orders."""
    df = sales(df)
    return df.assign(month_start=df.purchase_ts.dt.to_period("M").dt.to_timestamp()).groupby("month_start", as_index=False).agg(
        orders=("order_id", "nunique"), sales_rwf=("sales_rwf", "sum"))


def sales_charts(df, key):
    m = monthly(df) if not df.empty else pd.DataFrame()
    if not m.empty:
        m = ui.year_filter(m, "month_start", key)
    c1, c2 = st.columns(2)
    with c1:
        charts.monthly_bar(m, "month_start", "sales_rwf", "Sales per month (RWF)")
    with c2:
        charts.monthly_bar(m, "month_start", "orders", "Orders per month")


# --------------------------------------------------------------------- pages
@needs_shop
def overview(shop):
    selling_notice(shop)
    o, p, c = orders(shop.seller_id), products(shop.seller_id), complaints(shop.seller_id)
    waiting = c[c.complaint_status.isin(["OPEN", "ACKNOWLEDGED"])]
    late = int((waiting.deadline == "OVERDUE").sum()) if len(waiting) else 0
    pending = int(o.order_status.isin(["CREATED", "APPROVED", "SHIPPED"]).sum())
    ui.stats([("Total sales", ui.rwf(sales(o).sales_rwf.sum()), "payments", "Without cancelled orders"), ("Total orders", len(o), "receipt_long"),
              ("Pending orders", pending, "hourglass_top", "Not delivered yet", "warn" if pending else ""),
              ("Completed orders", int((o.order_status == "DELIVERED").sum()), "task_alt"),
              ("Products", len(p), "inventory_2", f"{int((p.is_visible == 'Y').sum()):,} visible in the shop"),
              ("Open complaints", len(waiting), "feedback", f"{late} overdue" if late else "None overdue", "bad" if late else "")])
    a, b = st.columns([1.6, 1], gap="medium")
    with a, ui.card("score"):
        ui.section("Trust Score", "How well your shop treats its customers")
        shared.trust_panel(shop.seller_id)
    with b, ui.card("licence"):
        ui.section("RDB licence", "Permission to sell")
        ui.facts([("Licence", (ui.pill(shop.latest_licence_status),)), ("Shop status", (ui.pill(shop.seller_status),)),
                  ("Valid until", ui.day(shop.licence_expiry)), ("Can sell", "Yes" if shop.can_sell == "Y" else "No")])
        st.button("Open Licence Status", on_click=ui.go, args=["Licence Status"])
    ui.section("Sales")
    sales_charts(o, "ov_year")
    ui.section("Latest orders")
    ui.table(o.head(5)[["order_id", "customer_name", "products", "sales_rwf", "purchase_ts", "payment_status", "order_status"]],
             empty_text="No orders yet")


@needs_shop
def my_products(shop):
    selling_notice(shop)
    df = products(shop.seller_id)
    if df.empty:
        ui.empty("You have no products yet", "Add your first product to start selling.", "inventory_2")
        st.button("Add a product", type="primary", on_click=ui.go, args=["Add Product"])
        return
    c1, c2 = st.columns([2, 1])
    text = c1.text_input("Search your products", icon=":material/search:")
    show = c2.selectbox("Show", ["All products", "Visible", "Hidden", "Out of stock"])
    df = ui.search(df, text, "product_name", "category_name")
    df = {"Visible": df[df.is_visible == "Y"], "Hidden": df[df.is_visible == "N"], "Out of stock": df[df.stock_qty == 0]}.get(show, df)
    ui.table(df.assign(product_status=df.is_visible.map({"Y": "VISIBLE", "N": "HIDDEN"})).drop(columns="is_visible"),
             empty_text="No products match")
    if df.empty:
        return
    ui.section("Edit a product", "Change the price, the quantity, or hide the product from the shop")
    pid = ui.pick("Product", df, "product_id", "product_name")
    p = df[df.product_id == pid].iloc[0]
    with st.form(f"edit_{pid}"):
        c1, c2, c3 = st.columns(3)
        price = c1.number_input("Price (RWF)", min_value=1, value=int(p.unit_price_rwf), step=500)
        stock = c2.number_input("Quantity in stock", min_value=0, value=int(p.stock_qty))
        vis = c3.selectbox("In the shop", ["Y", "N"], index=0 if p.is_visible == "Y" else 1, format_func={"Y": "Visible", "N": "Hidden"}.get)
        if st.form_submit_button("Save changes", type="primary"):
            act("proc", "ORDER_PKG.UPDATE_PRODUCT", me(), int(pid), int(price), int(stock), vis, success="Product saved.")
    st.caption("Products cannot be deleted, because past orders refer to them. Hide a product to stop selling it.")


@needs_shop
def add_product(shop):
    selling_notice(shop)
    known = cached("SELECT DISTINCT category_name FROM v_seller_products ORDER BY category_name").category_name.tolist()
    with st.form("add_prod"):
        name = st.text_input("Product name", max_chars=150)
        cat = st.selectbox("Category", known, index=None, format_func=ui.category, accept_new_options=True,
                           placeholder="Choose a category or type a new one")
        c1, c2 = st.columns(2)
        price = c1.number_input("Price (RWF)", min_value=1, value=None, step=500, placeholder="For example 10000")
        stock = c2.number_input("Quantity in stock", min_value=0, value=1)
        if st.form_submit_button("Add product", type="primary", icon=":material/add:"):
            if not (name.strip() and cat and price):
                st.error("Please fill in the name, category and price.")
            else:      # the form stays usable without a licence on purpose: Oracle refuses and explains (Rule 1)
                act("func", "ORDER_PKG.ADD_PRODUCT", me(), name, cat.strip().lower().replace(" ", "_"), int(price), int(stock),
                    success="Product {value} added to the shop.")


@needs_shop
def orders_page(shop):
    o, r = orders(shop.seller_id), refunds(shop.seller_id)
    waiting = int(r.refund_status.isin(["REQUESTED", "APPROVED"]).sum())
    t1, t2 = st.tabs(["Orders", f"Refund requests ({waiting})"])
    with t1:
        c1, c2 = st.columns([2, 1])
        text = c1.text_input("Search order number, customer or product", icon=":material/search:")
        status = c2.multiselect("Delivery status", ["CREATED", "APPROVED", "SHIPPED", "DELIVERED", "CANCELLED"], format_func=ui.words,
                                placeholder="All")
        df = ui.search(o, text, "order_id", "customer_name", "products")
        if status:
            df = df[df.order_status.isin(status)]
        ui.table(df[["order_id", "customer_name", "products", "order_total_rwf", "purchase_ts", "payment_status", "order_status",
                     "estimated_delivery_date", "is_late", "refund_status"]], empty_text="No orders to show")
        if not df.empty:
            oid = ui.pick("Choose an order", df, "order_id", "order_status", "customer_name")
            order = df[df.order_id == oid].iloc[0]
            with ui.card("order"):
                ui.steps(order.order_status)
                ui.facts([("Customer", order.customer_name), ("Products", order.products), ("Total", ui.rwf(order.order_total_rwf)),
                          ("Payment", (ui.pill(order.payment_status),)), ("Deliver by", ui.day(order.estimated_delivery_date))])
                if order.order_status == "CREATED":
                    if order.payment_status == "NOT_PAID":
                        st.caption("The customer has not paid yet. Oracle only accepts approval after full payment (Rule 6).")
                    if st.button("Approve order", type="primary"):
                        act("proc", "ORDER_PKG.APPROVE_ORDER", me(), int(oid), success="Order approved. Ship it to the customer.")
                elif order.order_status == "APPROVED" and st.button("Mark as shipped", type="primary"):
                    act("proc", "ORDER_PKG.SHIP_ORDER", me(), int(oid), success="Order marked as shipped.")
                elif order.order_status == "SHIPPED" and st.button("Mark as delivered", type="primary"):
                    act("proc", "ORDER_PKG.DELIVER_ORDER", me(), int(oid), success="Order marked as delivered.")
                if order.order_status in ("CREATED", "APPROVED") and st.button("Cancel order"):
                    ui.confirm(f"Cancel order {oid}? This cannot be undone.", "Cancel the order",
                               lambda _: act("proc", "ORDER_PKG.CANCEL_ORDER", me(), int(oid), success="Order cancelled."))
    with t2:
        ui.table(r, empty_text="No refund requests")
        if not r.empty:
            rid = ui.pick("Choose a refund", r, "refund_id", "refund_status")
            state = r[r.refund_id == rid].refund_status.iloc[0]
            if state == "REQUESTED":
                c1, c2 = st.columns(2)
                if c1.button("Approve refund", type="primary", width="stretch"):
                    act("proc", "PAYMENT_PKG.DECIDE_REFUND", me(), int(rid), "APPROVED", success="Refund approved. Now pay it.")
                if c2.button("Reject refund", width="stretch"):
                    ui.confirm("Reject this refund? Rejecting a refund the customer is entitled to is recorded as a violation.",
                               "Reject the refund", lambda _: act("proc", "PAYMENT_PKG.DECIDE_REFUND", me(), int(rid), "REJECTED",
                                                                  success="Refund rejected."))
            elif state == "APPROVED" and st.button("Record refund as paid", type="primary"):
                act("proc", "PAYMENT_PKG.PAY_REFUND", me(), int(rid), success="Refund recorded as paid.")


@needs_shop
def complaints_page(shop):
    df = complaints(shop.seller_id)
    if df.empty:
        ui.empty("No complaints", "Your customers have not reported any problems.", "sentiment_satisfied")
        return
    late = df[df.deadline == "OVERDUE"]
    if not late.empty:
        ui.banner("bad", f"{len(late)} complaint(s) are overdue", "Answer them first. Missed deadlines lower your Trust Score.")
    status = st.multiselect("Status", ["OPEN", "ACKNOWLEDGED", "RESPONDED", "CLOSED"], format_func=ui.words, placeholder="All")
    if status:
        df = df[df.complaint_status.isin(status)]
    df = df.sort_values("deadline", key=lambda s: s != "OVERDUE", kind="stable")
    ui.table(df[["complaint_id", "order_id", "complaint_status", "deadline", "filed_at", "hours_left_to_ack", "days_left_to_respond",
                 "complaint_text"]], empty_text="No complaints with this status")
    if df.empty:
        return
    cid = ui.pick("Choose a complaint", df, "complaint_id", "complaint_status", "deadline")
    c = df[df.complaint_id == cid].iloc[0]
    with ui.card("complaint"):
        ui.facts([("Status", (ui.pill(c.complaint_status),)), ("Deadline", (ui.pill(c.deadline),)), ("Order", int(c.order_id)),
                  ("Acknowledge by", ui.day(c.ack_deadline)), ("Respond by", ui.day(c.response_deadline))])
        st.markdown("**What the customer wrote**")
        st.text(c.complaint_text)
        if c.complaint_status == "OPEN":
            st.caption("Step 1 of 2: acknowledge that you received the complaint. After that you can write your response.")
            if st.button("Acknowledge complaint", type="primary"):
                act("proc", "COMPLAINT_PKG.ACKNOWLEDGE", me(), int(cid), success="Complaint acknowledged. Now write your response.")
        elif c.complaint_status == "ACKNOWLEDGED":
            with st.form("respond"):
                txt = st.text_area("Step 2 of 2: your formal response", max_chars=1000)
                if st.form_submit_button("Send response", type="primary"):
                    if not txt.strip():
                        st.error("Please write your response.")
                    else:
                        act("proc", "COMPLAINT_PKG.RESPOND", me(), int(cid), txt, success="Response sent to the customer.")
        else:
            st.markdown("**Your response**")
            st.text(c.response_text)


@needs_shop
def trust_page(shop):
    with ui.card("score"):
        shared.trust_panel(shop.seller_id)
    ui.banner("info", "The Trust Score is not your licence", "A verified licence lets you sell. The Trust Score shows customers how reliable you are.")
    shared.trust_history(shop.seller_id)
    ui.section("Violations")
    ui.table(cached("SELECT violation_id, violation_type, severity, violation_date, violation_status, description FROM v_violation_list "
                    "WHERE seller_id = :1 ORDER BY violation_id DESC", [int(shop.seller_id)]), empty_text="No violations")
    ui.section("Compliance alerts")
    ui.table(cached("SELECT alert_id, alert_type, severity, alert_status, raised_at, message FROM v_alert_queue "
                    "WHERE seller_id = :1 ORDER BY alert_id DESC", [int(shop.seller_id)]), empty_text="No alerts")


@needs_shop
def licence_page(shop):
    selling_notice(shop)
    if shop.can_sell == "Y":
        ui.banner("good", "Your licence is verified", f"You can sell on SokoTrust. Valid until {ui.day(shop.licence_expiry)}.")
    df = cached("SELECT licence_id, licence_number, issue_date, expiry_date, licence_status, submitted_at, decision_at, decision_note "
                "FROM v_licence_applications WHERE seller_id = :1 ORDER BY licence_id DESC", [int(shop.seller_id)])
    ui.section("Your licences")
    ui.table(df, empty_text="You have not submitted a licence yet")
    if df.licence_status.isin(["SUBMITTED", "VERIFIED"]).any():
        st.caption("You can submit another licence when the current one has been rejected, suspended or has expired.")
        return
    ui.section("Submit a licence for verification")
    with st.form("licence"):
        c1, c2, c3 = st.columns(3)
        num = c1.text_input("Licence number", max_chars=30)
        issue = c2.date_input("Issue date", dt.date.today() - dt.timedelta(days=30), format="DD/MM/YYYY")
        exp = c3.date_input("Expiry date", dt.date.today() + dt.timedelta(days=365), format="DD/MM/YYYY")
        if st.form_submit_button("Send to RDB", type="primary"):
            if not num.strip():
                st.error("Please enter the licence number.")
            elif exp <= issue:
                st.error("The expiry date must be after the issue date.")
            else:
                act("func", "SELLER_PKG.SUBMIT_LICENCE", me(), num, dt.datetime.combine(issue, dt.time()),
                    dt.datetime.combine(exp, dt.time()), success="Licence sent to RDB for verification.")


@needs_shop
def sales_page(shop):
    o, it = orders(shop.seller_id), lines(shop.seller_id)
    if o.empty:
        ui.empty("No sales yet", "Charts appear after your first order.", "bar_chart")
        return
    sold = sales(o)
    done = o[o.order_status == "DELIVERED"]
    ui.stats([("Total sales", ui.rwf(sold.sales_rwf.sum()), "payments"),
              ("Average order", ui.rwf(sold.sales_rwf.mean() if len(sold) else 0), "shopping_cart"),
              ("Delivered on time", f"{100 * (done.is_late == 'N').mean():.0f}%" if len(done) else "-", "local_shipping",
               f"{len(done):,} delivered orders")])
    sales_charts(o, "sales_year")
    c1, c2 = st.columns(2)
    with c1:
        top = it[it.order_id.isin(sold.order_id)].groupby("product_name", as_index=False).agg(sales_rwf=("line_total_rwf", "sum"))
        charts.bar(top.nlargest(8, "sales_rwf"), "product_name", "sales_rwf", "Best-selling products (RWF)", horizontal=True)
    with c2:
        delivery = done.is_late.map({"N": "On time", "Y": "Late"}).value_counts().rename_axis("delivery").reset_index(name="orders")
        charts.donut(delivery, "delivery", "orders", "Delivery performance")
    c = complaints(shop.seller_id)
    if not c.empty:
        m = c.assign(month_start=c.filed_at.dt.to_period("M").dt.to_timestamp()).groupby("month_start", as_index=False).agg(
            complaints=("complaint_id", "count"))
        charts.monthly_bar(m, "month_start", "complaints", "Complaints per month")


@needs_shop
def profile(shop):
    with ui.card("shop"):
        ui.section("Business")
        ui.facts([("Business name", shop.business_name), ("RDB registration", shop.rdb_reg_number), ("District", shop.district_name),
                  ("Province", shop.province), ("Shop status", (ui.pill(shop.seller_status),))])
    ui.section("Your account")
    shared.profile_card()


def notifications():
    shop = my_shop()
    if shop is None:
        return [("Register your business", "store", "Overview")]
    o, c, r = orders(shop.seller_id), complaints(shop.seller_id), refunds(shop.seller_id)
    ready = int(((o.order_status == "CREATED") & (o.payment_status == "PAID")).sum())
    ship = int((o.order_status == "APPROVED").sum())
    late = int((c.deadline == "OVERDUE").sum()) if len(c) else 0
    waiting = int(c.complaint_status.isin(["OPEN", "ACKNOWLEDGED"]).sum())
    back = int((r.refund_status == "REQUESTED").sum())
    return [n for n in [
        shop.can_sell != "Y" and ("You cannot sell at the moment", "gpp_bad", "Licence Status"),
        late and (f"{late} overdue complaint(s)", "warning", "Complaints"),
        waiting > late and (f"{waiting - late} complaint(s) to answer", "feedback", "Complaints"),
        ready and (f"{ready} paid order(s) to approve", "receipt_long", "Orders"),
        ship and (f"{ship} order(s) to ship", "local_shipping", "Orders"),
        back and (f"{back} refund request(s)", "currency_exchange", "Orders")] if n]


PAGES = [
    ("Overview", "dashboard", "Your shop at a glance", overview),
    ("My Products", "inventory_2", "Prices, quantities and visibility", my_products),
    ("Add Product", "add_box", "Put a new product in the shop", add_product),
    ("Orders", "receipt_long", "Approve, ship and refund orders", orders_page),
    ("Complaints", "feedback", "Acknowledge within 72 hours, respond within 15 days", complaints_page),
    ("Trust Score", "speed", "What customers see, and how to improve it", trust_page),
    ("Licence Status", "badge", "Your RDB business licence", licence_page),
    ("Sales Analytics", "monitoring", "Sales, products and delivery performance", sales_page),
    ("My Profile", "person", "Your business and account", profile),
    shared.AI_PAGE,
]
