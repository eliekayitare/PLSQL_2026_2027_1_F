"""Static SQL checks (no database needed): every table and alias.column used by the application's SQL must exist in
tests/schema_columns.json, which was extracted from YOUR schema_export.txt. This catches typos in column names."""
import json
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
SCHEMA = {k.lower(): {c.lower() for c in v} for k, v in json.load(open(os.path.join(HERE, "schema_columns.json"))).items()}
SCHEMA["latest"] = SCHEMA["risk_assessments"] | {"rn"}          # CTE over RISK_ASSESSMENTS + ROW_NUMBER
_TABLE = re.compile(r"\b(?:FROM|JOIN|UPDATE|INTO)\s+([a-z_][a-z0-9_]*)(?:\s+(?:AS\s+)?([a-z][a-z0-9_]{0,3}))?\b", re.I)
_KEYWORDS = {"where", "on", "join", "left", "inner", "set", "values", "select", "order", "group", "fetch", "offset", "and", "or", "using", "dual"}
_REF = re.compile(r"\b([a-z][a-z0-9_]{0,3})\.([a-z_][a-z0-9_]*)\b", re.I)


_INSERT = re.compile(r"INSERT\s+INTO\s+([a-z_][a-z0-9_]*)\s*\(([^)]*)\)", re.I)
_SET = re.compile(r"UPDATE\s+([a-z_][a-z0-9_]*)(?:\s+[a-z]{1,3})?\s+SET\s+(.*?)(?:\s+WHERE\b|$)", re.I | re.S)


def _bare_columns(sql):
    """INSERT column lists and UPDATE ... SET targets (these use plain column names, no alias)."""
    out = []
    for table, cols in _INSERT.findall(sql):
        out += [(table.lower(), c.strip().lower()) for c in cols.split(",") if c.strip()]
    for table, body in _SET.findall(sql):
        for m in re.finditer(r"(?:^|,)\s*(?:[a-z]{1,3}\.)?([a-z_][a-z0-9_]*)\s*=", body, re.I):
            out.append((table.lower(), m.group(1).lower()))
    return out


def check(sql):
    """Returns a list of problems found in one SQL statement."""
    s = re.sub(r"'[^']*'", "''", sql)
    problems, aliases = [], {}
    for table, alias in _TABLE.findall(s):
        t = table.lower()
        if t in ("dual",):
            continue
        if t not in SCHEMA:
            problems.append(f"unknown table {table}")
            continue
        aliases.setdefault(t, set()).add(t)
        if alias and alias.lower() not in _KEYWORDS:
            aliases.setdefault(alias.lower(), set()).add(t)
    for alias, col in _REF.findall(s):
        a, c = alias.lower(), col.lower()
        if a not in aliases:
            continue    # e.g. a column of a subquery alias or a string such as 'YYYY.MM'
        if not any(c in SCHEMA[t] or c == "*" for t in aliases[a]):
            problems.append(f"{alias}.{col} not a column of {sorted(aliases[a])}")
    for table, col in _bare_columns(s):
        if table in SCHEMA and col not in SCHEMA[table]:
            problems.append(f"{table}.{col} (INSERT/SET column) not found")
    return problems
