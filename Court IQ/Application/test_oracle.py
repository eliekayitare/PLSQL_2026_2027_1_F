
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

    print("ORACLE CONNECTION SUCCESSFUL!")

    cursor = connection.cursor()

    cursor.execute("SELECT table_name FROM user_tables")

    print("\nCourtIQ tables:")

    for table in cursor:
        print(table[0])

    cursor.close()
    connection.close()

except Exception as e:
    print("Oracle connection failed.")
    print(e)
