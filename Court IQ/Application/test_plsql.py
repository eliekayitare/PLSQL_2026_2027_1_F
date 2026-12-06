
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

    cursor.callproc("DBMS_OUTPUT.ENABLE")

    cursor.callproc(
        "COURTIQ_ANALYTICS.SHOW_TOP_SCORERS"
    )

    line = cursor.var(str, size=32767)
    status = cursor.var(int)

    print("PL/SQL PACKAGE EXECUTION")
    print("-" * 50)

    while True:

        cursor.callproc(
            "DBMS_OUTPUT.GET_LINE",
            [line, status]
        )

        if status.getvalue() != 0:
            break

        print(line.getvalue())

    print("\nPL/SQL EXECUTION SUCCESSFUL!")

    cursor.close()
    connection.close()

except Exception as e:
    print("Error:", e)
