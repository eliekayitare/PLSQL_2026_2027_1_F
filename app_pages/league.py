"""League tables and analytics: any league and season, computed from the results in Oracle."""

import streamlit as st

from analytics import charts
from webapp import data

options = data.league_seasons()


def _reset_below(*keys: str) -> None:
    """A new country/competition makes the dependent choices invalid."""
    for k in keys:
        st.session_state.pop(k, None)


countries = sorted(options.country.unique())
st.session_state.setdefault("lg_country", "England" if "England" in countries else countries[0])
with st.container(horizontal=True, vertical_alignment="bottom"):
    country = st.selectbox("Country", countries, key="lg_country",
                           on_change=_reset_below, args=("lg_comp", "lg_season"))
    comps = sorted(options[options.country == country].competition_name.unique())
    if st.session_state.get("lg_comp") not in comps:
        st.session_state["lg_comp"] = "Premier League" if "Premier League" in comps else comps[0]
    competition = st.selectbox("Competition", comps, key="lg_comp",
                               on_change=_reset_below, args=("lg_season",))
    seasons = options[(options.country == country) & (options.competition_name == competition)]
    labels = list(seasons.season_label)                     # newest first
    if st.session_state.get("lg_season") not in labels:
        st.session_state["lg_season"] = labels[0]
    season = st.selectbox("Season", labels, key="lg_season")

view = st.segmented_control("View", ["Table", "Title race", "Home advantage", "Discipline", "Referees"],
                            default="Table", required=True, key="lg_view")

if view == "Table":
    table = data.league_table(country, competition, season)
    st.caption(f"{country} · {competition} · {season} - computed from {int(table.played.sum() // 2):,} "
               "results in the database (3 points for a win, 1 for a draw).")
    st.dataframe(
        table, hide_index=True, height="content",
        column_config={
            "position": st.column_config.NumberColumn("#", width="small"),
            "team_name": "Team", "played": "P", "won": "W", "drawn": "D", "lost": "L",
            "goals_for": "GF", "goals_against": "GA", "goal_difference": "GD",
            "points": st.column_config.NumberColumn("Points"),
        },
        alt=f"{competition} {season} league table",
    )

elif view == "Title race":
    race = data.title_race(country, competition, season)
    if race.empty:
        st.info("No results for this season yet.", icon=":material/info:")
    else:
        st.plotly_chart(charts.title_race_chart(race, season, competition), theme=None,
                        alt=f"Cumulative points of the top 4 in {competition} {season}")

elif view == "Home advantage":
    st.plotly_chart(charts.home_advantage_chart(data.home_advantage(country, competition), competition),
                    theme=None, alt=f"Home and away win share per season in {competition}")

elif view == "Discipline":
    disc = data.team_discipline(country, competition, season)
    if disc.empty:
        st.info("The source has no card statistics for this league and season "
                "(extra leagues are published with results and odds only).", icon=":material/info:")
    else:
        st.plotly_chart(charts.discipline_chart(disc, season, competition), theme=None,
                        alt=f"Yellow cards per match by club, {competition} {season}")

else:
    min_matches = st.slider("Minimum matches refereed", 20, 300, 100, step=10, key="lg_ref_min")
    refs = data.referee_strictness(min_matches)
    st.caption("Referee names are published for English and Scottish leagues only; all their matches "
               "with card statistics count, whatever the league above.")
    if refs.empty:
        st.info("No referee has that many matches with statistics.", icon=":material/info:")
    else:
        fig = charts.referee_chart(refs)
        fig.update_layout(title={"text": f"The strictest referees<br><span style='font-size:13px;color:#666666'>"
                                         f"Yellow cards per match, referees with {min_matches}+ matches</span>"})
        st.plotly_chart(fig, theme=None, alt=f"Yellow cards per match of the strictest referees ({min_matches}+ matches)")
