import oracledb
import getpass
import time

connection = None
cursor = None
logged_in = False

try:
    db_password = getpass.getpass("LOANGUARD_APP password: ")

    connection = oracledb.connect(
        user="LOANGUARD_APP",
        password=db_password,
        dsn="lionel:1521/orclpdb"
    )

    cursor = connection.cursor()
    connection.call_timeout = 60000

    username = input("LoanGuard username: ").strip()
    app_password = getpass.getpass("LoanGuard password: ")

    success = cursor.var(oracledb.DB_TYPE_NUMBER)
    message = cursor.var(str, size=4000)

    print("\nSTEP 1: Authenticating...", flush=True)

    cursor.callproc(
        "MACOL.LG_ACCESS_PKG.LOGIN",
        [username, app_password, success, message]
    )

    print("Login:", success.getvalue(), message.getvalue(), flush=True)

    if success.getvalue() != 1:
        raise Exception("LoanGuard authentication failed.")

    logged_in = True

    print("\nSTEP 2: Retrieving approved dataset context...", flush=True)

    context = cursor.var(oracledb.DB_TYPE_CLOB)

    start = time.perf_counter()

    cursor.callproc(
        "MACOL.LG_AI_QUERY_PKG.GET_CONTEXT",
        [context]
    )

    context_text = context.getvalue().read()

    print("Context retrieved successfully.", flush=True)
    print("Context length:", len(context_text), "characters", flush=True)
    print("Elapsed:", round(time.perf_counter() - start, 2), "seconds", flush=True)

    print("\nSTEP 3: Context preview", flush=True)
    print(context_text[:1000], flush=True)

except Exception as error:
    print("\nERROR:", str(error), flush=True)

finally:
    if cursor and logged_in:
        try:
            print("\nSTEP 4: Logging out...", flush=True)

            logout_message = cursor.var(str, size=4000)

            cursor.callproc("MACOL.LG_ACCESS_PKG.LOGOUT")

            print("Logout successful.", flush=True)

        except Exception as logout_error:
            print("Logout error:", str(logout_error), flush=True)

    if cursor:
        cursor.close()

    if connection:
        connection.close()

    print("\nConnection closed.", flush=True)