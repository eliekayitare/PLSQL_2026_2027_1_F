"""The six insight charts shown on the Insights page.

Each q1..q6 function reads one of the v_q* views (as the app user through db) and draws
a chart with a plain-English caption. The ranked bars use altair so they stay sorted by
value; the trends use Streamlit's native line chart.
"""
import streamlit as st
import altair as alt
import db

LIMIT = 60


# small reusable expander that shows the raw numbers under a chart.
def _table(df, label="See the numbers"):
    with st.expander(label):
        st.dataframe(df, use_container_width=True)


# a horizontal bar chart sorted largest-first (st.bar_chart sorts alphabetically, which
# we do not want for a ranking).
def _ranked_barh(df, cat, val, x_title):
    chart = (
        alt.Chart(df)
        .mark_bar(color="#0f766e")
        .encode(
            x=alt.X(val + ":Q", title=x_title),
            y=alt.Y(cat + ":N", sort="-x", title=None),
            tooltip=[alt.Tooltip(cat + ":N"), alt.Tooltip(val + ":Q")],
        )
        .properties(height=320)
    )
    st.altair_chart(chart, use_container_width=True)


# question 1: worst cities and stations by average pm2.5.
def q1():
    st.subheader("Most polluted cities and stations")
    st.caption("Average PM2.5. A taller bar means dirtier air. The safe daily limit is 60.")
    cities = db.query_view(
        "select city, avg_pm25 from owner.v_q1_city_avg "
        "where avg_pm25 is not null order by avg_pm25 desc fetch first 10 rows only")
    st.write("Top 10 cities")
    _ranked_barh(cities, "CITY", "AVG_PM25", "Average PM2.5 (ug/m3)")
    stations = db.query_view(
        "select station_name, avg_pm25 from owner.v_q1_station_avg "
        "where avg_pm25 is not null order by avg_pm25 desc fetch first 10 rows only")
    st.write("Top 10 stations")
    _ranked_barh(stations, "STATION_NAME", "AVG_PM25", "Average PM2.5 (ug/m3)")
    _table(cities, "City numbers")


# question 2: seasonal pattern of pm2.5 by month.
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


# question 3: days over the limit per city, plus alerts created.
def q3():
    st.subheader("Days above the limit, by city")
    st.caption("How many station-days went above PM2.5 of 60 in each city. More days means worse air.")
    days = db.query_view(
        "select city, sum(days_over_limit) as days_over from owner.v_q3_days_over_limit "
        "group by city order by days_over desc fetch first 10 rows only")
    _ranked_barh(days, "CITY", "DAYS_OVER", "Station-days over the limit")
    alerts = db.query_view(
        "select city, alerts_created from owner.v_q3_alerts "
        "order by alerts_created desc fetch first 10 rows only")
    if len(alerts) > 0:
        st.write("Alerts created per city")
        st.dataframe(alerts, use_container_width=True)
    else:
        st.info("No alerts created yet. Alerts appear when officers add readings above the limit.")


# question 4: year-by-year trend for the top 5 cities.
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


# question 5: stations with the most missing pm2.5 (data quality).
def q5():
    st.subheader("Stations with the most missing PM2.5")
    st.caption("Share of readings where PM2.5 was not recorded. Higher means less reliable data.")
    df = db.query_view(
        "select station_name, pct_missing_pm25 from owner.v_q5_data_quality "
        "where readings > 0 order by pct_missing_pm25 desc fetch first 10 rows only")
    _ranked_barh(df, "STATION_NAME", "PCT_MISSING_PM25", "% of readings missing PM2.5")
    _table(df)


# question 6: the 7 day forecast for a chosen station, and stations predicted over the limit.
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