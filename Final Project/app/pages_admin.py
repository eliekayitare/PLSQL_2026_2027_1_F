"""The admin pages: manage users, thresholds, the audit log, and the forecast.

An admin runs the system. These pages manage accounts and roles, change the rule values,
review the history trail, and run the prediction. The packages re-check the admin role
on every action.
"""
import streamlit as st
import db
import forecast
import pages_common as common


# manage accounts: set a user active/inactive or change their role.
def users_page(user_id):
    st.header("Users")
    st.caption("Manage accounts. Set a user active or inactive, or change their role. An inactive "
               "user cannot do any action. Use the user id from the table.")
    st.dataframe(db.read_cursor("users", [user_id]), use_container_width=True)
    target = st.number_input("User id", min_value=0, value=0, step=1)
    col1, col2 = st.columns(2)
    with col1:
        active = st.selectbox("Active", ["Y", "N"])
        if st.button("Set active"):
            common.run_action("pkg_auth.set_user_active", [user_id, int(target), active],
                              "User updated.")
    with col2:
        role = st.selectbox("Role", ["RESIDENT", "OFFICER", "ADMIN"])
        if st.button("Set role"):
            common.run_action("pkg_auth.set_user_role", [user_id, int(target), role],
                              "Role updated.")


# view and change the rule values (pm2.5 limit, follow limit, offline days).
def thresholds_page(user_id):
    st.header("Thresholds")
    st.caption("The rule limits the whole system uses. PM25_DAILY_LIMIT is the safe PM2.5 level "
               "(60), MAX_SUBSCRIPTIONS is how many stations a resident can follow (5), OFFLINE_DAYS "
               "is the days without a reading before a station is offline (7). Only an admin changes these.")
    th = db.read_cursor("thresholds", [user_id])
    st.dataframe(th, use_container_width=True)
    code = st.selectbox("Threshold", th["THRESHOLD_CODE"].tolist())
    value = st.number_input("New value", min_value=1, value=1, step=1)
    if st.button("Change value"):
        common.run_action("pkg_threshold.change_value", [user_id, code, value],
                          "Threshold updated.")


# the history trail written by the triggers: who changed what, and when.
def audit_log_page(user_id):
    st.header("Audit log")
    st.caption("History of important changes: who changed what and when. Triggers write these rows "
               "automatically when a threshold, status, user, alert or reading changes.")
    st.dataframe(db.read_cursor("audit_log", [user_id, 200]), use_container_width=True)


# run the 7 day prediction for every station and report the winning method.
def forecast_page(user_id):
    st.header("Forecast")
    st.caption("This predicts PM2.5 for the next 7 days for every station. It compares two simple "
               "methods (a 7 day moving average and a 14 day straight line trend), keeps the more "
               "accurate one, and stores the result. Residents then get a warning if a station they "
               "follow is predicted above the limit. See the chart on the Insights page.")
    st.write("Run the PM2.5 forecast for every station and store it in the database.")
    if st.button("Run forecast"):
        with st.spinner("Running the forecast..."):
            result = forecast.run_forecast(user_id)
        st.success(
            "Saved " + str(result["forecasts"]) + " forecasts for " +
            str(result["stations"]) + " stations. Winner: " + result["winner"] +
            " (moving average error " + str(result["ma_mae"]) +
            " against linear trend " + str(result["lt_mae"]) + ").")