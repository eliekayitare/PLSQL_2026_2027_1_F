
import oracledb
import threading

from flask import current_app


# One connection per authenticated web session.
_connections = {}
_connections_lock = threading.RLock()


def create_connection():
    config = current_app.config

    if not config.get("DB_PASSWORD"):
        raise RuntimeError("Oracle database password is not configured.")

    return oracledb.connect(
        user=config["DB_USER"],
        password=config["DB_PASSWORD"],
        dsn=config["DB_DSN"]
    )


def store_connection(token, connection):
    with _connections_lock:
        _connections[token] = connection


def get_connection(token):
    with _connections_lock:
        connection = _connections.get(token)

        if connection is None:
            return None

        if connection.is_healthy() is False:
            _connections.pop(token, None)
            try:
                connection.close()
            except Exception:
                pass
            return None

        return connection


def close_connection(token, logout=True):
    with _connections_lock:
        connection = _connections.pop(token, None)

    if connection is None:
        return

    try:
        if logout and connection.is_healthy():
            with connection.cursor() as cursor:
                cursor.callproc("LG_ACCESS_PKG.LOGOUT")
    finally:
        connection.close()
