import datetime
import streamlit as st
import db
import pages_common as common


def _pick_station(df, label):
    nodata = df["LAST_READING_DATE"].isna()
    options = [sid + " - " + name + ("  [no readings]" if nd else "")
               for sid, name, nd in zip(df["STATION_ID"], df["STATION_NAME"], nodata)]
    pick = st.selectbox(label, options)
    return pick.split(" - ")[0] if pick else None


def add_reading_page(user_id):
    st.header("Add reading")
    st.caption("Record a new daily reading for a station. If PM2.5 is above the limit of 60, the "
               "system opens an alert and notifies followers automatically.")
    stations = db.read_cursor("stations", [user_id])
    station_id = _pick_station(stations, "Station")
    rdate = st.date_input("Date")
    pm25 = st.number_input("PM2.5", min_value=0.0, value=0.0)
    pm10 = st.number_input("PM10", min_value=0.0, value=0.0)
    aqi = st.number_input("AQI", min_value=0, value=0, step=1)
    if st.button("Add reading"):
        when = datetime.datetime.combine(rdate, datetime.time.min)
        common.run_action("pkg_reading.add_reading",
                          [user_id, station_id, when, pm25, pm10, int(aqi)],
                          "Reading added.")


def readings_page(user_id):
    st.header("Readings")
    st.caption("Look at a station's readings. Validate a reading to mark it as checked, or correct "
               "its PM2.5 value. Use the reading id from the table.")
    stations = db.read_cursor("stations", [user_id])
    station_id = _pick_station(stations, "Station")
    if station_id is None:
        return
    rows = db.read_cursor("station_readings", [user_id, station_id, 100])
    if len(rows) == 0:
        st.info("This station has no readings yet. Only about half of the stations have historical "
                "data loaded (the rest are tagged [no readings] in the list above). Pick one of "
                "those, or record a reading from the Add reading page.")
        return
    st.dataframe(rows, use_container_width=True, hide_index=True)
    reading_id = st.number_input("Reading id", min_value=0, value=0, step=1)
    col1, col2 = st.columns(2)
    with col1:
        if st.button("Validate reading"):
            common.run_action("pkg_reading.validate_reading", [user_id, int(reading_id)],
                              "Reading validated.")
    with col2:
        new_pm25 = st.number_input("New PM2.5", min_value=0.0, value=0.0)
        if st.button("Edit PM2.5"):
            common.run_action("pkg_reading.edit_pm25", [user_id, int(reading_id), new_pm25],
                              "PM2.5 updated.")


def alerts_page(user_id):
    st.header("Alerts")
    st.caption("Alerts that are still open. Close one with a short reason once it has been handled. "
               "A station can only have one open alert at a time.")
    st.dataframe(db.read_cursor("open_alerts", [user_id]), use_container_width=True)
    alert_id = st.number_input("Alert id", min_value=0, value=0, step=1)
    reason = st.text_input("Reason to close the alert")
    if st.button("Close alert"):
        common.run_action("pkg_alert.close_alert", [user_id, int(alert_id), reason],
                          "Alert closed.")


def stations_page(user_id):
    st.header("Stations")
    st.caption("Set a station ACTIVE or INACTIVE. 'Flag offline stations' marks any station that "
               "has not reported for more than 7 days as OFFLINE, and shows how many were flagged.")
    st.dataframe(db.read_cursor("stations", [user_id]), use_container_width=True)
    stations = db.read_cursor("stations", [user_id])
    station_id = _pick_station(stations, "Pick a station")
    status = st.selectbox("Status", ["ACTIVE", "INACTIVE"])
    if st.button("Set status"):
        common.run_action("pkg_station.set_status", [user_id, station_id, status],
                          "Status updated.")
    st.subheader("Offline stations")
    if st.button("Flag offline stations"):
        try:
            count = db.call_procedure_out("pkg_station.flag_offline", [user_id])
            st.success(str(count) + " stations marked OFFLINE.")
        except Exception as exc:
            st.error(db.clean_error(exc))


def load_report_page(user_id):
    st.header("Load report")
    st.caption("How the raw data was loaded: how many rows were read, how many were kept, and how "
               "many were rejected with the reason. This shows the data cleaning done in PL/SQL.")
    st.dataframe(db.read_cursor("load_report", [user_id]), use_container_width=True)