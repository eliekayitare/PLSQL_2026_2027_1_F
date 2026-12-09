
import streamlit as st
import pandas as pd
import plotly.express as px
import oracledb
import sys

sys.path.append(r"C:\HECCMS_AI")

from heccms_ai_module import (
    classify_question,
    get_database_information,
    generate_answer
)

st.set_page_config(
    page_title="HECCMS Dashboard",
    page_icon="⚡",
    layout="wide"
)

st.title("⚡ HECCMS")
st.subheader("Household Electricity Consumption and Cost Monitoring System")

# DATABASE CONNECTION
st.sidebar.header("Database Connection")

password = st.sidebar.text_input(
    "HECCMS Database Password",
    type="password"
)

if not password:
    st.info("Enter your HECCMS database password in the sidebar.")
    st.stop()

try:
    connection = oracledb.connect(
        user="HECCMS",
        password=password,
        dsn="localhost:1521/XEPDB1"
    )
    st.sidebar.success("Oracle connected successfully!")

except Exception as error:
    st.error(f"Database connection failed: {error}")
    st.stop()


def load_data(query):
    return pd.read_sql(query, connection)


# LOAD DASHBOARD DATA
try:
    consumption = load_data("""
        SELECT billing_month, total_consumption_kwh
        FROM vw_monthly_consumption
        ORDER BY billing_month
    """)

    costs = load_data("""
        SELECT billing_month, estimated_cost
        FROM vw_monthly_electricity_cost
        ORDER BY billing_month
    """)

    bills = load_data("""
        SELECT payment_status, total_cost
        FROM electricity_bills
    """)

    alerts = load_data("""
        SELECT alert_type, severity, alert_message, alert_status
        FROM consumption_alerts
        ORDER BY alert_date DESC
    """)

    predictions = load_data("""
        SELECT prediction_date, prediction_method,
               predicted_consumption
        FROM consumption_predictions
        ORDER BY prediction_date
    """)

except Exception as error:
    st.error(f"Could not retrieve dashboard information: {error}")
    connection.close()
    st.stop()


# NAVIGATION
page = st.sidebar.radio(
    "Navigation",
    [
        "Overview",
        "Consumption",
        "Electricity Costs",
        "Bills",
        "Alerts",
        "Predictions",
        "AI Assistant"
    ]
)


# OVERVIEW
if page == "Overview":

    st.header("Dashboard Overview")

    total_consumption = consumption[
        "TOTAL_CONSUMPTION_KWH"
    ].sum()

    total_cost = costs["ESTIMATED_COST"].sum()

    unpaid_bills = len(
        bills[bills["PAYMENT_STATUS"] == "UNPAID"]
    )

    total_bills = len(bills)

    col1, col2, col3, col4 = st.columns(4)

    col1.metric(
        "Total Consumption",
        f"{total_consumption:,.2f} kWh"
    )

    col2.metric(
        "Total Estimated Cost",
        f"{total_cost:,.2f}"
    )

    col3.metric("Total Bills", total_bills)

    col4.metric("Unpaid Bills", unpaid_bills)

    st.subheader("Monthly Electricity Consumption")

    fig = px.line(
        consumption,
        x="BILLING_MONTH",
        y="TOTAL_CONSUMPTION_KWH",
        markers=True,
        title="Monthly Consumption"
    )

    st.plotly_chart(fig, use_container_width=True)


# CONSUMPTION
elif page == "Consumption":

    st.header("Electricity Consumption")

    fig = px.bar(
        consumption,
        x="BILLING_MONTH",
        y="TOTAL_CONSUMPTION_KWH",
        title="Monthly Electricity Consumption",
        labels={
            "BILLING_MONTH": "Month",
            "TOTAL_CONSUMPTION_KWH": "Consumption (kWh)"
        }
    )

    st.plotly_chart(fig, use_container_width=True)

    st.subheader("Consumption Records")
    st.dataframe(consumption, use_container_width=True)


# COSTS
elif page == "Electricity Costs":

    st.header("Electricity Costs")

    fig = px.line(
        costs,
        x="BILLING_MONTH",
        y="ESTIMATED_COST",
        markers=True,
        title="Monthly Electricity Costs"
    )

    st.plotly_chart(fig, use_container_width=True)

    st.dataframe(costs, use_container_width=True)

    st.caption(
        "Costs are estimates based on the demonstration tariff "
        "configured in HECCMS."
    )


# BILLS
elif page == "Bills":

    st.header("Electricity Bills")

    st.metric("Total Bills", len(bills))

    st.metric(
        "Unpaid Bills",
        len(bills[bills["PAYMENT_STATUS"] == "UNPAID"])
    )

    st.dataframe(bills, use_container_width=True)


# ALERTS
elif page == "Alerts":

    st.header("Consumption Alerts")

    st.metric("Total Alerts", len(alerts))

    if not alerts.empty:
        st.dataframe(alerts, use_container_width=True)
    else:
        st.success("No consumption alerts found.")


# PREDICTIONS
elif page == "Predictions":

    st.header("Electricity Consumption Predictions")

    if not predictions.empty:

        fig = px.bar(
            predictions,
            x="PREDICTION_METHOD",
            y="PREDICTED_CONSUMPTION",
            color="PREDICTION_METHOD",
            title="Predicted Electricity Consumption",
            labels={
                "PREDICTION_METHOD": "Prediction Method",
                "PREDICTED_CONSUMPTION": "Predicted Consumption (kWh)"
            }
        )

        st.plotly_chart(fig, use_container_width=True)

        st.dataframe(predictions, use_container_width=True)

    else:
        st.info("No predictions available.")


# AI ASSISTANT
elif page == "AI Assistant":

    st.header("🤖 HECCMS AI Assistant")

    st.write(
        "Ask questions about your electricity consumption, "
        "costs, bills, alerts, trends and predictions."
    )

    if "chat_history" not in st.session_state:
        st.session_state.chat_history = []

    if st.button("Clear conversation"):
        st.session_state.chat_history = []
        st.rerun()

    # Display previous messages
    for message in st.session_state.chat_history:

        with st.chat_message(message["role"]):
            st.markdown(message["content"])

    # Accept a new question
    question = st.chat_input("Ask HECCMS AI a question...")

    if question:

        st.session_state.chat_history.append({
            "role": "user",
            "content": question
        })

        with st.chat_message("user"):
            st.markdown(question)

        with st.chat_message("assistant"):

            with st.spinner("HECCMS AI is analyzing your data..."):

                try:
                    category = classify_question(question)

                    if category == "unknown":

                        answer = (
                            "I can answer questions about electricity "
                            "consumption, costs, bills, alerts, trends "
                            "and predictions. Please ask a related question."
                        )

                    else:

                        database_data = get_database_information(
                            connection,
                            category
                        )

                        if not database_data:

                            answer = "No matching information was found."

                        else:

                            answer = generate_answer(
                                question,
                                category,
                                database_data
                            )

                    st.markdown(answer)

                except Exception as error:

                    answer = (
                        "I could not process your question. "
                        f"Please check that Ollama is running. Details: {error}"
                    )

                    st.error(answer)

        st.session_state.chat_history.append({
            "role": "assistant",
            "content": answer
        })


connection.close()
