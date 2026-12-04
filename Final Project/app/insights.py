import streamlit as st
import db

LIMIT = 60


def _table(df, label="See the numbers"):
    with st.expander(label):
        st.dataframe(df, use_container_width=True)


def q1():
    st.subheader("Most polluted cities and stations")
    st.caption("Average PM2.5. A taller bar means dirtier air. The safe daily limit is 60.")
    cities = db.query_view(
        "select city, avg_pm25 from owner.v_q1_city_avg "
        "where avg_pm25 is not null order by avg_pm25 desc fetch first 10 rows only")
    st.write("Top 10 cities")
    st.bar_chart(cities.set_index("CITY"), horizontal=True)
    stations = db.query_view(
        "select station_name, avg_pm25 from owner.v_q1_station_avg "
        "where avg_pm25 is not null order by avg_pm25 desc fetch first 10 rows only")
    st.write("Top 10 stations")
    st.bar_chart(stations.set_index("STATION_NAME"), horizontal=True)
    _table(cities, "City numbers")


def q2():
    st.subheader("PM2.5 through the year")
    st.caption("Average PM2.5 by month. Winter months are the worst. The flat line is the limit of 60.")
    df = db.query_view(
        "select year, month, avg_pm25 from owner.v_q2_monthly order by year, month")
    df["period"] = (df["YEAR"].astype(int).astype(str) + "-"
                    + df["MONTH"].astype(int).astype(str).str.zfill(2))
    chart = df.set_index("period")[["AVG_PM25"]].copy()
    chart["limit"] = LIMIT
    st.line_chart(chart)
    _table(df[["period", "AVG_PM25"]])


def q3():
    st.subheader("Days above the limit, by city")
    st.caption("How many station-days went above PM2.5 of 60 in each city. More days means worse air.")
    days = db.query_view(
        "select city, sum(days_over_limit) as days_over from owner.v_q3_days_over_limit "
        "group by city order by days_over desc fetch first 10 rows only")
    st.bar_chart(days.set_index("CITY"), horizontal=True)
    alerts = db.query_view(
        "select city, alerts_created from owner.v_q3_alerts "
        "order by alerts_created desc fetch first 10 rows only")
    if len(alerts) > 0:
        st.write("Alerts created per city")
        st.dataframe(alerts, use_container_width=True)
    else:
        st.info("No alerts created yet. Alerts appear when officers add readings above the limit.")


def q4():
    st.subheader("Yearly trend for the most polluted cities")
    st.caption("Average PM2.5 each year for the top 5 cities. The general trend is downward over time.")
    top5 = db.query_view(
        "select city from owner.v_q1_city_avg where avg_pm25 is not null "
        "order by avg_pm25 desc fetch first 5 rows only")
    cities = list(top5["CITY"])
    df = db.query_view("select city, year, avg_pm25 from owner.v_q4_city_year order by city, year")
    df = df[df["CITY"].isin(cities)]
    pivot = df.pivot(index="YEAR", columns="CITY", values="AVG_PM25")
    pivot["limit"] = LIMIT
    st.line_chart(pivot)
    _table(df)


def q5():
    st.subheader("Stations with the most missing PM2.5")
    st.caption("Share of readings where PM2.5 was not recorded. Higher means less reliable data.")
    df = db.query_view(
        "select station_name, pct_missing_pm25 from owner.v_q5_data_quality "
        "where readings > 0 order by pct_missing_pm25 desc fetch first 10 rows only")
    st.bar_chart(df.set_index("STATION_NAME"), horizontal=True)
    _table(df)


def q6():
    st.subheader("7 day PM2.5 forecast")
    st.caption("Predicted PM2.5 for the next 7 days. The flat line is the limit of 60. Pick a station below.")
    stations = db.query_view(
        "select distinct station_id, station_name from owner.v_ai_forecast order by station_name")
    if len(stations) == 0:
        st.info("No forecast yet. An admin can create it from the Forecast page.")
        return
    labels = (stations["STATION_ID"] + " - " + stations["STATION_NAME"]).tolist()
    pick = st.selectbox("Station", labels)
    sid = pick.split(" - ")[0]
    df = db.query_view(
        "select forecast_date, predicted_pm25, limit_value from owner.v_q6_forecast "
        "where station_id = '" + sid + "' order by forecast_date")
    chart = df.set_index("FORECAST_DATE")[["PREDICTED_PM25", "LIMIT_VALUE"]]
    st.line_chart(chart)
    over = db.query_view(
        "select station_name, forecast_date, predicted_pm25 from owner.v_q6_forecast "
        "where over_limit = 'Y' order by predicted_pm25 desc fetch first 20 rows only")
    st.write("Stations forecast above the limit")
    if len(over) > 0:
        st.dataframe(over, use_container_width=True)
    else:
        st.info("No stations are forecast above the limit.")