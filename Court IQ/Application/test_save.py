
import os
import oracledb
from dotenv import load_dotenv

load_dotenv()

try:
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
                    1,
                    "CourtIQ Test Tactical Plan",
                    "High turnovers per game",
                    "Improve passing and ball security."
                ]
            )

            print("TACTICAL PLAN CREATED SUCCESSFULLY!")

            cursor.callproc(
                "COURTIQ_RULES.LOGIN_USER",
                ["analyst1"]
            )

            cursor.callproc(
                "COURTIQ_RULES.CREATE_ALERT",
                [
                    1,
                    "High Turnovers",
                    "Review player turnovers and ball security."
                ]
            )

            print("PERFORMANCE ALERT CREATED SUCCESSFULLY!")

            connection.commit()

            print("ALL CHANGES SAVED TO ORACLE!")

except Exception as e:
    print("Error:", e)
