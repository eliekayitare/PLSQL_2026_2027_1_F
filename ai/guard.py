"""Safety guard for SQL written by the AI model (Phase 10).

The model's SQL is never trusted. Before it reaches Oracle it must be:
    * ONE statement, a SELECT (or WITH ... SELECT), with no comments
    * reading ONLY the V_AI_* views (CTE names defined in the query are allowed)
    * free of anything that writes, changes or calls code:
      INSERT, UPDATE, DELETE, MERGE, DROP, ALTER, CREATE, GRANT, TRUNCATE,
      EXECUTE, BEGIN, DECLARE, CALL, COMMIT, LOCK, FOR UPDATE, DBMS_*, UTL_*,
      database links (@)
Words inside quoted strings ('Real Betis', 'Delete FC') are ignored by the
keyword check, so a team name can never trigger or hide a keyword.

This is layer 1 of 3. Even if the guard were wrong, AI_READER can read
nothing but V_AI_* and change nothing (layer 2: privileges), and every
query runs in a READ ONLY transaction (layer 3). tests/test_ai_guard.py
checks layers 1 and 2.
"""

from __future__ import annotations

import re
from dataclasses import dataclass

ALLOWED_VIEWS = frozenset({
    "V_AI_MATCH_RESULTS", "V_AI_LEAGUE_TABLE", "V_AI_TEAM_FORM", "V_AI_HOME_ADVANTAGE",
    "V_AI_REFEREE_STATS", "V_AI_TEAM_DISCIPLINE", "V_AI_PLAYER_SEASON_STATS",
})

FORBIDDEN = re.compile(
    r"\b(INSERT|UPDATE|DELETE|MERGE|UPSERT|DROP|ALTER|CREATE|REPLACE\s+INTO|GRANT|REVOKE|TRUNCATE|RENAME|"
    r"EXEC|EXECUTE|BEGIN|DECLARE|CALL|COMMIT|ROLLBACK|SAVEPOINT|LOCK|DBMS_\w*|UTL_\w*|SYS_CONTEXT)\b"
    r"|\bFOR\s+UPDATE\b|@",
    re.IGNORECASE,
)


class SqlRejected(ValueError):
    """The model's SQL broke a safety rule; the message says which."""


@dataclass(frozen=True)
class CheckedSql:
    sql: str                 # exactly what will be executed
    views: tuple[str, ...]   # the V_AI_* views it reads


def _strip_strings(sql: str) -> str:
    """Replace every quoted string by '' so its words are not seen as SQL."""
    return re.sub(r"'(?:[^']|'')*'", "''", sql)


def extract_sql(model_text: str) -> str:
    """Pull the SQL out of a model reply: prefer a ```sql block, else the text
    from the first SELECT/WITH. Trailing semicolons are removed (Oracle's
    Python driver refuses them)."""
    fence = re.search(r"```(?:sql)?\s*(.*?)```", model_text, re.IGNORECASE | re.DOTALL)
    text = fence.group(1) if fence else model_text
    start = re.search(r"\b(SELECT|WITH)\b", text, re.IGNORECASE)
    if start is None:
        raise SqlRejected("the model did not return a SELECT statement")
    return text[start.start():].strip().rstrip(";").strip()


def check_sql(sql: str) -> CheckedSql:
    """Return the SQL if it is safe, else raise SqlRejected with the reason."""
    sql = sql.strip()
    bare = _strip_strings(sql)
    if "'" in bare.replace("''", ""):
        raise SqlRejected("unbalanced quote")
    if "--" in bare or "/*" in bare:
        raise SqlRejected("comments are not allowed")
    if ";" in bare:
        raise SqlRejected("only ONE statement is allowed")
    if not re.match(r"^(SELECT|WITH)\b", bare, re.IGNORECASE):
        raise SqlRejected("only SELECT queries are allowed")
    bad = FORBIDDEN.search(bare)
    if bad:
        raise SqlRejected(f"forbidden keyword: {bad.group(0).upper()}")

    # EXTRACT(YEAR FROM d) / TRIM(x FROM y) use FROM without reading a table
    bare = re.sub(r"\b(EXTRACT|TRIM)\s*\([^()]*\)", r"\1()", bare, flags=re.IGNORECASE)

    # every name after FROM / JOIN must be a V_AI_* view or a CTE of this query
    ctes = {m.upper() for m in re.findall(r"(?:\bWITH\b|,)\s*([A-Za-z_][A-Za-z0-9_]*)\s+AS\s*\(", bare, re.IGNORECASE)}
    sources = re.findall(r"\b(?:FROM|JOIN)\s+((?:\"?[A-Za-z_][\w$#]*\"?\s*\.\s*)?\"?[A-Za-z_][\w$#]*\"?|\()",
                         bare, re.IGNORECASE)
    views = []
    for src in sources:
        if src == "(":                                   # a subquery: its own FROM is checked too
            continue
        name = src.replace('"', "").replace(" ", "").upper()
        if "." in name:
            owner, name = name.split(".", 1)
            if owner != "TACTICAL_ADMIN":
                raise SqlRejected(f"only TACTICAL_ADMIN views may be read, not {owner}.{name}")
        if name in ctes:
            continue
        if name not in ALLOWED_VIEWS:
            raise SqlRejected(f"{name} is not one of the views the assistant may read")
        views.append(name)
    # comma joins: FROM a, b  -> check every listed name
    for listed in re.findall(r"\bFROM\s+([A-Za-z_][\w.\"]*\s*(?:[A-Za-z_]\w*)?\s*(?:,\s*[A-Za-z_][\w.\"]*\s*(?:[A-Za-z_]\w*)?\s*)+)",
                             bare, re.IGNORECASE):
        for part in listed.split(",")[1:]:
            name = part.strip().split()[0].replace('"', "").upper().split(".")[-1]
            if name not in ALLOWED_VIEWS and name not in ctes:
                raise SqlRejected(f"{name} is not one of the views the assistant may read")
            views.append(name)
    if not views:
        raise SqlRejected("the query must read at least one V_AI_* view")
    return CheckedSql(sql=sql, views=tuple(dict.fromkeys(views)))
