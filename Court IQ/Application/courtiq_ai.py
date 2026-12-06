
import os
import streamlit as st
import pandas as pd
import oracledb
from dotenv import load_dotenv
from google import genai

load_dotenv()

st.set_page_config(
    page_title="CourtIQ",
    page_icon="🏀",
    layout="wide"
)

def get_data(sql):
    with oracledb.connect(
        user=os.getenv("DB_USER"),
        password=os.getenv("DB_PASSWORD"),
        dsn=os.getenv("DB_DSN")
    ) as connection:

        with connection.cursor() as cursor:
            cursor.execute(sql)
            rows = cursor.fetchall()
            columns = [col[0] for col in cursor.description]

    return pd.DataFrame(rows, columns=columns)


def save_tactical_plan(team_id, title, problem, recommendation):

    with oracledb.connect(
        user=os.getenv("DB_USER"),
        password=os.getenv("DB_PASSWORD"),
        dsn=os.getenv("DB_DSN")
    ) as connection:

        with connection.cursor() as cursor:

            cursor.callproc(
                "COURTIQ_RULES.LOGIN_USER",
                ["coach1"]
            )

            cursor.callproc(
                "COURTIQ_RULES.CREATE_PLAN",
                [
                    team_id,
                    title,
                    problem,
                    recommendation
                ]
            )

            connection.commit()

def save_performance_alert(team_id, alert_type, message):

    with oracledb.connect(
        user=os.getenv("DB_USER"),
        password=os.getenv("DB_PASSWORD"),
        dsn=os.getenv("DB_DSN")
    ) as connection:

        with connection.cursor() as cursor:

            cursor.callproc(
                "COURTIQ_RULES.LOGIN_USER",
                ["analyst1"]
            )

            cursor.execute("""
                SELECT COUNT(*)
                FROM performance_alerts
                WHERE team_id = :team_id
                AND alert_type = :alert_type
                AND alert_message = :message
                AND alert_status = 'OPEN'
            """, {
                "team_id": team_id,
                "alert_type": alert_type,
                "message": message
            })

            if cursor.fetchone()[0] > 0:
                return False

            cursor.callproc(
                "COURTIQ_RULES.CREATE_ALERT",
                [team_id, alert_type, message]
            )

            connection.commit()

            return True

def run_plsql(procedure, parameters=None):

    with oracledb.connect(
        user=os.getenv("DB_USER"),
        password=os.getenv("DB_PASSWORD"),
        dsn=os.getenv("DB_DSN")
    ) as connection:

        with connection.cursor() as cursor:

            cursor.callproc("DBMS_OUTPUT.ENABLE")

            cursor.callproc(
                procedure,
                parameters or []
            )

            line = cursor.var(str, size=32767)
            status = cursor.var(int)

            output = []

            while True:

                cursor.callproc(
                    "DBMS_OUTPUT.GET_LINE",
                    [line, status]
                )

                if status.getvalue() != 0:
                    break

                output.append(line.getvalue() or "")

            return "\n".join(output)



def get_recent_stats(team_id, number_of_games):

    return get_data(f"""
        WITH recent_games AS (
            SELECT DISTINCT
                g.game_id,
                g.game_date
            FROM games g
            JOIN player_game_stats s
                ON g.game_id = s.game_id
            WHERE s.team_id = {int(team_id)}
            AND s.minutes_played > 0
            ORDER BY g.game_date DESC,
                     g.game_id DESC
            FETCH FIRST {int(number_of_games)} ROWS ONLY
        )
        SELECT
            p.player_name AS player,
            COUNT(DISTINCT s.game_id) AS games,
            SUM(s.points) AS total_points,
            SUM(s.rebounds) AS total_rebounds,
            SUM(s.assists) AS total_assists,
            SUM(s.turnovers) AS total_turnovers,
            ROUND(AVG(s.points), 2) AS ppg,
            ROUND(AVG(s.rebounds), 2) AS rpg,
            ROUND(AVG(s.assists), 2) AS apg,
            ROUND(AVG(s.turnovers), 2) AS turnovers
        FROM player_game_stats s
        JOIN players p
            ON s.player_id = p.player_id
        JOIN recent_games r
            ON s.game_id = r.game_id
        WHERE s.team_id = {int(team_id)}
        AND s.minutes_played > 0
        GROUP BY p.player_id, p.player_name
        ORDER BY total_points DESC
    """)



st.sidebar.title("🏀 CourtIQ")


page = st.sidebar.radio(
    "Navigation",
    [
        "Dashboard",
        "Player Analysis",
        "Team Analysis",
        "Tactical Plans",
        "Performance Alerts",
        "Game Predictions",
        "AI Assistant",
        "Saved Records"
    ]
)


st.sidebar.caption("NBA Basketball Analytics System")

if page == "Dashboard":

    st.title("🏀 CourtIQ Dashboard")

    st.subheader("Basketball Analytics and Coaching Intelligence")

    try:
        teams = get_data("SELECT COUNT(*) FROM teams")
        players = get_data("SELECT COUNT(*) FROM players")
        games = get_data("SELECT COUNT(*) FROM games")
        stats = get_data(
            "SELECT COUNT(*) FROM player_game_stats"
        )

        st.success("Oracle database connected successfully")

        c1, c2, c3, c4 = st.columns(4)

        c1.metric("NBA Teams", int(teams.iloc[0, 0]))
        c2.metric("NBA Players", int(players.iloc[0, 0]))
        c3.metric("Games", int(games.iloc[0, 0]))
        c4.metric("Player Statistics", int(stats.iloc[0, 0]))

        st.divider()

        st.subheader("Top 10 Scoring Players")

        data = get_data("""
            SELECT
                p.player_name AS player,
                COUNT(DISTINCT s.game_id) AS games,
                ROUND(AVG(s.points), 2) AS ppg,
                ROUND(AVG(s.rebounds), 2) AS rpg,
                ROUND(AVG(s.assists), 2) AS apg
            FROM players p
            JOIN player_game_stats s
                ON p.player_id = s.player_id
            WHERE s.minutes_played > 0
            GROUP BY p.player_id, p.player_name
            HAVING COUNT(DISTINCT s.game_id) >= 10
            ORDER BY ppg DESC
            FETCH FIRST 10 ROWS ONLY
        """)

        st.dataframe(data, hide_index=True)

        st.bar_chart(
            data,
            x="PLAYER",
            y="PPG",
            color="#F97316"
        )

    except Exception as e:
        st.error(str(e))


elif page == "Player Analysis":

    st.title("🏀 Player Performance Analysis")

    try:
        players = get_data("""
            SELECT player_id, player_name
            FROM players
            ORDER BY player_name
        """)

        selected = st.selectbox(
            "Select an NBA player",
            players.index,
            format_func=lambda i: players.loc[i, "PLAYER_NAME"]
        )

        player_id = int(players.loc[selected, "PLAYER_ID"])
        player_name = players.loc[selected, "PLAYER_NAME"]

        data = get_data(f"""
            SELECT
                COUNT(DISTINCT game_id) AS games,
                ROUND(AVG(points), 2) AS ppg,
                ROUND(AVG(rebounds), 2) AS rpg,
                ROUND(AVG(assists), 2) AS apg,
                ROUND(AVG(turnovers), 2) AS turnovers,
                ROUND(AVG(minutes_played), 2) AS minutes
            FROM player_game_stats
            WHERE player_id = {player_id}
            AND minutes_played > 0
        """)

        record = data.iloc[0]

        st.subheader(player_name)

        if record["GAMES"] == 0:
            st.warning("No statistics available for this player.")

        else:
            c1, c2, c3 = st.columns(3)

            c1.metric("Games Played", int(record["GAMES"]))
            c2.metric("Points Per Game", record["PPG"])
            c3.metric("Rebounds Per Game", record["RPG"])

            c4, c5, c6 = st.columns(3)

            c4.metric("Assists Per Game", record["APG"])
            c5.metric("Turnovers Per Game", record["TURNOVERS"])
            c6.metric("Minutes Per Game", record["MINUTES"])

            st.divider()

            if st.button("Generate AI Analysis"):

                with st.spinner("Analyzing player performance..."):

                    client = genai.Client(
                        api_key=os.getenv("GEMINI_API_KEY")
                    )

                    prompt = f"""
                    You are CourtIQ, an NBA analytics assistant.

                    Player: {player_name}

                    Statistics:
                    {record.to_dict()}

                    Provide:
                    1. Performance summary
                    2. Player strengths
                    3. Possible weaknesses
                    4. Three coaching recommendations

                    Use only the supplied statistics.
                    Do not invent information.
                    Explain limitations and distinguish
                    suggestions from confirmed findings.
                    Use simple professional language.
                    """

                    response = client.models.generate_content(
                        model="gemini-3.5-flash-lite",
                        contents=prompt
                    )

                    st.subheader("AI Performance Report")
                    st.markdown(response.text)

    except Exception as e:
        st.error(str(e))


elif page == "Team Analysis":

    st.title("🏀 Team Performance Analysis")

    try:
        teams = get_data("""
            SELECT team_id, team_name
            FROM teams
            ORDER BY team_name
        """)

        selected = st.selectbox(
            "Select an NBA team",
            teams.index,
            format_func=lambda i: teams.loc[i, "TEAM_NAME"]
        )

        team_id = int(teams.loc[selected, "TEAM_ID"])
        team_name = teams.loc[selected, "TEAM_NAME"]

        data = get_data(f"""
            SELECT
                COUNT(*) AS games,
                ROUND(AVG(points), 2) AS ppg,
                ROUND(AVG(rebounds), 2) AS rpg,
                ROUND(AVG(assists), 2) AS apg,
                ROUND(AVG(turnovers), 2) AS turnovers
            FROM (
                SELECT
                    game_id,
                    SUM(points) AS points,
                    SUM(rebounds) AS rebounds,
                    SUM(assists) AS assists,
                    SUM(turnovers) AS turnovers
                FROM player_game_stats
                WHERE team_id = {team_id}
                AND minutes_played > 0
                GROUP BY game_id
            )
        """)

        record = data.iloc[0]

        st.subheader(team_name)

        if record["GAMES"] == 0:
            st.warning("No statistics available.")

        else:
            player_data = get_data(f"""
                SELECT
                    p.player_name AS player,
                    COUNT(DISTINCT s.game_id) AS games,
                    ROUND(AVG(s.points), 2) AS ppg,
                    ROUND(AVG(s.rebounds), 2) AS rpg,
                    ROUND(AVG(s.assists), 2) AS apg,
                    ROUND(AVG(s.turnovers), 2) AS turnovers
                FROM players p
                JOIN player_game_stats s
                    ON p.player_id = s.player_id
                WHERE s.team_id = {team_id}
                AND s.minutes_played > 0
                GROUP BY p.player_id, p.player_name
                ORDER BY ppg DESC
            """)

            c1, c2, c3 = st.columns(3)

            c1.metric("Games Recorded", int(record["GAMES"]))
            c2.metric("Players Used", len(player_data))
            c3.metric("Points Per Game", record["PPG"])

            c4, c5, c6 = st.columns(3)

            c4.metric("Rebounds Per Game", record["RPG"])
            c5.metric("Assists Per Game", record["APG"])
            c6.metric("Turnovers Per Game", record["TURNOVERS"])

            st.divider()

            st.subheader("Player Contributions")

            st.dataframe(player_data, hide_index=True)

            st.bar_chart(
                player_data.head(10),
                x="PLAYER",
                y="PPG",
                color="#F97316"
            )

            if st.button("Generate AI Team Analysis"):

                with st.spinner("Analyzing team performance..."):

                    client = genai.Client(
                        api_key=os.getenv("GEMINI_API_KEY")
                    )

                    prompt = f"""
                    You are CourtIQ, an NBA analytics assistant.

                    Team: {team_name}

                    Team statistics:
                    {record.to_dict()}

                    Player statistics:
                    {player_data.to_string(index=False)}

                    Provide:

                    1. Overall team performance
                    2. Main team strengths
                    3. Possible team weaknesses
                    4. Key contributing players
                    5. Three tactical recommendations

                    Use only the supplied statistics.
                    Consider the number of games played.
                    Do not invent results or statistics.
                    Explain any limitations.
                    Present recommendations as suggestions.
                    Use simple professional language.
                    """

                    response = client.models.generate_content(
                        model="gemini-3.5-flash-lite",
                        contents=prompt
                    )

                    st.subheader("AI Team Performance Report")
                    st.markdown(response.text)

    except Exception as e:
        st.error(str(e))


elif page == "Tactical Plans":

    st.title("🏀 Tactical Game Planner")

    st.write(
        "Compare two NBA teams and generate a coaching strategy."
    )

    try:
        teams = get_data("""
            SELECT team_id, team_name
            FROM teams
            ORDER BY team_name
        """)

        c1, c2 = st.columns(2)

        selected_team = c1.selectbox(
            "Your Team",
            teams.index,
            format_func=lambda i: teams.loc[i, "TEAM_NAME"],
            key="your_team"
        )

        selected_opponent = c2.selectbox(
            "Opponent",
            teams.index,
            index=1,
            format_func=lambda i: teams.loc[i, "TEAM_NAME"],
            key="opponent"
        )

        team_id = int(
            teams.loc[selected_team, "TEAM_ID"]
        )

        opponent_id = int(
            teams.loc[selected_opponent, "TEAM_ID"]
        )

        team_name = teams.loc[selected_team, "TEAM_NAME"]

        opponent_name = teams.loc[
            selected_opponent, "TEAM_NAME"
        ]

        objective = st.selectbox(
            "Coaching Objective",
            [
                "Balanced Strategy",
                "Offensive Strategy",
                "Defensive Strategy",
                "Reduce Turnovers",
                "Improve Rebounding"
            ]
        )

        if team_id == opponent_id:

            st.warning("Please select two different teams.")

        else:

            comparison = get_data(f"""
                SELECT
                    team_name,
                    COUNT(*) AS games,
                    ROUND(AVG(points), 2) AS ppg,
                    ROUND(AVG(rebounds), 2) AS rpg,
                    ROUND(AVG(assists), 2) AS apg,
                    ROUND(AVG(turnovers), 2) AS turnovers,
                    ROUND(
                        100 * SUM(fgm) /
                        NULLIF(SUM(fga), 0), 2
                    ) AS fg_pct,
                    ROUND(
                        100 * SUM(three_made) /
                        NULLIF(SUM(three_attempted), 0), 2
                    ) AS three_pct
                FROM (
                    SELECT
                        t.team_name,
                        s.game_id,
                        SUM(s.points) AS points,
                        SUM(s.rebounds) AS rebounds,
                        SUM(s.assists) AS assists,
                        SUM(s.turnovers) AS turnovers,
                        SUM(s.field_goals_made) AS fgm,
                        SUM(s.field_goals_attempted) AS fga,
                        SUM(s.threes_made) AS three_made,
                        SUM(s.threes_attempted) AS three_attempted
                    FROM player_game_stats s
                    JOIN teams t
                        ON s.team_id = t.team_id
                    WHERE s.team_id IN (
                        {team_id}, {opponent_id}
                    )
                    AND s.minutes_played > 0
                    GROUP BY t.team_name, s.game_id
                )
                GROUP BY team_name
            """)

            st.subheader("Team Comparison")

            st.dataframe(
                comparison,
                hide_index=True
            )

            if len(comparison) < 2:

                st.warning(
                    "Insufficient statistics for comparison."
                )

            else:

                key_players = get_data(f"""
                    SELECT
                        t.team_name,
                        p.player_name,
                        COUNT(DISTINCT s.game_id) AS games,
                        ROUND(AVG(s.points), 2) AS ppg,
                        ROUND(AVG(s.rebounds), 2) AS rpg,
                        ROUND(AVG(s.assists), 2) AS apg,
                        ROUND(AVG(s.turnovers), 2) AS turnovers
                    FROM player_game_stats s
                    JOIN players p
                        ON s.player_id = p.player_id
                    JOIN teams t
                        ON s.team_id = t.team_id
                    WHERE s.team_id IN (
                        {team_id}, {opponent_id}
                    )
                    AND s.minutes_played > 0
                    GROUP BY
                        t.team_name,
                        p.player_id,
                        p.player_name
                    ORDER BY t.team_name, ppg DESC
                """)

                if st.button("Generate Tactical Plan"):

                    with st.spinner(
                        "Generating coaching strategy..."
                    ):

                        client = genai.Client(
                            api_key=os.getenv("GEMINI_API_KEY")
                        )

                        prompt = f"""
                        You are CourtIQ, an NBA coaching
                        analytics assistant.

                        Our team: {team_name}
                        Opponent: {opponent_name}

                        Coaching objective: {objective}

                        Team statistics:
                        {comparison.to_string(index=False)}

                        Player statistics:
                        {key_players.to_string(index=False)}

                        Generate a tactical game plan:

                        1. Matchup overview
                        2. Offensive strategy
                        3. Defensive strategy
                        4. Key opponent players to monitor
                        5. Recommended coaching adjustments

                        Use only the supplied statistics.
                        Explain missing information.
                        Do not invent defensive statistics,
                        injuries, lineups or game results.
                        Present strategies as suggestions,
                        not guaranteed outcomes.

                        Use simple professional language.
                        """

                        response = client.models.generate_content(
                            model="gemini-3.5-flash-lite",
                            contents=prompt
                        )

                        st.subheader("AI Tactical Game Plan")

                        st.markdown(response.text)
                        st.session_state["tactical_report"] = response.text
                        st.session_state["tactical_context"] = (
                            team_id, opponent_id, objective
                        )

    
        if st.session_state.get("tactical_context") == (
            team_id, opponent_id, objective
        ):

            st.divider()

            st.subheader("Save Tactical Plan")

            with st.form("save_plan_form"):

                title = st.text_input(
                    "Plan Title",
                    max_chars=100
                )

                problem = st.text_area(
                    "Problem Identified",
                    max_chars=300
                )

                recommendation = st.text_area(
                    "Recommendation Summary",
                    max_chars=500
                )

                submitted = st.form_submit_button(
                    "Save Plan to Oracle"
                )

                if submitted:

                    if not all([
                        title.strip(),
                        problem.strip(),
                        recommendation.strip()
                    ]):

                        st.warning("Complete all fields.")

                    elif any([
                        len(title.encode("utf-8")) > 100,
                        len(problem.encode("utf-8")) > 300,
                        len(recommendation.encode("utf-8")) > 500
                    ]):

                        st.warning("Please shorten the text.")

                    else:

                        save_tactical_plan(
                            team_id,
                            title,
                            problem,
                            recommendation
                        )

                        st.success(
                            "Tactical plan saved to Oracle!"
                        )

            with st.expander("View Generated AI Report"):
                st.markdown(
                    st.session_state["tactical_report"]
                )

            st.download_button(
                "Download Full AI Report",
            st.session_state["tactical_report"],
                file_name="tactical_report.txt"
            )

    except Exception as e:
        st.error(str(e))


elif page == "Performance Alerts":

    st.title("🏀 Performance Alerts")

    st.write(
        "Identify players who may require coaching attention."
    )

    try:
        teams = get_data("""
            SELECT team_id, team_name
            FROM teams
            ORDER BY team_name
        """)

        selected = st.selectbox(
            "Select an NBA team",
            teams.index,
            format_func=lambda i: teams.loc[i, "TEAM_NAME"]
        )

        team_id = int(teams.loc[selected, "TEAM_ID"])
        team_name = teams.loc[selected, "TEAM_NAME"]

        data = get_data(f"""
            SELECT
                p.player_name AS player,
                COUNT(DISTINCT s.game_id) AS games,
                ROUND(AVG(s.points), 2) AS ppg,
                ROUND(AVG(s.turnovers), 2) AS turnovers,
                ROUND(AVG(s.minutes_played), 2) AS minutes,
                ROUND(
                    AVG(s.field_goals_attempted), 2
                ) AS fga,
                ROUND(
                    100 * SUM(s.field_goals_made) /
                    NULLIF(SUM(s.field_goals_attempted), 0),
                    2
                ) AS fg_pct
            FROM player_game_stats s
            JOIN players p
                ON s.player_id = p.player_id
            WHERE s.team_id = {team_id}
            AND s.minutes_played > 0
            GROUP BY p.player_id, p.player_name
            HAVING COUNT(DISTINCT s.game_id) >= 10
        """)

        turnovers = data[
            data["TURNOVERS"] >= 3
        ]

        workload = data[
            data["MINUTES"] >= 35
        ]

        shooting = data[
            (data["FG_PCT"] < 40) &
            (data["FGA"] >= 8)
        ]

        st.subheader(team_name)

        c1, c2, c3 = st.columns(3)

        c1.metric("Turnover Alerts", len(turnovers))
        c2.metric("Playing Time Alerts", len(workload))
        c3.metric("Shooting Alerts", len(shooting))

        st.divider()

        st.subheader("High Turnovers")

        if turnovers.empty:
            st.success("No high turnover alerts.")
        else:
            st.warning("Players with high turnovers.")
            st.dataframe(turnovers, hide_index=True)

        st.subheader("High Playing Time")

        if workload.empty:
            st.success("No high playing time alerts.")
        else:
            st.warning("Review player workload.")
            st.dataframe(workload, hide_index=True)

        st.subheader("Low Shooting Efficiency")

        if shooting.empty:
            st.success("No shooting efficiency alerts.")
        else:
            st.warning("Review shooting performance.")
            st.dataframe(shooting, hide_index=True)

        total = (
            len(turnovers) +
            len(workload) +
            len(shooting)
        )

        if total > 0:
            
            if st.button("Save Alerts to Oracle"):

                saved = 0

                for _, row in turnovers.iterrows():

                    message = (
                        f"{row['PLAYER']} averages "
                        f"{row['TURNOVERS']} turnovers per game."
                    )

                    if save_performance_alert(
                        team_id, "High Turnovers", message
                    ):
                        saved += 1

                for _, row in workload.iterrows():

                    message = (
                        f"{row['PLAYER']} averages "
                        f"{row['MINUTES']} minutes per game."
                    )

                    if save_performance_alert(
                        team_id, "High Playing Time", message
                    ):
                        saved += 1

                for _, row in shooting.iterrows():

                    message = (
                        f"{row['PLAYER']} has a field goal "
                        f"percentage of {row['FG_PCT']}%."
                    )

                    if save_performance_alert(
                        team_id, "Low Shooting Efficiency", message
                    ):
                        saved += 1

                if saved > 0:
                    st.success(
                        f"{saved} alerts saved to Oracle!"
                    )
                else:
                    st.info("These alerts are already saved.")

            if st.button("Generate AI Recommendations"):

                with st.spinner("Analyzing alerts..."):

                    client = genai.Client(
                        api_key=os.getenv("GEMINI_API_KEY")
                    )

                    prompt = f"""
                    You are CourtIQ, an NBA analytics
                    and coaching assistant.

                    Team: {team_name}

                    High turnover alerts:
                    {turnovers.to_string(index=False)}

                    High playing time alerts:
                    {workload.to_string(index=False)}

                    Low shooting efficiency alerts:
                    {shooting.to_string(index=False)}

                    Explain each performance concern
                    and suggest practical coaching
                    adjustments.

                    These alerts are screening indicators,
                    not confirmed performance problems.

                    Do not diagnose injuries or fatigue.
                    Do not invent statistics.
                    Use simple professional language.
                    """

                    response = client.models.generate_content(
                        model="gemini-3.5-flash-lite",
                        contents=prompt
                    )

                    st.subheader("AI Alert Recommendations")
                    st.markdown(response.text)

        else:
            st.success("No alerts detected.")

    except Exception as e:
        st.error(str(e))



elif page == "AI Assistant":

    st.title("🏀 CourtIQ AI Assistant")

    st.write(
        "Ask questions about NBA players, teams and performance."
    )

    try:
        teams = get_data("""
            SELECT team_id, team_name
            FROM teams
            ORDER BY team_name
        """)

        selected = st.selectbox(
            "Select the team you want to discuss",
            teams.index,
            format_func=lambda i: teams.loc[i, "TEAM_NAME"]
        )

        team_id = int(teams.loc[selected, "TEAM_ID"])
        team_name = teams.loc[selected, "TEAM_NAME"]

        data = get_data(f"""
            SELECT
                p.player_name AS player,
                COUNT(DISTINCT s.game_id) AS games,
                SUM(s.points) AS total_points,
                SUM(s.rebounds) AS total_rebounds,
                SUM(s.assists) AS total_assists,
                SUM(s.turnovers) AS total_turnovers,
                ROUND(AVG(s.points), 2) AS ppg,
                ROUND(AVG(s.rebounds), 2) AS rpg,
                ROUND(AVG(s.assists), 2) AS apg,
                ROUND(AVG(s.turnovers), 2) AS turnovers,
                ROUND(AVG(s.minutes_played), 2) AS minutes,
                ROUND(
                    100 * SUM(s.field_goals_made) /
                    NULLIF(SUM(s.field_goals_attempted), 0),
                    2
                ) AS fg_pct,
                ROUND(
                    100 * SUM(s.threes_made) /
                    NULLIF(SUM(s.threes_attempted), 0),
                    2
                ) AS three_pct
            FROM player_game_stats s
            JOIN players p
                ON s.player_id = p.player_id
            WHERE s.team_id = {team_id}
            AND s.minutes_played > 0
            GROUP BY p.player_id, p.player_name
            ORDER BY ppg DESC
        """)

        st.caption(f"Database context: {team_name}")

        st.caption(
            "Supports overall statistics and the last "
            "5, 10 and 20 recorded team games."
        )

        if "chat_team" not in st.session_state:
            st.session_state.chat_team = team_id

        if "messages" not in st.session_state:
            st.session_state.messages = []

        if st.session_state.chat_team != team_id:
            st.session_state.messages = []
            st.session_state.chat_team = team_id

        if st.button("Clear Conversation"):
            st.session_state.messages = []

        for message in st.session_state.messages:

            with st.chat_message(message["role"]):
                st.markdown(message["content"])

        question = st.chat_input(
            "Ask CourtIQ a basketball question..."
        )

        if question:

            st.session_state.messages.append({
                "role": "user",
                "content": question
            })

            with st.chat_message("user"):
                st.markdown(question)

            with st.chat_message("assistant"):

                with st.spinner("Analyzing Oracle statistics..."):

                    last_5 = get_recent_stats(team_id, 5)
                    last_10 = get_recent_stats(team_id, 10)
                    last_20 = get_recent_stats(team_id, 20)

                    client = genai.Client(
                        api_key=os.getenv("GEMINI_API_KEY")
                    )

                    history = "\n".join(
                        m["role"] + ": " + m["content"]
                        for m in st.session_state.messages[-6:]
                    )

                    prompt = f"""
                    You are CourtIQ, an NBA basketball
                    analytics and coaching assistant.

                    Selected team: {team_name}

                    Overall recorded statistics:
                    {data.to_string(index=False)}

                    Last 5 recorded team games:
                    {last_5.to_string(index=False)}

                    Last 10 recorded team games:
                    {last_10.to_string(index=False)}

                    Last 20 recorded team games:
                    {last_20.to_string(index=False)}

                    Recent conversation:
                    {history}

                    User question:
                    {question}

                    Instructions:

                    Use only the supplied Oracle statistics.

                    Distinguish totals from per-game averages.

                    For total points, use TOTAL_POINTS.
                    For total rebounds, use TOTAL_REBOUNDS.
                    For total assists, use TOTAL_ASSISTS.
                    For total turnovers, use TOTAL_TURNOVERS.

                    For averages, use PPG, RPG, APG
                    and TURNOVERS.

                    If a question is ambiguous,
                    explain both total and average results.

                    Use the correct recent-game dataset
                    when a period is requested.

                    Recent games mean the team's latest
                    recorded games, not each player's
                    latest individual appearances.

                    State the number of games each player
                    actually participated in.

                    These are historical records,
                    not live NBA statistics.

                    Do not invent injuries, game results,
                    player information or statistics.

                    If information is unavailable,
                    clearly explain the limitation.

                    Answer the user's question directly first.

For ranking questions, sort results from highest
to lowest using the requested statistic.

Only display the top 3 players unless the user
requests a complete list.

Always verify numerical comparisons using the
supplied database statistics.

Keep answers clear and concise.
                    """

                    response = client.models.generate_content(
                        model="gemini-3.5-flash-lite",
                        contents=prompt
                    )

                    answer = response.text

                    st.markdown(answer)

                    st.session_state.messages.append({
                        "role": "assistant",
                        "content": answer
                    })

    except Exception as e:
        st.error(str(e))



elif page == "Game Predictions":

    st.title("🏀 Game Predictions")

    st.write(
        "Estimate next-game scoring using historical NBA statistics."
    )

    try:
        teams = get_data("""
            SELECT team_id, team_name
            FROM teams
            ORDER BY team_name
        """)

        selected = st.selectbox(
            "Select an NBA team",
            teams.index,
            format_func=lambda i: teams.loc[i, "TEAM_NAME"]
        )

        team_id = int(teams.loc[selected, "TEAM_ID"])
        team_name = teams.loc[selected, "TEAM_NAME"]

        if st.button("Generate Prediction"):

            with st.spinner("Calculating prediction..."):

                prediction = run_plsql(
                    "COURTIQ_PREDICTION.PREDICT_TEAM",
                    [team_id]
                )

                comparison = run_plsql(
                    "COURTIQ_PREDICTION.COMPARE_METHODS"
                )

                st.subheader("Prediction Result")

                st.code(prediction, language="text")

                st.subheader("Prediction Method Comparison")

                st.code(comparison, language="text")

                client = genai.Client(
                    api_key=os.getenv("GEMINI_API_KEY")
                )

                prompt = f"""
                You are CourtIQ, an NBA analytics assistant.

                Selected team: {team_name}

                Oracle PL/SQL prediction:
                {prediction}

                Prediction method comparison:
                {comparison}

                Explain:

                1. The predicted points.
                2. The selected prediction method.
                3. The meaning of Mean Absolute Error.
                4. The difference between the two methods.
                5. How coaches can use this information.

                Do not change the calculated values.
                Do not invent missing statistics.
                Do not treat MAE as a confidence interval.
                Explain that predictions are estimates
                and not guaranteed results.

                Use simple professional language.
                """

                response = client.models.generate_content(
                    model="gemini-3.5-flash-lite",
                    contents=prompt
                )

                st.subheader("AI Prediction Explanation")

                st.markdown(response.text)

        st.caption(
            "Predictions are historical estimates, "
            "not guaranteed game outcomes."
        )

    except Exception as e:
        st.error(str(e))



elif page == "Saved Records":

    st.title("📁 Saved Records")

    st.write(
        "View tactical plans and performance alerts "
        "stored in the Oracle database."
    )

    try:
        teams = get_data("""
            SELECT team_id, team_name
            FROM teams
            ORDER BY team_name
        """)

        selected = st.selectbox(
            "Select an NBA team",
            teams.index,
            format_func=lambda i: teams.loc[i, "TEAM_NAME"]
        )

        team_id = int(teams.loc[selected, "TEAM_ID"])

        plans = get_data(f"""
            SELECT
                p.plan_id,
                t.team_name,
                u.username AS coach,
                p.plan_title,
                p.problem_identified,
                p.recommendation,
                p.plan_status,
                p.created_date
            FROM tactical_plans p
            JOIN teams t
                ON p.team_id = t.team_id
            JOIN app_users u
                ON p.coach_id = u.user_id
            WHERE p.team_id = {team_id}
            ORDER BY p.plan_id DESC
        """)

        alerts = get_data(f"""
            SELECT
                a.alert_id,
                t.team_name,
                a.alert_type,
                a.alert_message,
                a.alert_status,
                a.created_date
            FROM performance_alerts a
            JOIN teams t
                ON a.team_id = t.team_id
            WHERE a.team_id = {team_id}
            ORDER BY a.alert_id DESC
        """)

        c1, c2 = st.columns(2)

        c1.metric("Saved Tactical Plans", len(plans))

        c2.metric("Saved Performance Alerts", len(alerts))

        tab1, tab2 = st.tabs([
            "Tactical Plans",
            "Performance Alerts"
        ])

        with tab1:

            if plans.empty:

                st.info("No saved tactical plans.")

            else:

                st.dataframe(
                    plans,
                    hide_index=True
                )

        with tab2:

            if alerts.empty:

                st.info("No saved performance alerts.")

            else:

                st.dataframe(
                    alerts,
                    hide_index=True
                )

    except Exception as e:
        st.error(str(e))
