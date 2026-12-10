#!/usr/bin/env python
"""
Generate docs/data_dictionary.md from Oracle metadata.

Usage:
    python scripts/data_dictionary.py
"""

import os
from pathlib import Path

from db import oracledb

DB_USER = os.getenv("WLG_DB_USER", "WATERLOSS_GUARD")
DB_PASS = os.getenv("WLG_DB_PASS", "WaterGuard#2026")
DB_DSN = os.getenv("WLG_DB_DSN", "localhost:1521/XEPDB1")

PROJECT = Path(__file__).resolve().parent.parent
OUT = PROJECT / "docs" / "data_dictionary.md"


def fetch(cur, sql, params=None):
    cur.execute(sql, params or [])
    cols = [d[0].lower() for d in cur.description]
    return [dict(zip(cols, row)) for row in cur.fetchall()]


def md(value):
    if value is None:
        return ""
    return str(value).replace("|", "\\|").replace("\n", " ")


def main():
    conn = oracledb.connect(user=DB_USER, password=DB_PASS, dsn=DB_DSN)
    cur = conn.cursor()

    tables = fetch(cur, """
        SELECT t.table_name, c.comments
          FROM user_tables t
          LEFT JOIN user_tab_comments c ON c.table_name = t.table_name
         ORDER BY t.table_name
    """)
    views = fetch(cur, """
        SELECT v.view_name, c.comments
          FROM user_views v
          LEFT JOIN user_tab_comments c ON c.table_name = v.view_name
         ORDER BY v.view_name
    """)
    triggers = fetch(cur, """
        SELECT trigger_name, trigger_type, triggering_event, status
          FROM user_triggers
         ORDER BY trigger_name
    """)
    packages = fetch(cur, """
        SELECT object_name, object_type, status
          FROM user_objects
         WHERE object_type IN ('PACKAGE', 'PACKAGE BODY')
         ORDER BY object_name, object_type
    """)
    fks = fetch(cur, """
        SELECT c.constraint_name, c.table_name AS child_table,
               cc.column_name AS child_column,
               rc.table_name AS parent_table,
               rcc.column_name AS parent_column,
               cc.position
          FROM user_constraints c
          JOIN user_cons_columns cc
            ON cc.owner = c.owner AND cc.constraint_name = c.constraint_name
          JOIN user_constraints rc
            ON rc.owner = c.r_owner AND rc.constraint_name = c.r_constraint_name
          JOIN user_cons_columns rcc
            ON rcc.owner = rc.owner AND rcc.constraint_name = rc.constraint_name
           AND rcc.position = cc.position
         WHERE c.constraint_type = 'R'
         ORDER BY c.table_name, c.constraint_name, cc.position
    """)

    lines = [
        "# WaterLossGuard - Data Dictionary",
        "",
        "Generated from Oracle metadata (`USER_TABLES`, `USER_TAB_COLUMNS`,",
        "`USER_CONSTRAINTS`, `USER_TRIGGERS`) for schema `WATERLOSS_GUARD`.",
        "",
        "## Entity relationship diagram",
        "",
        "```mermaid",
        "erDiagram",
    ]
    seen = set()
    for fk in fks:
        key = (fk["parent_table"], fk["child_table"], fk["constraint_name"])
        if key in seen:
            continue
        seen.add(key)
        lines.append(
            f'  {fk["parent_table"]} ||--o{{ {fk["child_table"]} : "{fk["constraint_name"]}"'
        )
    lines += ["```", "", "## Tables", ""]
    lines.append("| Table | Rows | Comment |")
    lines.append("|---|---:|---|")
    row_counts = {}
    for t in tables:
        try:
            cur.execute(f'SELECT COUNT(*) FROM "{t["table_name"]}"')
            row_counts[t["table_name"]] = cur.fetchone()[0]
        except Exception:
            row_counts[t["table_name"]] = "?"
    for t in tables:
        lines.append(
            f'| `{t["table_name"]}` | {row_counts[t["table_name"]]} | '
            f'{md(t["comments"])} |'
        )

    for t in tables:
        name = t["table_name"]
        cols = fetch(cur, """
            SELECT c.column_name, c.data_type, c.data_length, c.data_precision,
                   c.data_scale, c.nullable, c.data_default, c.column_id,
                   cc.comments
              FROM user_tab_columns c
              LEFT JOIN user_col_comments cc
                ON cc.table_name = c.table_name AND cc.column_name = c.column_name
             WHERE c.table_name = :1
             ORDER BY c.column_id
        """, [name])
        cons = fetch(cur, """
            SELECT c.constraint_name, c.constraint_type, c.search_condition,
                   c.r_constraint_name, cc.column_name, cc.position
              FROM user_constraints c
              JOIN user_cons_columns cc
                ON cc.owner = c.owner AND cc.constraint_name = c.constraint_name
             WHERE c.table_name = :1
             ORDER BY c.constraint_name, cc.position
        """, [name])
        grouped = {}
        for c in cons:
            g = grouped.setdefault(c["constraint_name"], {
                "type": c["constraint_type"],
                "condition": c["search_condition"],
                "r": c["r_constraint_name"],
                "cols": [],
            })
            g["cols"].append(c["column_name"])

        lines += ["", f"### `{name}`", ""]
        if t["comments"]:
            lines += [md(t["comments"]), ""]
        lines += [
            "| # | Column | Type | Null? | Default | Comment |",
            "|---:|---|---|---|---|---|",
        ]
        for c in cols:
            data_type = c["data_type"]
            if data_type in ("NUMBER", "FLOAT") and c["data_precision"]:
                data_type += f'({c["data_precision"]},{c["data_scale"] or 0})'
            elif data_type in ("VARCHAR2", "CHAR", "NVARCHAR2", "NCHAR"):
                data_type += f'({c["data_length"]})'
            default = "" if c["data_default"] is None else str(c["data_default"]).strip()
            lines.append(
                f'| {c["column_id"]} | `{c["column_name"]}` | {md(data_type)} | '
                f'{"Y" if c["nullable"] == "Y" else "N"} | {md(default)} | '
                f'{md(c["comments"])} |'
            )

        keys = {g["type"]: g for g in grouped.values()}
        bits = []
        if "P" in keys:
            bits.append("PK: " + ", ".join(f"`{x}`" for x in keys["P"]["cols"]))
        if "U" in keys:
            bits.append("UNIQUE: " + ", ".join(f"`{x}`" for x in keys["U"]["cols"]))
        for g in grouped.values():
            if g["type"] == "R":
                parent = next((f for f in fks
                               if f["constraint_name"] == g["r"]), None)
                if parent:
                    bits.append(
                        "FK: " + ", ".join(f"`{x}`" for x in g["cols"]) +
                        f" -> `{parent['parent_table']}`"
                    )
        if "C" in keys:
            bits.append("CHECK: " + md(keys["C"]["condition"]))
        if bits:
            lines += ["", "**Constraints:** " + "; ".join(bits)]
        lines.append("")

    lines += ["## Read-only analytical views", ""]
    lines += ["| View | Comment |", "|---|---|"]
    for v in views:
        lines.append(f'| `{v["view_name"]}` | {md(v["comments"])} |')

    lines += ["", "These views are the only database objects the AI assistant is",
              "allowed to read (`scripts/ask_system.py`).", "", "## Triggers", ""]
    lines += ["| Trigger | Type | Event | Status |", "|---|---|---|---|"]
    for t in triggers:
        lines.append(
            f'| `{t["trigger_name"]}` | {md(t["trigger_type"])} | '
            f'{md(t["triggering_event"])} | {t["status"]} |'
        )

    lines += ["", "## Packages", "", "| Object | Type | Status |", "|---|---|---|"]
    for p in packages:
        lines.append(f'| `{p["object_name"]}` | {p["object_type"]} | {p["status"]} |')
    lines.append("")

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text("\n".join(lines), encoding="utf-8")
    print(f"Wrote {OUT}")
    cur.close()
    conn.close()


if __name__ == "__main__":
    main()
