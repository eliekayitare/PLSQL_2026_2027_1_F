"""Overview: what is in the database, the active models, the next predicted fixtures."""

import streamlit as st

from webapp import data

summary = data.database_summary()
models = data.active_models()

with st.container(horizontal=True):
    st.metric("Played matches", f"{int(summary['played']):,}", border=True,
              help="Real results from football-data.co.uk, July 2000 onwards.")
    st.metric("Competitions", int(summary["competitions"]), border=True)
    st.metric("Latest result", f"{summary['latest_result']:%d %b %Y}", border=True)
    st.metric("Fixtures awaiting a result", int(summary["scheduled"]), border=True,
              help="SCHEDULED matches loaded from the weekly fixtures file; each has predictions.")

st.subheader("Active prediction models")
st.caption("Scores measured on matches the models never saw during training (held-out test).")
st.dataframe(
    models,
    hide_index=True,
    column_order=["target", "model_name", "accuracy", "log_loss", "mae", "test_rows", "test_from", "test_to"],
    column_config={
        "target": "Predicts",
        "model_name": "Model",
        "accuracy": st.column_config.NumberColumn("Accuracy", format="percent"),
        "log_loss": st.column_config.NumberColumn("Log-loss", format="%.4f"),
        "mae": st.column_config.NumberColumn("Mean abs. error", format="%.2f"),
        "test_rows": st.column_config.NumberColumn("Test matches", format="localized"),
        "test_from": st.column_config.DateColumn("Test from"),
        "test_to": st.column_config.DateColumn("Test to"),
    },
    alt="Active prediction models with their held-out test scores",
)

st.subheader("Predicted fixtures awaiting a result")
st.caption("A date in the past means the result has not been published by the source yet "
           "(or the match was postponed); it is completed automatically when it arrives.")
upcoming = data.upcoming_predictions()
if upcoming.empty:
    st.info("No scheduled fixtures yet. An administrator loads them each week.", icon=":material/event:")
else:
    st.dataframe(
        upcoming,
        hide_index=True,
        column_config={
            "match_date": st.column_config.DateColumn("Date"),
            "country": "Country",
            "competition_name": "Competition",
            "home_team": "Home",
            "away_team": "Away",
            "prob_home_win": st.column_config.NumberColumn("Home win", format="percent"),
            "prob_draw": st.column_config.NumberColumn("Draw", format="percent"),
            "prob_away_win": st.column_config.NumberColumn("Away win", format="percent"),
            "market_home": st.column_config.NumberColumn("Market home", format="percent"),
            "market_draw": st.column_config.NumberColumn("Market draw", format="percent"),
            "market_away": st.column_config.NumberColumn("Market away", format="percent"),
            "exp_total_goals": st.column_config.NumberColumn("Exp. goals", format="%.1f"),
        },
        alt="Upcoming fixtures with model and bookmaker probabilities",
    )
