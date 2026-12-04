import streamlit as st
import db
import pages_common as common


def _pick_station(df, label):
    options = (df["STATION_ID"] + " - " + df["STATION_NAME"]).tolist()
    pick = st.selectbox(label, options)
    return pick.split(" - ")[0] if pick else None


def stations_page(user_id):
    st.header("Stations")
    st.caption("Browse the monitoring stations. Search by city, then follow a station to receive "
               "its alerts. 'Latest PM2.5' is its most recent daily reading.")
    df = db.read_cursor("stations", [user_id])
    city = st.text_input("Search by city (leave blank for all)")
    view = df
    if city:
        view = df[df["CITY"].str.contains(city, case=False, na=False)]
    st.dataframe(view, use_container_width=True)
    if len(view) == 0:
        return
    station_id = _pick_station(view, "Pick a station to follow or unfollow")
    col1, col2 = st.columns(2)
    with col1:
        if st.button("Follow"):
            common.run_action("pkg_subscription.subscribe", [user_id, station_id],
                              "You now follow this station.")
    with col2:
        if st.button("Unfollow"):
            common.run_action("pkg_subscription.unsubscribe", [user_id, station_id],
                              "You no longer follow this station.")


def my_alerts_page(user_id):
    st.header("My alerts")
    st.caption("Notifications are the simulated messages you received when a station you follow "
               "went above the limit. Forecast warnings are stations you follow that are "
               "predicted to go above the limit in the next 7 days.")
    st.subheader("Notifications")
    st.dataframe(db.read_cursor("my_notifications", [user_id]), use_container_width=True)
    st.subheader("Forecast warnings")
    st.dataframe(db.read_cursor("my_forecast_warnings", [user_id]), use_container_width=True)


def station_history_page(user_id):
    st.header("Station history")
    st.caption("Pick a station to see its past daily readings and how its PM2.5 changed over time.")
    stations = db.read_cursor("stations", [user_id])
    station_id = _pick_station(stations, "Pick a station")
    if station_id is None:
        return
    rows = db.read_cursor("station_readings", [user_id, station_id, 200])
    st.dataframe(rows, use_container_width=True)
    if len(rows) > 0:
        st.caption("PM2.5 over time for this station. Hover to see each day's value.")
        chart = rows[["READING_DATE", "PM25"]].dropna().set_index("READING_DATE").sort_index()
        st.line_chart(chart)