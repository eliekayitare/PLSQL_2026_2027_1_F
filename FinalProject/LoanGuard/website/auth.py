
import secrets
import oracledb

from flask import current_app
from flask import session

from database import (
    create_connection,
    store_connection,
    get_connection,
    close_connection
)


def authenticate(username, password):
    connection = None

    try:
        connection = create_connection()

        with connection.cursor() as cursor:
            success = cursor.var(oracledb.NUMBER)
            message = cursor.var(oracledb.STRING, size=4000)

            cursor.callproc(
                "LG_ACCESS_PKG.LOGIN",
                [username, password, success, message]
            )

            authenticated = bool(success.getvalue())
            response_message = message.getvalue()

        if not authenticated:
            connection.close()
            return False, response_message or "Invalid login credentials."

        token = secrets.token_urlsafe(32)
        store_connection(token, connection)

        session.clear()
        session["oracle_token"] = token
        session["username"] = username

        return True, "Login successful."

    except Exception as e:
        current_app.logger.exception(
            "LoanGuard authentication error"
        )

        if connection is not None:
            try:
                connection.close()
            except Exception:
                pass

        return False, "Authentication failed. Check the application server logs."
def get_authenticated_connection():
    token = session.get("oracle_token")

    if not token:
        return None

    return get_connection(token)


def logout_user():
    token = session.get("oracle_token")

    if token:
        close_connection(token, logout=True)

    session.clear()
