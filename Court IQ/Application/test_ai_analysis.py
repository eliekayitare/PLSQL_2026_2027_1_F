
import os
import oracledb
from dotenv import load_dotenv
from google import genai

load_dotenv()

try:
    connection = oracledb.connect(
        user=os.getenv("DB_USER"),
        password=os.getenv("DB_PASSWORD"),
        dsn=os.getenv("DB_DSN")
    )

    cursor = connection.cursor()

    cursor.execute("""
        SELECT
            p.player_name,
            COUNT(DISTINCT s.game_id) AS games,
            ROUND(AVG(s.points), 2) AS avg_points,
            ROUND(AVG(s.rebounds), 2) AS avg_rebounds,
            ROUND(AVG(s.assists), 2) AS avg_assists,
            ROUND(AVG(s.turnovers), 2) AS avg_turnovers
        FROM players p
        JOIN player_game_stats s
            ON p.player_id = s.player_id
        WHERE s.minutes_played > 0
        GROUP BY p.player_id, p.player_name
        HAVING COUNT(DISTINCT s.game_id) >= 10
        ORDER BY avg_points DESC
        FETCH FIRST 10 ROWS ONLY
    """)

    players = cursor.fetchall()

    columns = [col[0] for col in cursor.description]

    data = ""

    print("NBA PLAYER STATISTICS")
    print("-" * 50)

    for player in players:
        record = dict(zip(columns, player))
        print(record)
        data += str(record) + "\n"

    cursor.close()
    connection.close()

    if not players:
        raise ValueError("No matching player data found.")

    client = genai.Client(
        api_key=os.getenv("GEMINI_API_KEY")
    )

    prompt = f"""
    You are CourtIQ, an NBA basketball analytics assistant.

    Here are the top 10 players by average points
    from our Oracle database:

    {data}

    Using only the supplied statistics:

    1. Identify the strongest scorers.
    2. Compare overall player performance.
    3. Identify possible weaknesses.
    4. Suggest three tactical recommendations.

    Explain your findings in simple language.
    Do not invent missing statistics.
    """

    response = client.models.generate_content(
        model="gemini-3.5-flash-lite",
        contents=prompt
    )

    print("\nCOURTIQ AI ANALYSIS")
    print("-" * 50)
    print(response.text)

except Exception as e:
    print("Error:", e)
