
import oracledb
from getpass import getpass

print("COURTIQ DATABASE CONNECTION TEST")

password = getpass("Enter COURTIQ password: ")

try:
    connection = oracledb.connect(
        user="COURTIQ",
        password=password,
        host="localhost",
        port=1521,
        service_name="XEPDB1"
    )

    print("Connected to CourtIQ successfully!")

    cursor = connection.cursor()

    cursor.execute("""
        SELECT team_name, avg_points
        FROM v_team_performance
        ORDER BY avg_points DESC
        FETCH FIRST 5 ROWS ONLY
    """)

    print("\nTOP 5 NBA TEAMS BY AVERAGE POINTS")

    for team_name, avg_points in cursor:
        print(f"{team_name}: {avg_points} points")

    cursor.close()
    connection.close()

except oracledb.Error as error:
    print("Database connection failed.")
    print(error)
