import streamlit as st
import db
import insights
import ai

GLOSSARY = {
    "PM2.5": "Tiny dust in the air, smaller than 2.5 micrometres. Breathing a lot of it is bad "
             "for health. Measured in micrograms per cubic metre (ug/m3).",
    "PM10": "Bigger dust particles, up to 10 micrometres across.",
    "AQI": "Air Quality Index. One number that sums up how clean the air is. Higher is worse.",
    "The limit (60)": "India's national safe daily limit for PM2.5. Above 60 the air is unhealthy.",
    "Station": "A fixed place that measures the air every day.",
    "Status": "ACTIVE means reporting, INACTIVE means turned off, OFFLINE means no reading for "
              "more than 7 days, UNKNOWN means the status was not given.",
    "Alert": "Opened automatically when a station's PM2.5 goes above the limit.",
    "Notification": "A simulated message to residents who follow a station when an alert happens.",
    "Forecast": "A prediction of PM2.5 for the next 7 days for each station.",
}


def glossary_sidebar():
    with st.sidebar.expander("Key terms (legend)"):
        for term, meaning in GLOSSARY.items():
            st.markdown("**" + term + "**: " + meaning)


def run_action(proc_name, params, success_msg):
    try:
        db.call_procedure(proc_name, params)
        st.success(success_msg)
    except Exception as exc:
        st.error(db.clean_error(exc))


def insights_page():
    st.header("Insights")
    st.caption("Pick a question. Each chart is interactive: hover to see exact values.")
    charts = {
        "Most polluted cities and stations": insights.q1,
        "PM2.5 through the year": insights.q2,
        "Days above the limit by city": insights.q3,
        "Yearly trend for the top cities": insights.q4,
        "Stations with the most missing PM2.5": insights.q5,
        "7 day forecast": insights.q6,
    }
    choice = st.selectbox("Choose a question", list(charts.keys()))
    charts[choice]()


def ask_page():
    st.header("Ask the data")
    st.caption("Type a question in plain English. A local AI writes a safe read-only query, runs "
               "it on the data, and explains the answer. It can never change data. The first "
               "question is slow while the model loads.")
    question = st.text_input("Ask a question about the air quality data")
    if st.button("Ask") and question:
        with st.spinner("The model is thinking..."):
            steps = ai.ask(question)
        st.subheader("1. Question")
        st.write(steps["question"])
        st.subheader("2. Generated SQL")
        st.code(steps["generated_sql"], language="sql")
        st.subheader("3. Safety check")
        st.write(steps["safety_check"])
        st.subheader("4. Data returned")
        data = steps["data"]
        if data is not None and len(data) > 0:
            st.dataframe(data)
        else:
            st.write("No rows returned.")
        st.subheader("5. Answer")
        st.write(steps["answer"])