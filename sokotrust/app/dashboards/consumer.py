"""Consumer: shopping, cart, orders, complaints.

The cart, wishlist and recently viewed list live in the session (there are no tables for
them). Orders are real: checkout calls ORDER_PKG.CREATE_ORDER and ADD_ITEM.
"""
import streamlit as st

import ui
from dashboards import shared
from dashboards.shared import me
from db import act, cached, finish, scalar, transaction

SORTS = {"Newest first": ("product_id", False), "Price: low to high": ("unit_price_rwf", True),
         "Price: high to low": ("unit_price_rwf", False), "Seller Trust Score": ("current_trust_score", False),
         "Name: A to Z": ("product_name", True)}


def catalogue():
    """Everything on sale. V_PUBLIC_PRODUCTS applies Rule 1, so unlicensed sellers never appear."""
    # photo_no counts every product of a category, also hidden ones, so a product always keeps the same
    # photo and neighbours in the shop get different ones.
    number = cached("SELECT product_id, ROW_NUMBER() OVER (PARTITION BY category_name ORDER BY product_id) photo_no FROM v_seller_products")
    return cached("SELECT * FROM v_public_products ORDER BY product_id DESC").merge(number, on="product_id")


def my_orders():
    return cached("SELECT order_id, order_status, purchase_ts, estimated_delivery_date, delivered_ts, order_total_rwf, "
                  "paid_rwf, is_late, late_days, refund_status, review_count FROM v_order_details "
                  "WHERE customer_user_id = :1 ORDER BY order_id DESC", [me()])


def my_complaints():
    return cached("SELECT complaint_id, order_id, business_name, complaint_status, filed_at, ack_deadline, acknowledged_at, "
                  "response_deadline, responded_at, complaint_text, response_text, ack_missed, response_missed "
                  "FROM v_complaint_status WHERE customer_user_id = :1 ORDER BY complaint_id DESC", [me()])


def cart():
    return st.session_state.setdefault("cart", {})


def wishlist():
    return st.session_state.setdefault("wishlist", [])


# ----------------------------------------------------------- product actions
def add_to_cart(pid, qty=1):
    cart()[pid] = cart().get(pid, 0) + qty
    st.toast("Added to your cart", icon=":material/shopping_cart:")


def toggle_wish(pid):
    if pid in wishlist():
        wishlist().remove(pid)
    else:
        wishlist().insert(0, pid)
        st.toast("Saved to your wishlist", icon=":material/favorite:")


@st.dialog("Product details", width="large")
def details(pid):
    found = catalogue()
    found = found[found.product_id == pid]
    if found.empty:
        ui.empty("This product is no longer available", "The seller may have sold out or lost permission to sell.")
        return
    p = found.iloc[0]
    seen = [x for x in st.session_state.get("seen", []) if x != pid]
    st.session_state.seen = [pid] + seen[:7]
    left, right = st.columns([1, 1.1], gap="medium")
    with left:
        ui.product_html(p, large=True)
        st.caption("Example photo of this type of product. The real item may look different.")
    with right:
        ui.facts([("Availability", f"{int(p.stock_qty):,} in stock"), ("Sold by", p.business_name), ("Ships from", p.district_name),
                  ("Product number", int(p.product_id))])
        qty = st.number_input("Quantity", 1, int(p.stock_qty), 1, key="detail_qty")
        st.write(f"Total: **{ui.rwf(p.unit_price_rwf * qty)}**")
        if st.button("Add to cart", type="primary", icon=":material/add_shopping_cart:", width="stretch", key="detail_add"):
            add_to_cart(pid, int(qty))
            st.rerun()
        saved = pid in wishlist()
        if st.button("Remove from wishlist" if saved else "Save to wishlist", icon=":material/favorite:", width="stretch",
                     key="detail_wish"):
            toggle_wish(pid)
            st.rerun()
    ui.section("About this seller", "Two separate checks: the licence says the business may sell; the Trust Score says how well it behaves.")
    ui.banner("good", "RDB licence verified", "An RDB officer checked this business, so it is allowed to sell on SokoTrust.")
    shared.trust_panel(p.seller_id)


def grid(df, section):
    """Product cards, four per row. section keeps button keys unique when a product appears twice on a page."""
    rows = list(df.itertuples())
    for start in range(0, len(rows), 4):
        for i, (col, p) in enumerate(zip(st.columns(4), rows[start:start + 4])):
            pid = int(p.product_id)
            with col, ui.card(f"{section}_{start + i}"):
                ui.product_html(p)
                st.button("Add to cart", key=f"{section}_add_{pid}", type="primary", icon=":material/add_shopping_cart:",
                          width="stretch", on_click=add_to_cart, args=[pid])
                a, b = st.columns([3, 1])
                if a.button("Details", key=f"{section}_view_{pid}", width="stretch"):
                    details(pid)
                b.button("", key=f"{section}_wish_{pid}", width="stretch", on_click=toggle_wish, args=[pid],
                         icon=":material/heart_check:" if pid in wishlist() else ":material/favorite:",
                         help="Remove from wishlist" if pid in wishlist() else "Save to wishlist")


# --------------------------------------------------------------------- pages
def open_shop(cat=None):
    st.session_state.update(shop_category=cat, shop_search="", page="Shop")


def search_from_home():
    st.session_state.update(shop_search=st.session_state.home_search, shop_category=None, page="Shop")


def home():
    prods = catalogue()
    st.html(f"""<div class="sk-hero"><div><h1>Muraho, shop with confidence</h1>
      <p>{len(prods):,} products from sellers whose business licence was verified by RDB.</p>
      <div class="points"><span>{ui.icon("verified")}Verified sellers only</span><span>{ui.icon("speed")}Public Trust Scores</span>
      <span>{ui.icon("support_agent")}Complaints answered within 15 days</span></div></div>{ui.icon("shopping_basket")}</div>""")
    st.text_input("Search products", key="home_search", on_change=search_from_home, icon=":material/search:",
                  placeholder="Search for baskets, phones, furniture... and press Enter", label_visibility="collapsed")
    if prods.empty:
        ui.empty("No products on sale yet", "Products appear when a seller's licence has been verified.", "storefront")
        return

    ui.section("Popular categories")
    top = prods.category_name.value_counts().head(8)
    for start in (0, 4):
        for col, name in zip(st.columns(4), top.index[start:start + 4]):
            col.button(ui.category(name), key=f"home_cat_{name}", icon=f":material/{ui.category_icon(name)}:", width="stretch",
                       on_click=open_shop, args=[name])

    seen = [p for p in st.session_state.get("seen", []) if (prods.product_id == p).any()][:4]
    if seen:
        ui.section("Recently viewed")
        grid(prods.set_index("product_id", drop=False).loc[seen], "seen")

    bought = cached("SELECT DISTINCT p.category_name FROM v_order_details o JOIN v_order_items_detail i ON i.order_id = o.order_id "
                    "JOIN v_seller_products p ON p.product_id = i.product_id WHERE o.customer_user_id = :1", [me()])
    similar = prods[prods.category_name.isin(bought.category_name)]
    if not similar.empty:
        ui.section("Recommended for you", "From the categories you bought before")
        grid(similar.sort_values("current_trust_score", ascending=False).drop_duplicates("seller_id").head(4), "rec")

    ui.section("Featured", "One product from each of the sellers with the highest Trust Scores")
    grid(prods.sort_values("current_trust_score", ascending=False).drop_duplicates("seller_id").head(4), "feat")

    sold = cached("SELECT product_id, COUNT(*) times_ordered FROM v_order_items_detail GROUP BY product_id "
                  "ORDER BY times_ordered DESC FETCH FIRST 60 ROWS ONLY")
    trend = sold.merge(prods, on="product_id").head(4)
    if not trend.empty:
        ui.section("Trending", "Most ordered products that are on sale now")
        grid(trend, "trend")

    ui.section("New arrivals")
    grid(prods.head(4), "new")
    st.button("See all products", on_click=open_shop, icon=":material/arrow_forward:")

    ui.section("Verified sellers", "Licensed sellers with the highest Trust Scores")
    ui.table(cached("SELECT business_name, district_name, province, current_trust_score, latest_licence_status FROM v_seller_directory "
                    "WHERE seller_status = 'ACTIVE' AND latest_licence_status = 'VERIFIED' "
                    "ORDER BY current_trust_score DESC FETCH FIRST 8 ROWS ONLY"))


def shop():
    prods = catalogue()
    if prods.empty:
        ui.empty("No products on sale yet", "Products appear when a seller's licence has been verified.", "storefront")
        return
    with ui.card("shop_filters"):
        c1, c2, c3 = st.columns([2, 1.3, 1.2])
        text = c1.text_input("Search products or sellers", key="shop_search", icon=":material/search:", placeholder="For example: basket")
        cat = c2.selectbox("Category", [None] + sorted(prods.category_name.unique()), key="shop_category",
                           format_func=lambda c: "All categories" if c is None else ui.category(c))
        sort = c3.selectbox("Sort by", list(SORTS), key="shop_sort")
        c1, c2, c3 = st.columns([1, 1, 2])
        low = c1.number_input("Lowest price (RWF)", min_value=0, value=None, step=1000, key="shop_low", placeholder="Any")
        high = c2.number_input("Highest price (RWF)", min_value=0, value=None, step=1000, key="shop_high", placeholder="Any")
        score = c3.slider("Seller Trust Score at least", 0, 100, 0, 5, key="shop_score")
    df = ui.search(prods, text, "product_name", "business_name")
    if cat:
        df = df[df.category_name == cat]
    if low:
        df = df[df.unit_price_rwf >= low]
    if high:
        df = df[df.unit_price_rwf <= high]
    df = df[df.current_trust_score >= score]
    col, asc = SORTS[sort]
    df = df.sort_values(col, ascending=asc, kind="stable")
    chosen = (text, cat, sort, low, high, score)
    if st.session_state.get("shop_chosen") != chosen:       # new filters: start again at the first products
        st.session_state.update(shop_chosen=chosen, shop_count=12)
    st.caption(f"{len(df):,} products. Photos are examples of each type of product.")
    if df.empty:
        ui.empty("No products match your filters", "Try a shorter search or a wider price range.", "search_off")
        return
    grid(df.head(st.session_state.shop_count), "shop")
    if len(df) > st.session_state.shop_count and st.button("Show more products", icon=":material/expand_more:", width="stretch"):
        st.session_state.shop_count += 12
        st.rerun()


def categories():
    counts = catalogue().category_name.value_counts()
    text = st.text_input("Find a category", icon=":material/search:")
    names = [n for n in counts.index if text.strip().lower() in ui.category(n).lower()]
    if not names:
        ui.empty("No category with that name", ic="search_off")
    for start in range(0, len(names), 4):
        for col, name in zip(st.columns(4), names[start:start + 4]):
            col.button(f"{ui.category(name)} ({counts[name]:,})", key=f"cat_{name}", width="stretch",
                       icon=f":material/{ui.category_icon(name)}:", on_click=open_shop, args=[name])


def wish_page():
    prods = catalogue().set_index("product_id", drop=False)
    items = [p for p in wishlist() if p in prods.index]
    if not items:
        ui.empty("Your wishlist is empty", "Press the heart on a product to save it here.", "favorite")
        st.button("Browse products", type="primary", on_click=open_shop)
        return
    st.caption("Your wishlist is kept until you log out or close this page.")
    grid(prods.loc[items], "wish")


# ------------------------------------------------------------ cart, checkout
def set_qty(pid):
    cart()[pid] = st.session_state[f"qty_{pid}"]


def remove(pid):
    cart().pop(pid, None)


def checkout(lines):
    """One order per seller, all in one transaction, so each seller approves and ships only their own order."""
    def work(cur):
        orders = []
        for _, group in lines.groupby("seller_id"):
            order = cur.callfunc("ORDER_PKG.CREATE_ORDER", int, [me()])
            for line in group.itertuples():
                cur.callproc("ORDER_PKG.ADD_ITEM", [me(), order, int(line.product_id), int(line.qty)])
            orders.append(order)
        return orders
    ok, value = transaction(work)
    if ok:
        st.session_state.update(cart={}, page="My Orders", pick_my_order=value[0])
        value = ", ".join(str(v) for v in value)
    finish(ok, value, "Order {value} placed. Pay below so the seller can approve it.")


def cart_page():
    if not cart():
        ui.empty("Your cart is empty", "Add products from the shop to order them together.", "shopping_cart")
        st.button("Browse products", type="primary", on_click=open_shop)
        return
    prods = catalogue().set_index("product_id", drop=False)
    for pid in [p for p in cart() if p not in prods.index]:
        remove(pid)
        ui.banner("warn", f"Product {pid} was removed from your cart", "It sold out or its seller can no longer sell.")
    if not cart():
        return
    lines = prods.loc[list(cart())].reset_index(drop=True)
    lines["qty"] = [cart()[p] for p in lines.product_id]
    left, right = st.columns([2, 1], gap="medium")
    with left:
        for seller, group in lines.groupby("business_name", sort=False):
            with ui.card(f"cart_{group.seller_id.iloc[0]}"):
                ui.section(str(seller), f"{group.district_name.iloc[0]} · RDB verified")
                for p in group.itertuples():
                    a, b, c, d = st.columns([3.2, 1.4, 1.5, .6], vertical_alignment="center")
                    a.write(f"**{p.product_name}**  \n{ui.rwf(p.unit_price_rwf)} each")
                    b.number_input("Quantity", 1, value=int(p.qty), step=1, key=f"qty_{p.product_id}", on_change=set_qty,
                                   args=[p.product_id], label_visibility="collapsed")
                    c.write(f"**{ui.rwf(p.unit_price_rwf * p.qty)}**")
                    d.button("", key=f"del_{p.product_id}", icon=":material/delete:", help="Remove", on_click=remove, args=[p.product_id])
                    if p.qty > p.stock_qty:
                        st.warning(f"Only {int(p.stock_qty):,} in stock.")
    with right, ui.card("cart_summary"):
        sellers = lines.seller_id.nunique()
        ui.section("Order summary")
        ui.facts([("Items", int(lines.qty.sum())), ("Sellers", sellers), ("Total", ui.rwf((lines.unit_price_rwf * lines.qty).sum()))])
        if sellers > 1:
            st.caption(f"You will get {sellers} orders, one per seller.")
        st.caption(f"Expected delivery: {int(shared.config()['DEFAULT_DELIVERY_DAYS'])} days. You pay with mobile money in the next step.")
        if st.button("Place order", type="primary", width="stretch", disabled=bool((lines.qty > lines.stock_qty).any())):
            checkout(lines)


# -------------------------------------------------------------------- orders
def orders_page():
    orders = my_orders()
    if orders.empty:
        ui.empty("You have no orders yet", "When you place an order, you can pay for it and follow it here.", "shopping_bag")
        st.button("Browse products", type="primary", on_click=open_shop)
        return
    active = orders.order_status.isin(["CREATED", "APPROVED", "SHIPPED"])
    ui.stats([("All orders", len(orders), "shopping_bag"), ("In progress", int(active.sum()), "local_shipping"),
              ("Waiting for payment", int(((orders.order_status == "CREATED") & (orders.paid_rwf < orders.order_total_rwf)).sum()), "payments"),
              ("Delivered", int((orders.order_status == "DELIVERED").sum()), "task_alt")])
    ui.table(orders.drop(columns=["review_count"]), height=300)
    oid = ui.pick("Choose an order to see or manage it", orders, "order_id", "order_status", key="my_order")
    o = orders[orders.order_id == oid].iloc[0]
    with ui.card("order"):
        ui.steps(o.order_status)
        due = int(o.order_total_rwf - o.paid_rwf)
        ui.facts([("Total", ui.rwf(o.order_total_rwf)), ("Payment", (ui.pill(shared.payment_status(o)),)),
                  ("Ordered", ui.day(o.purchase_ts)), ("Expected by", ui.day(o.estimated_delivery_date)), ("Delivered", ui.day(o.delivered_ts)),
                  ("Days late", int(o.late_days))])
        ui.table(cached("SELECT product_name, business_name, quantity, unit_price_rwf, line_total_rwf FROM v_order_items_detail "
                        "WHERE order_id = :1 ORDER BY item_seq", [int(oid)]))
    t_pay, t_track, t_review, t_compl, t_ref = st.tabs(["Pay", "Delivery", "Review", "Complaint", "Refund"])
    with t_pay:
        if o.order_status == "CREATED" and due > 0:
            ui.banner("info", "Pay on your phone first, then record it here",
                      "SokoTrust records the payment. It is not connected to MTN or Airtel, so it cannot take the money itself.")
            with st.form("pay"):
                method = st.radio("Payment method", ["MTN_MOMO", "AIRTEL_MONEY"], horizontal=True,
                                  format_func={"MTN_MOMO": "MTN Mobile Money", "AIRTEL_MONEY": "Airtel Money"}.get)
                amount = st.number_input("Amount (RWF)", min_value=0, value=due, step=100, help="Must equal the order total (Rule 6)")
                ref = st.text_input("Transaction reference", help="From the confirmation SMS")
                if st.form_submit_button("Record payment", type="primary"):
                    if not ref.strip():
                        st.error("Please enter the transaction reference from the SMS.")
                    else:
                        act("func", "PAYMENT_PKG.MAKE_PAYMENT", me(), int(oid), method, int(amount), ref.strip(),
                            success="Payment {value} recorded. The seller can now approve your order.")
        else:
            ui.empty("Nothing to pay", "This order is already paid or no longer open.", "check_circle")
    with t_track:
        if o.order_status in ("DELIVERED", "CANCELLED"):
            ui.empty(f"This order is {ui.words(o.order_status).lower()}", ic="local_shipping")
        c1, c2 = st.columns(2)
        if o.order_status == "SHIPPED" and c1.button("I received this order", type="primary", width="stretch"):
            act("proc", "ORDER_PKG.DELIVER_ORDER", me(), int(oid), success="Delivery confirmed. You can now review the order.")
        if o.order_status in ("CREATED", "APPROVED") and c1.button("Cancel this order", width="stretch"):
            paid = " You have paid for it, and cancelling does not refund the payment automatically." if o.paid_rwf > 0 else ""
            ui.confirm(f"Cancel order {oid}? This cannot be undone.{paid}", "Cancel the order",
                       lambda _: act("proc", "ORDER_PKG.CANCEL_ORDER", me(), int(oid), success="Order cancelled."))
        if o.order_status in ("CREATED", "APPROVED"):
            st.caption("You can confirm delivery after the seller has shipped the order.")
    with t_review:
        st.caption("You can review an order once, after it has been delivered (Rule 4).")
        with st.form("review"):
            score = st.slider("Stars", 1, 5, 5)
            heading = st.text_input("Title", max_chars=100)
            text = st.text_area("Your review", max_chars=1000)
            if st.form_submit_button("Submit review", type="primary"):
                act("func", "REVIEW_PKG.SUBMIT_REVIEW", me(), int(oid), int(score), heading or None, text or None,
                    success="Thank you. Your review was saved.")
    with t_compl:
        st.caption("The seller must acknowledge your complaint within 72 hours and respond within 15 days.")
        with st.form("complaint"):
            text = st.text_area("What went wrong?", max_chars=1000)
            if st.form_submit_button("Send complaint", type="primary"):
                if not text.strip():
                    st.error("Please describe the problem.")
                else:
                    act("func", "COMPLAINT_PKG.FILE_COMPLAINT", me(), int(oid), None, text,
                        success="Complaint {value} sent. You can follow it in My Complaints.")
    with t_ref:
        result = scalar("SELECT payment_pkg.refund_eligibility(:1) FROM dual", [int(oid)])
        if result == "ELIGIBLE":
            ui.banner("good", "This order can be refunded", "It was delivered late (Rule 7).")
        else:
            ui.banner("info", "No refund available", str(result))
        if st.button("Request refund", type="primary"):
            act("func", "PAYMENT_PKG.REQUEST_REFUND", me(), int(oid), success="Refund {value} requested. The seller will decide.")


def complaints_page():
    df = my_complaints()
    if df.empty:
        ui.empty("You have no complaints", "If something goes wrong, open the order in My Orders and choose Complaint.", "sentiment_satisfied")
        return
    df.insert(4, "deadline", shared.deadline_state(df))
    ui.table(df[["complaint_id", "order_id", "business_name", "complaint_status", "deadline", "filed_at", "response_deadline"]])
    cid = ui.pick("Choose a complaint", df, "complaint_id", "complaint_status", "business_name")
    c = df[df.complaint_id == cid].iloc[0]
    with ui.card("complaint"):
        ui.facts([("Status", (ui.pill(c.complaint_status),)), ("Filed", ui.day(c.filed_at)), ("Acknowledged", ui.day(c.acknowledged_at)),
                  ("Seller must respond by", ui.day(c.response_deadline)), ("Responded", ui.day(c.responded_at))])
        st.markdown("**Your complaint**")
        st.text(c.complaint_text)
        st.markdown("**Seller's response**")
        st.text("No response yet." if ui.missing(c.response_text) else c.response_text)
        if c.complaint_status == "RESPONDED" and st.button("I am satisfied, close this complaint", type="primary"):
            act("proc", "COMPLAINT_PKG.CLOSE_COMPLAINT", me(), int(cid), success="Complaint closed.")


def profile():
    orders = my_orders()
    ui.stats([("Orders", len(orders), "shopping_bag"),
              ("Total paid", ui.rwf(orders.paid_rwf.sum()), "payments"), ("Complaints", len(my_complaints()), "feedback")])
    shared.profile_card()


def notifications():
    o, c = my_orders(), my_complaints()
    unpaid = int(((o.order_status == "CREATED") & (o.paid_rwf < o.order_total_rwf)).sum())
    shipped, answered = int((o.order_status == "SHIPPED").sum()), int((c.complaint_status == "RESPONDED").sum())
    return [n for n in [
        unpaid and (f"{unpaid} order(s) waiting for payment", "payments", "My Orders"),
        shipped and (f"{shipped} order(s) on the way", "local_shipping", "My Orders"),
        answered and (f"{answered} complaint response(s) to read", "feedback", "My Complaints")] if n]


PAGES = [
    ("Home", "home", "Products from RDB-verified sellers across Rwanda", home),
    ("Shop", "storefront", "Search, filter and compare products", shop),
    ("Categories", "category", "Browse by type of product", categories),
    ("My Cart", "shopping_cart", "Check your items and place your order", cart_page),
    ("My Orders", "shopping_bag", "Pay, follow, review or get help with an order", orders_page),
    ("My Complaints", "feedback", "Follow your complaints and the sellers' responses", complaints_page),
    ("Wishlist", "favorite", "Products you saved", wish_page),
    ("My Profile", "person", "Your account", profile),
    shared.AI_PAGE,
]
