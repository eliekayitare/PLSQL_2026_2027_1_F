
import oracledb
import getpass

username = "LOANGUARD_APP"
password = getpass.getpass("Enter LOANGUARD_APP password: ")

try:
    connection = oracledb.connect(
        user=username,
        password=password,
        dsn="lionel:1521/orclpdb"
    )

    cursor = connection.cursor()
    cursor.execute("SELECT USER, SYS_CONTEXT('USERENV', 'SERVICE_NAME') FROM DUAL")

    result = cursor.fetchone()

    print("Connection successful!")
    print("Connected user:", result[0])
    print("Database service:", result[1])

    cursor.close()
    connection.close()

except oracledb.Error as error:
    print("Connection failed:")
    print(error)
