"""The resident pages: follow stations, see alerts, and view a station's history.

A resident is an ordinary member of the public. These pages are read-friendly (status
cards, coloured alerts, a trend chart) and only expose the actions a resident may take.
"""
import re
import streamlit as st
import db
import pages_common as common


# dropdown of stations that returns the picked station_id (marks ones with no readings).
def _pick_station(df, label):
    nodata = df["LAST_READING_DATE"].isna()
    options = [sid + " - " + name + ("  [no readings]" if nd else "")
               for sid, name, nd in zip(df["STATION_ID"], df["STATION_NAME"], nodata)]
    pick = st.selectbox(label, options)
    return pick.split(" - ")[0] if pick else None


# home page: status cards for followed stations, plus a search-and-follow table.
def stations_page(user_id):
    st.header(":material/home: My air quality")
    df = db.read_cursor("stations", [user_id])

    followed = df[df["FOLLOWING"] == "Y"]
    st.subheader("Stations you follow")
    if len(followed) == 0:
        st.info("You are not following any station yet. Find one below and tap Follow to see "
                "its air quality here. You can follow up to 5.")
    else:
        rows = list(followed.iterrows())
        per_row = 3
        for start in range(0, len(rows), per_row):
            cols = st.columns(per_row)
            for col, (_, r) in zip(cols, rows[start:start + per_row]):
                with col:
                    common.status_card(r["STATION_NAME"],
                                       str(r["CITY"]) + ", " + str(r["STATE"]),
                                       r["LATEST_PM25"])

    st.divider()
    st.subheader("Find a station to follow")
    st.caption("Search by city, pick a station, then Follow it.")
    city = st.text_input("Search by city (leave blank for all)")
    view = df if not city else df[df["CITY"].str.contains(city, case=False, na=False)]
    show = view[["STATION_ID", "STATION_NAME", "CITY", "STATE", "STATUS", "LATEST_PM25", "FOLLOWING"]]
    st.dataframe(show, use_container_width=True, hide_index=True)
    if len(view) == 0:
        return
    station_id = _pick_station(view, "Pick a station to follow or unfollow")
    c1, c2 = st.columns(2)
    with c1:
        if st.button("Follow", icon=":material/add:", use_container_width=True):
            if common.run_action("pkg_subscription.subscribe", [user_id, station_id],
                                  "You now follow this station."):
                st.rerun()
    with c2:
        if st.button("Unfollow", icon=":material/remove:", use_container_width=True):
            if common.run_action("pkg_subscription.unsubscribe", [user_id, station_id],
                                  "You no longer follow this station."):
                st.rerun()


# alerts and forecast warnings for the stations this resident follows.
def my_alerts_page(user_id):
    st.header(":material/notifications: My alerts")
    st.caption("Alerts and warnings for the stations you follow.")

    notifs = db.read_cursor("my_notifications", [user_id])
    warns = db.read_cursor("my_forecast_warnings", [user_id])

    st.subheader("Notifications")
    if len(notifs) == 0:
        st.success("No alerts right now. The air at the stations you follow is within the limit.")
    else:
        for _, r in notifs.iterrows():
            msg = str(r["MESSAGE"])
            m = re.search(r"reached\s+([0-9]+(?:\.[0-9]+)?)", msg)
            pm = float(m.group(1)) if m else None
            common.alert_line(str(r["STATION_NAME"]),
                              msg + "  &middot;  " + str(r["CREATED_AT"]), pm)

    st.subheader("Forecast warnings (next 7 days)")
    if len(warns) == 0:
        st.info("No stations you follow are forecast above the limit in the next 7 days.")
    else:
        for _, r in warns.iterrows():
            pm = float(r["PREDICTED_PM25"])
            body = ("Forecast to reach " + str(round(pm)) + " ug/m3 on " +
                    str(r["FORECAST_DATE"]) + " (limit " + str(int(r["LIMIT_VALUE"])) + ").")
            common.alert_line(str(r["STATION_NAME"]), body, pm)


# one station's recent readings: a status card, an aqi donut, and the pm2.5 trend.
def station_history_page(user_id):
    st.header(":material/show_chart: Station history")
    stations = db.read_cursor("stations", [user_id])
    station_id = _pick_station(stations, "Pick a station")
    if station_id is None:
        return
    info = stations[stations["STATION_ID"] == station_id].iloc[0]
    rows = db.read_cursor("station_readings", [user_id, station_id, 200])

    c1, c2 = st.columns([1, 1])
    with c1:
        common.status_card(info["STATION_NAME"],
                           str(info["CITY"]) + ", " + str(info["STATE"]),
                           info["LATEST_PM25"])
    with c2:
        common.aqi_donut(rows, "Air quality mix (recent readings)")

    if len(rows) > 0:
        st.caption("PM2.5 over time. The flat line is the safe limit of 60.")
        chart = rows[["READING_DATE", "PM25"]].dropna().set_index("READING_DATE").sort_index()
        chart["limit"] = common.LIMIT
        st.line_chart(chart)
        with st.expander("See the raw readings"):
            st.dataframe(rows, use_container_width=True, hide_index=True)
    else:
        st.info("No readings recorded for this station yet.")
