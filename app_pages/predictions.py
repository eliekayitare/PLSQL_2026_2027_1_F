"""Predictions: our models against the bookmakers, before and after the matches.

Upcoming: every SCHEDULED fixture with the model's probabilities, the
market's (bookmakers' margin removed), expected goals and cards.
Track record: the same predictions scored once the real results arrived -
they were saved BEFORE the results were loaded, so this is a live test.
"""

import streamlit as st

from analytics import charts
from ml.evaluate_predictions import score
from webapp import data

RESULT = {"H": "Home win", "D": "Draw", "A": "Away win"}
PCT = {"format": "percent"}

upcoming = data.scheduled_predictions()
record = data.prediction_record()

tab_next, tab_record, tab_models = st.tabs(["Upcoming fixtures", "Track record", "Models"])

# ---------------------------------------------------------------------------
# Upcoming fixtures
# ---------------------------------------------------------------------------
with tab_next:
    if upcoming.empty:
        st.info("No scheduled fixture has a prediction yet. An administrator loads the fixtures and runs "
                "the predictions each week.", icon=":material/event:")
    else:
        comps = sorted(upcoming.competition_name.str.cat(upcoming.country, sep=" · ").unique())
        default = "Premier League · England"
        choice = st.selectbox("Competition", ["All competitions"] + comps, key="pr_comp",
                              index=comps.index(default) + 1 if default in comps else 0)
        shown = upcoming if choice == "All competitions" else upcoming[
            upcoming.competition_name.str.cat(upcoming.country, sep=" · ") == choice]

        st.caption(f"{len(shown)} fixture(s). A date in the past means the result has not been published yet. "
                   "Pick = the most likely result.")
        table = shown.assign(
            fixture=shown.home_team + " v " + shown.away_team,
            model_pick=shown.predicted_result.map(RESULT),
            market_pick_txt=shown.market_pick.map(RESULT),
            agree=shown.predicted_result == shown.market_pick)
        st.dataframe(
            table, hide_index=True, key="pr_table",
            column_order=["match_date", "competition_name", "fixture", "prob_home_win", "prob_draw", "prob_away_win",
                          "market_home", "market_draw", "market_away", "model_pick", "market_pick_txt", "agree",
                          "exp_total_goals", "exp_total_cards"],
            column_config={
                "match_date": st.column_config.DateColumn("Date", format="ddd D MMM"),
                "competition_name": "Competition", "fixture": "Fixture",
                "prob_home_win": st.column_config.NumberColumn("Model home", **PCT),
                "prob_draw": st.column_config.NumberColumn("Model draw", **PCT),
                "prob_away_win": st.column_config.NumberColumn("Model away", **PCT),
                "market_home": st.column_config.NumberColumn("Market home", **PCT),
                "market_draw": st.column_config.NumberColumn("Market draw", **PCT),
                "market_away": st.column_config.NumberColumn("Market away", **PCT),
                "model_pick": "Model pick", "market_pick_txt": "Market pick",
                "agree": st.column_config.CheckboxColumn("Same pick"),
                "exp_total_goals": st.column_config.NumberColumn("Exp. goals", format="%.1f"),
                "exp_total_cards": st.column_config.NumberColumn(
                    "Exp. cards", format="%.1f", help="Empty for leagues whose card statistics are not published."),
            },
            alt="Upcoming fixtures: model and bookmaker probabilities, picks, expected goals and cards",
        )

        labels = {r.match_id: f"{r.match_date:%a %d %b}  ·  {r.home_team} v {r.away_team}" for r in shown.itertuples()}
        mid = st.selectbox("Look at one fixture", list(labels), format_func=labels.get, key="pr_match")
        m = shown.set_index("match_id").loc[mid]
        market = None if m.isna()[["market_home", "market_draw", "market_away"]].any() else \
            (m.market_home, m.market_draw, m.market_away)
        left, right = st.columns([3, 1])
        left.plotly_chart(
            charts.prediction_chart(m.home_team, m.away_team, (m.prob_home_win, m.prob_draw, m.prob_away_win),
                                    market, f"{m.match_date:%a %d %b %Y} · {m.competition_name}"),
            theme=None, key="pr_chart",
            alt=f"Model and bookmaker probabilities for {m.home_team} v {m.away_team}")
        with right:
            st.metric("Expected score", f"{m.exp_home_goals:.1f} - {m.exp_away_goals:.1f}", border=True)
            st.metric("Expected cards", "-" if m.isna()["exp_total_cards"] else f"{m.exp_total_cards:.1f}",
                      border=True)
            st.metric("Model pick", RESULT[m.predicted_result], border=True,
                      delta="same as the market" if m.predicted_result == m.market_pick else "differs from the market",
                      delta_color="off", delta_arrow="off")

# ---------------------------------------------------------------------------
# Track record (live)
# ---------------------------------------------------------------------------
with tab_record:
    if record.empty:
        st.info("No predicted match has been played yet.", icon=":material/hourglass_empty:")
    else:
        acc, ll = score(record, "prob_home_win", "prob_draw", "prob_away_win", "predicted_result")
        m_acc, m_ll = score(record, "market_home", "market_draw", "market_away", "market_pick")
        home_acc = float((record.result == "H").mean())
        goals_mae = float(((record.home_goals + record.away_goals) - record.exp_total_goals).abs().mean())
        carded = record.dropna(subset=["actual_cards", "exp_total_cards"])
        cards_mae = float((carded.actual_cards - carded.exp_total_cards).abs().mean()) if len(carded) else None

        st.caption(f"{len(record)} matches predicted **before** their results were loaded "
                   f"({record.match_date.min():%d %b} - {record.match_date.max():%d %b %Y}): a live test.")
        with st.container(horizontal=True):
            st.metric("Model: right result", f"{acc:.1%}", border=True,
                      delta=f"{(acc - m_acc) * 100:+.1f} pts vs bookmakers", delta_color="normal")
            st.metric("Bookmakers: right result", f"{m_acc:.1%}", border=True)
            st.metric("Always 'home win'", f"{home_acc:.1%}", border=True,
                      help="The simplest rule, as a floor to beat.")
        with st.container(horizontal=True):
            st.metric("Model log-loss", f"{ll:.4f}", border=True,
                      delta=f"{ll - m_ll:+.4f} vs bookmakers", delta_color="inverse",
                      help="How much probability went on what really happened. Lower is better; "
                           "1.0986 = knowing nothing (1/3 each).")
            st.metric("Bookmakers log-loss", f"{m_ll:.4f}", border=True)
            st.metric("Goals: mean error", f"{goals_mae:.2f}", border=True,
                      help="Average gap between expected and real total goals.")
            st.metric("Cards: mean error", "-" if cards_mae is None else f"{cards_mae:.2f}", border=True,
                      help=f"On the {len(carded)} matches with card statistics.")

        per = []
        for comp, g in record.groupby(record.competition_name.str.cat(record.country, sep=" · ")):
            a, _ = score(g, "prob_home_win", "prob_draw", "prob_away_win", "predicted_result")
            b, _ = score(g, "market_home", "market_draw", "market_away", "market_pick")
            per.append({"competition": comp, "matches": len(g), "model": a, "market": b})
        st.subheader("By competition")
        st.dataframe(
            sorted(per, key=lambda r: -r["matches"]), hide_index=True,
            column_config={"competition": "Competition", "matches": "Matches",
                           "model": st.column_config.NumberColumn("Model right", **PCT),
                           "market": st.column_config.NumberColumn("Bookmakers right", **PCT)},
            alt="Share of correct results per competition, model and bookmakers",
        )
        draws = int((record.predicted_result == "D").sum())
        st.caption(f"Honest limit: the model predicted a draw {draws} time(s) while "
                   f"{(record.result == 'D').mean():.0%} of these matches were draws - a draw is rarely the "
                   "single most likely result, so a 'most likely outcome' pick almost never chooses it.")

        st.subheader("Every scored prediction")
        st.dataframe(
            record.assign(fixture=record.home_team + " v " + record.away_team,
                          score_txt=record.home_goals.astype(int).astype(str) + "-"
                                    + record.away_goals.astype(int).astype(str),
                          model_ok=record.predicted_result == record.result,
                          market_ok=record.market_pick == record.result)
                  .sort_values("match_date", ascending=False),
            hide_index=True,
            column_order=["match_date", "competition_name", "fixture", "score_txt", "prob_home_win", "prob_draw",
                          "prob_away_win", "model_ok", "market_ok"],
            column_config={
                "match_date": st.column_config.DateColumn("Date"), "competition_name": "Competition",
                "fixture": "Fixture", "score_txt": "Score",
                "prob_home_win": st.column_config.NumberColumn("Model home", **PCT),
                "prob_draw": st.column_config.NumberColumn("Model draw", **PCT),
                "prob_away_win": st.column_config.NumberColumn("Model away", **PCT),
                "model_ok": st.column_config.CheckboxColumn("Model right"),
                "market_ok": st.column_config.CheckboxColumn("Market right"),
            },
            alt="Each played match with the model's probabilities and whether model and market were right",
        )

# ---------------------------------------------------------------------------
# Models
# ---------------------------------------------------------------------------
with tab_models:
    st.caption("The active models, scored on matches they never saw while training (held-out test, "
               "from July 2024). Retrained and registered by an administrator (Phase 9).")
    st.dataframe(
        data.active_models(), hide_index=True,
        column_order=["target", "model_name", "accuracy", "log_loss", "mae", "test_rows", "test_from", "test_to"],
        column_config={
            "target": "Predicts", "model_name": "Model",
            "accuracy": st.column_config.NumberColumn("Accuracy", **PCT),
            "log_loss": st.column_config.NumberColumn("Log-loss", format="%.4f"),
            "mae": st.column_config.NumberColumn("Mean abs. error", format="%.2f"),
            "test_rows": st.column_config.NumberColumn("Test matches", format="localized"),
            "test_from": st.column_config.DateColumn("Test from"),
            "test_to": st.column_config.DateColumn("Test to"),
        },
        alt="Active prediction models with their held-out test scores",
    )
