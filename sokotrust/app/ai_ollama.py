"""
SokoTrust - AI Assistant, natural-language mode with a FREE local model (Ollama).

How it answers a question
  1. Reads the columns of the approved AI_* views (only those SOKO_AI can see).
  2. Asks the local model to write ONE Oracle SELECT on those views.
  3. Checks the SQL in Python (single SELECT, AI_* views only, no forbidden words).
  4. Runs it as SOKO_AI, an Oracle account that can only read the AI_* views.
  5. Asks the model to explain the rows in 1-2 sentences, using ONLY those rows.
  If the views cannot answer the question (the model replies NO_DATA) or the
  query returns no rows, the assistant gives a fixed message saying the database
  does not contain this information, instead of guessing.

Setup (once)
  1. Install Ollama from https://ollama.com and start it.
  2. In a terminal:  ollama pull qwen2.5:7b
     (any model works; set OLLAMA_MODEL to change it)
  3. SOKO_AI_PROVIDER=ollama is the default (see .env.example). If Ollama is
     not running, the AI page falls back to keyword mode.

Only the Python standard library is used to call Ollama, so no new package is needed.
"""

from __future__ import annotations

import json
import os
import re
import urllib.error
import urllib.request

OLLAMA_URL = os.getenv("OLLAMA_URL", "http://127.0.0.1:11434")
OLLAMA_MODEL = os.getenv("OLLAMA_MODEL", "qwen2.5:7b")
VIEW_OWNER = os.getenv("SOKO_OWNER_USER", "sokotrust").upper()
MAX_ROWS = 50
KEEP_ALIVE = os.getenv("OLLAMA_KEEP_ALIVE", "1h")

NO_DATA_MESSAGE = (
    "The SokoTrust database does not contain this information. I can answer questions about "
    "sellers, licences, Trust Scores, complaints, violations, suspicious reviews, late deliveries "
    "and complaint forecasts."
)

# Words that must never appear in a query the assistant runs
FORBIDDEN = re.compile(
    r"\b(INSERT|UPDATE|DELETE|MERGE|DROP|ALTER|CREATE|TRUNCATE|GRANT|REVOKE|"
    r"EXECUTE|EXEC|BEGIN|DECLARE|CALL|COMMIT|ROLLBACK|LOCK|RENAME|"
    r"DBMS_\w+|UTL_\w+|SYS\.\w+|DUAL)\b",
    re.IGNORECASE,
)


class UnsafeQuery(Exception):
    """Raised when the generated SQL breaks a safety rule."""


# --------------------------------------------------------------------------
# 1. Safety check (pure Python, tested in tests/test_ai_ollama.py)
# --------------------------------------------------------------------------
def _strip_comments_and_strings(sql: str) -> str:
    sql = re.sub(r"--[^\n]*", " ", sql)
    sql = re.sub(r"/\*.*?\*/", " ", sql, flags=re.S)
    return re.sub(r"'(?:[^']|'')*'", "''", sql)


def clean_sql(raw: str) -> str:
    """Remove Markdown fences and a trailing semicolon from the model's answer."""
    sql = raw.strip()
    fence = re.search(r"```(?:sql)?\s*(.*?)```", sql, flags=re.S | re.I)
    if fence:
        sql = fence.group(1).strip()
    return sql.rstrip().rstrip(";").strip()


def check_sql(sql: str, allowed_views: set[str]) -> str:
    """Return the SQL if it is safe, otherwise raise UnsafeQuery with the reason."""
    if not sql:
        raise UnsafeQuery("empty query")

    body = _strip_comments_and_strings(sql)

    if ";" in body:
        raise UnsafeQuery("only one statement is allowed")
    if "@" in body:
        raise UnsafeQuery("database links are not allowed")
    if re.search(r"\bFOR\s+UPDATE\b", body, re.I):
        raise UnsafeQuery("FOR UPDATE is not allowed")
    if not re.match(r"^\s*(SELECT|WITH)\b", body, re.I):
        raise UnsafeQuery("only SELECT queries are allowed")
    bad = FORBIDDEN.search(body)
    if bad:
        raise UnsafeQuery(f"forbidden word: {bad.group(0).upper()}")

    # Names of CTEs defined with WITH name AS (...) are allowed as sources
    ctes = {m.upper() for m in re.findall(r"\b(\w+)\s+AS\s*\(", body, re.I)}

    # Every table after FROM / JOIN must be an approved AI_* view (or a CTE)
    sources = re.findall(r"\b(?:FROM|JOIN)\s+([\w.$#\"]+)", body, re.I)
    # ...and the extra tables of a comma join:  FROM ai_a a, other_table b
    for from_list in re.findall(r"\bFROM\s+(.*?)(?=\bWHERE\b|\bGROUP\b|\bORDER\b|\bFETCH\b|\bJOIN\b"
                                r"|\bUNION\b|\bMINUS\b|\bINTERSECT\b|\)|$)", body, re.I | re.S):
        for part in from_list.split(",")[1:]:
            if part.split():
                sources.append(part.split()[0])
    if not sources:
        raise UnsafeQuery("the query must read from an AI_* view")
    allowed = {v.upper() for v in allowed_views}
    for src in sources:
        name = src.replace('"', "").upper()
        if name.startswith(VIEW_OWNER + "."):
            name = name[len(VIEW_OWNER) + 1:]
        if name.startswith("("):          # sub-query: its own FROM is checked too
            continue
        if name not in allowed and name not in ctes:
            raise UnsafeQuery(f"{name} is not an approved AI_* view")
    return sql


# --------------------------------------------------------------------------
# 2. Talking to Ollama
# --------------------------------------------------------------------------
def _ollama_chat(prompt: str, timeout: int = 240, messages: list | None = None,
                 max_tokens: int = 300, stream: bool = False):
    """The model's reply as a string, or with stream=True as a generator of text pieces
    (the page shows them as they arrive, so the user does not wait for the whole reply)."""
    payload = json.dumps({
        "model": OLLAMA_MODEL,
        "messages": messages or [{"role": "user", "content": prompt}],
        "stream": stream,
        "keep_alive": KEEP_ALIVE,                 # keep the model loaded: reloading it is slow
        "options": {"temperature": 0, "num_predict": max_tokens},
    }).encode("utf-8")
    req = urllib.request.Request(
        f"{OLLAMA_URL}/api/chat", data=payload,
        headers={"Content-Type": "application/json"},
    )
    if not stream:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return json.loads(resp.read())["message"]["content"].strip()

    def pieces():
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            for line in resp:                     # one JSON object per line
                if line.strip():
                    part = json.loads(line)
                    yield part.get("message", {}).get("content", "")
                    if part.get("done"):
                        return
    return pieces()


def ollama_available() -> bool:
    """True if the local Ollama server answers (used to fall back to keyword mode)."""
    try:
        with urllib.request.urlopen(f"{OLLAMA_URL}/api/tags", timeout=10):   # refused at once if off
            return True
    except (urllib.error.URLError, OSError):
        return False


# --------------------------------------------------------------------------
# 3. Reading the approved views (as SOKO_AI)
# --------------------------------------------------------------------------
def load_schema(conn) -> tuple[set[str], str]:
    """Return (approved view names, a short text description of their columns)."""
    cur = conn.cursor()
    cur.execute(
        """SELECT table_name, column_name, data_type
           FROM   all_tab_columns
           WHERE  owner = :owner AND table_name LIKE 'AI\\_%' ESCAPE '\\'
           ORDER  BY table_name, column_id""",
        owner=VIEW_OWNER,
    )
    views: dict[str, list[str]] = {}
    for table, column, dtype in cur:
        views.setdefault(table, []).append(f"{column} {dtype}")
    text = "\n".join(f"{v}({', '.join(cols)})" for v, cols in views.items())
    return set(views), text


# --------------------------------------------------------------------------
# 4. The whole question -> answer flow
# --------------------------------------------------------------------------
SQL_PROMPT = """You write Oracle SQL for the SokoTrust database (an online-seller
monitoring system in Rwanda). Use ONLY these views; owner {owner}:

{schema}

Words users may use:
- "store", "shop", "business" or "vendor" means a seller (BUSINESS_NAME).
- SELLER_STATUS is one of ACTIVE, PENDING, SUSPENDED, BLOCKED. A "closed", "shut down",
  "banned" or "stopped" store is a seller whose SELLER_STATUS is SUSPENDED or BLOCKED.
- LICENCE_STATUS is one of VERIFIED, SUBMITTED, EXPIRED, SUSPENDED, REJECTED.
  "Unlicensed" means LICENCE_STATUS is not VERIFIED.

Rules:
- Write exactly ONE Oracle SELECT statement. No semicolon. No explanation.
- Use only the views and columns listed above. Prefix views with {owner}.
- Oracle syntax only: never TOP or LIMIT. For "top N" use ORDER BY ... FETCH FIRST N ROWS ONLY;
  otherwise end with FETCH FIRST {max_rows} ROWS ONLY.
- Use short table aliases, for example FROM {owner}.AI_KPIS k.
- If these views cannot answer the question, reply with exactly: NO_DATA

Question: {question}"""

ANSWER_PROMPT = """Question: {question}
This SQL was written to answer the question and run on the SokoTrust database:
{sql}
Columns: {columns}
Rows{shown}: {rows}

These rows are the answer. Say in 1-2 short sentences what they show, for example
the first few names. Do not say how many rows there are: that is added for you.
The full table is shown under your answer, so do not list every row.
Use ONLY numbers and names that appear above. Do not invent anything."""


def ask(question: str, conn, stream: bool = False) -> dict:
    """
    Answer a question in plain words. `conn` must be an oracledb connection
    opened as SOKO_AI (read-only). Returns {answer, sql, columns, rows}.
    With stream=True, a model-written answer is a generator of text pieces
    instead of a string.
    """
    result = {"answer": NO_DATA_MESSAGE, "sql": None, "columns": [], "rows": []}

    allowed, schema = load_schema(conn)
    if not allowed:
        result["answer"] = "No AI_* views are visible to this account."
        return result

    raw = _ollama_chat(SQL_PROMPT.format(
        owner=VIEW_OWNER, schema=schema, max_rows=MAX_ROWS, question=question), max_tokens=250)
    if raw.strip().upper().startswith("NO_DATA"):     # the views cannot answer it: say so, never guess
        return result

    sql = clean_sql(raw)
    result["sql"] = sql
    try:
        check_sql(sql, allowed)
    except UnsafeQuery as exc:
        result["answer"] = f"I could not answer safely ({exc})."
        return result

    cur = conn.cursor()
    try:
        cur.execute(sql)
    except Exception as exc:                      # bad SQL from the model
        result["answer"] = f"I could not build a valid query for that ({exc})."
        return result
    columns = [d[0] for d in cur.description]
    rows = cur.fetchmany(MAX_ROWS)
    result["columns"], result["rows"] = columns, rows
    if not rows:
        return result

    answer = _ollama_chat(ANSWER_PROMPT.format(
        question=question, sql=sql, columns=columns,
        shown=" (the first 10)" if len(rows) > 10 else "", rows=rows[:10]), max_tokens=150, stream=stream)
    count = ""
    if len(rows) > 1:                             # the count comes from Python, not the model
        count = (f"The query found at least {MAX_ROWS} matching rows; the first {MAX_ROWS} are shown below. "
                 if len(rows) == MAX_ROWS else f"The query found {len(rows)} matching rows. ")
    if stream:
        def with_count(parts=answer):
            if count:
                yield count
            yield from parts
        result["answer"] = with_count()
    else:
        result["answer"] = count + answer
    return result
