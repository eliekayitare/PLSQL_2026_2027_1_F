"""
SQL*Plus fallback for python-oracledb on this Windows laptop.

Windows Application Control blocks the native ``oracledb`` extensions on some
Python installations.  The project only needs simple, read-only SELECTs for the
AI assistant, charts and report, so this module exposes a tiny part of the
python-oracledb API and runs the queries through SQL*Plus instead.

It is deliberately small and only supports the calls used by this project:
    connect(user=..., password=..., dsn=...)
    connection.cursor()
    cursor.execute(sql, params)
    cursor.fetchone()
    cursor.fetchall()
    cursor.description

Bulk DML (``executemany``) is not supported; the normal loader still requires a
working python-oracledb installation.
"""

from __future__ import annotations

import csv
import io
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path


class DatabaseError(Exception):
    """Same role as oracledb.DatabaseError for the calls used here."""


def _sqlplus_path() -> str:
    env_path = os.getenv("WLG_SQLPLUS")
    if env_path and Path(env_path).exists():
        return env_path

    found = shutil.which("sqlplus")
    if found:
        return found

    candidates = [
        r"C:\app\BELYSE\product\21c\dbhomeXE\bin\sqlplus.exe",
        r"C:\oracle\product\21c\dbhomeXE\bin\sqlplus.exe",
    ]
    for candidate in candidates:
        if Path(candidate).exists():
            return candidate

    raise DatabaseError(
        "sqlplus.exe was not found. Set WLG_SQLPLUS to the full path."
    )


def _literal(value) -> str:
    if value is None:
        return "NULL"
    if isinstance(value, bool):
        return "1" if value else "0"
    if isinstance(value, (int, float)):
        return str(value)
    text = str(value)
    if any(ord(ch) < 32 for ch in text):
        raise DatabaseError("Control characters are not allowed in SQL values.")
    return "'" + text.replace("'", "''") + "'"


def _bind(sql: str, params) -> str:
    if params is None:
        return sql
    if isinstance(params, dict):
        for key, value in params.items():
            sql = re.sub(
                rf":{re.escape(str(key))}\b",
                _literal(value),
                sql,
            )
        return sql

    values = list(params)
    index = 0

    def replace(_match):
        nonlocal index
        if index >= len(values):
            raise DatabaseError("Not enough bind values for the SQL statement.")
        value = values[index]
        index += 1
        return _literal(value)

    result = re.sub(r":[A-Za-z_][A-Za-z0-9_]*|:\d+", replace, sql)
    if index != len(values):
        raise DatabaseError(
            f"Too many bind values: SQL used {index}, received {len(values)}."
        )
    return result


def _script(body: str, csv_mode: bool) -> str:
    lines = [
        "SET DEFINE OFF",
        "SET FEEDBACK OFF",
        "SET PAGESIZE 0",
        "SET LINESIZE 32767",
        "SET SQLBLANKLINES ON",
        "SET SERVEROUTPUT ON SIZE UNLIMITED",
        "WHENEVER SQLERROR EXIT SQL.SQLCODE",
        "SET TRANSACTION READ ONLY;",
    ]
    if csv_mode:
        lines += [
            "SET MARKUP CSV ON DELIMITER , QUOTE ON",
            "SET HEADING ON",
        ]
    lines.append(body.rstrip())
    return "\n".join(lines) + "\n"


def _parse_csv(text: str):
    lines = [line for line in text.splitlines() if line.strip()]
    if not lines:
        return [], []

    reader = csv.reader(io.StringIO("\n".join(lines)))
    rows = list(reader)
    if not rows:
        return [], []

    headers = [str(h).strip().strip('"') for h in rows[0]]
    data = []
    for row in rows[1:]:
        if not row:
            continue
        values = []
        for raw in row:
            value = str(raw).strip()
            if value == "":
                values.append(None)
                continue
            try:
                values.append(int(value))
                continue
            except ValueError:
                pass
            try:
                values.append(float(value))
                continue
            except ValueError:
                values.append(value)
        data.append(tuple(values))
    return headers, data


class SqlPlusConnection:
    def __init__(self, user: str, password: str, dsn: str):
        self._connect_string = f"{user}/{password}@{dsn}"
        self._sqlplus = _sqlplus_path()

    def _run(self, script: str) -> str:
        fd, path = tempfile.mkstemp(prefix="wlg_sqlplus_", suffix=".sql")
        try:
            with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as handle:
                handle.write(script)
            proc = subprocess.run(
                [self._sqlplus, "-S", self._connect_string, "@" + path],
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=90,
            )
        finally:
            try:
                os.unlink(path)
            except OSError:
                pass

        output = (proc.stdout or "") + (proc.stderr or "")
        if proc.returncode != 0 or re.search(r"^(ORA-|SP2-)", output, re.MULTILINE):
            message = output.strip() or f"SQL*Plus failed with exit code {proc.returncode}."
            raise DatabaseError(message)
        return proc.stdout or ""

    def cursor(self):
        return SqlPlusCursor(self)

    def close(self):
        return None


class SqlPlusCursor:
    def __init__(self, connection: SqlPlusConnection):
        self.connection = connection
        self.description = None
        self._rows = []
        self._index = 0

    def execute(self, sql: str, params=None):
        text = sql.strip()
        upper = text.upper()

        if upper.startswith("SET TRANSACTION"):
            return None

        if upper.startswith("BEGIN"):
            body = _bind(text, params)
            script = _script(body + "\n/\nEXIT", csv_mode=False)
            self.connection._run(script)
            self.description = None
            self._rows = []
            self._index = 0
            return None

        if not (upper.startswith("SELECT") or upper.startswith("WITH")):
            raise DatabaseError(
                "The SQL*Plus fallback supports read-only SELECT statements "
                "and PL/SQL role checks only. Use python-oracledb for DML/ETL."
            )

        body = _bind(text.rstrip().rstrip(";"), params)
        script = _script(body + ";\nEXIT", csv_mode=True)
        output = self.connection._run(script)
        headers, rows = _parse_csv(output)
        self.description = [(header.lower(),) for header in headers]
        self._rows = rows
        self._index = 0
        return None

    def fetchone(self):
        if self._index >= len(self._rows):
            return None
        row = self._rows[self._index]
        self._index += 1
        return row

    def fetchall(self):
        rows = self._rows[self._index:]
        self._index = len(self._rows)
        return rows

    def close(self):
        return None


class _Facade:
    DatabaseError = DatabaseError

    @staticmethod
    def connect(user: str, password: str, dsn: str) -> SqlPlusConnection:
        return SqlPlusConnection(user, password, dsn)


oracledb = _Facade()

__all__ = ["oracledb", "DatabaseError", "SqlPlusConnection", "SqlPlusCursor"]
