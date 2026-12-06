
import os
import oracledb
from dotenv import load_dotenv

load_dotenv()

try:
    connection = oracledb.connect(
        user=os.getenv("DB_USER"),
        password=os.getenv("DB_PASSWORD"),
        dsn=os.getenv("DB_DSN")
    )

    cursor = connection.cursor()

    tables = [
        "TEAMS",
        "PLAYERS",
        "GAMES",
        "PLAYER_GAME_STATS",
        "CLEAN_NBA_STATS"
    ]

    for table in tables:
        print("\nTABLE:", table)

        cursor.execute(f"SELECT COUNT(*) FROM {table}")
        print("Total records:", cursor.fetchone()[0])

        cursor.execute(
            f"SELECT * FROM {table} WHERE ROWNUM <= 3"
        )

        print("Columns:")
        print([col[0] for col in cursor.description])

        print("Sample data:")

        for row in cursor:
            print(row)

    cursor.close()
    connection.close()

except Exception as e:
    print(e)
