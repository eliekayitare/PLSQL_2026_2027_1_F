"""The local, read-only AI assistant (Phase 10).

    question --(local model)--> ONE SELECT over V_AI_*  --(guard)-->
    executed as AI_READER in a READ ONLY transaction  --(local model)-->
    a short answer that uses ONLY the rows returned

Everything runs on this PC: the model is served by Ollama
(http://localhost:11434), so no data or question leaves the machine.
The SQL that was run is always returned with the answer, so the user can
check what the answer is based on (a valid query can still answer the
wrong question - e.g. forgetting the country of a league).

Settings (optional, in .env): TIS_AI_MODEL (default qwen2.5-coder:3b),
TIS_OLLAMA_URL (default http://localhost:11434).

Try it (project root, venv active):
    python -m ai.assistant "Who won the Premier League in 2015/16?"
"""

from __future__ import annotations

import json
import logging
import os
import sys
import time
import urllib.error
import urllib.request
from dataclasses import dataclass, field
from pathlib import Path

import oracledb

from ai.guard import SqlRejected, check_sql, extract_sql
from database.connection import get_connection

ROOT = Path(__file__).resolve().parent.parent
MODEL = os.getenv("TIS_AI_MODEL", "qwen2.5-coder:3b")
OLLAMA_URL = os.getenv("TIS_OLLAMA_URL", "http://localhost:11434").rstrip("/")
MAX_ROWS = 50            # rows fetched from Oracle
ROWS_TO_MODEL = 20       # rows shown to the model when it writes the answer
QUERY_TIMEOUT_MS = 20_000

log = logging.getLogger("ai_assistant")

SCHEMA = """You write ONE Oracle SQL SELECT statement for a football database. Use ONLY these views:

V_AI_MATCH_RESULTS(match_date DATE, country, competition_name, season_label, home_team, away_team,
                   home_goals, away_goals, result 'H'/'D'/'A', referee_name, attendance)
V_AI_LEAGUE_TABLE(country, competition_name, season_label, start_year, position, team_name, played,
                  won, drawn, lost, goals_for, goals_against, goal_difference, points)
V_AI_TEAM_FORM(team_name, country, last5 e.g. 'WWDLW' oldest->newest, points_last5, goals_for_last5,
               goals_against_last5, last_match_date)
V_AI_HOME_ADVANTAGE(country, competition_name, season_label, start_year, matches, home_win_pct,
                    draw_pct, away_win_pct, goals_per_match)
V_AI_REFEREE_STATS(referee_name, matches, yellows_per_match, reds_per_match, fouls_per_match,
                   home_win_pct, first_match, last_match)
V_AI_TEAM_DISCIPLINE(country, competition_name, season_label, start_year, team_name, matches, yellows,
                     reds, yellows_per_match, fouls_per_match)
V_AI_PLAYER_SEASON_STATS(full_name, position, sub_position, season_label, start_year, team_name,
                         appearances, starts, minutes, goals, assists, yellow_cards, red_cards,
                         minutes_per_goal)

Rules:
- Several countries use the same league name ('Premier League' exists in England AND Russia;
  also Championship, League One, League Two, Bundesliga, Serie A, Super League, Superliga).
  In the views that HAVE a competition_name column (match results, league table, home advantage,
  team discipline) ALWAYS filter on country together with it, e.g. country = 'England'.
- season_label is '2025/26' for European leagues and '2026' for calendar-year leagues.
- Team names are short: 'Man United', 'Man City', 'Nott''m Forest', 'Arsenal', 'Liverpool'.
  For a team or player name use UPPER(col) LIKE UPPER('%name%').
- Player statistics exist for the English Premier League only, seasons 2012/13 to 2025/26;
  V_AI_PLAYER_SEASON_STATS has NO country or competition_name column (do not filter on them).
- Data runs from 2000 to November 2026. "Latest" or "current" means the highest start_year.
- When ranking by a rate (yellows_per_match, fouls_per_match, minutes_per_goal...), ignore tiny
  samples: referees WHERE matches >= 50, teams WHERE matches >= 10, players WHERE minutes >= 900.
- Limit long results with FETCH FIRST n ROWS ONLY (at most 50). No semicolon. No comments.
- If the question cannot be answered from these views (passwords, users, injuries, changing data),
  reply exactly: CANNOT_ANSWER
Reply with the SQL only."""

EXAMPLES = [
    ("Top 3 of the English Premier League in 2017/18",
     "SELECT position, team_name, points FROM V_AI_LEAGUE_TABLE WHERE country = 'England' AND "
     "competition_name = 'Premier League' AND season_label = '2017/18' ORDER BY position FETCH FIRST 3 ROWS ONLY"),
    ("How did Arsenal and Chelsea do against each other in 2023/24?",
     "SELECT match_date, home_team, away_team, home_goals, away_goals FROM V_AI_MATCH_RESULTS "
     "WHERE country = 'England' AND season_label = '2023/24' AND ((home_team = 'Arsenal' AND away_team = 'Chelsea') "
     "OR (home_team = 'Chelsea' AND away_team = 'Arsenal')) ORDER BY match_date"),
    ("Which referee shows the most red cards per match?",
     "SELECT referee_name, matches, reds_per_match FROM V_AI_REFEREE_STATS "
     "WHERE matches >= 50 ORDER BY reds_per_match DESC FETCH FIRST 1 ROWS ONLY"),
    ("Which Premier League player needed the fewest minutes per goal in 2018/19?",
     "SELECT full_name, team_name, goals, minutes, minutes_per_goal FROM V_AI_PLAYER_SEASON_STATS "
     "WHERE season_label = '2018/19' AND minutes >= 900 AND minutes_per_goal IS NOT NULL "
     "ORDER BY minutes_per_goal FETCH FIRST 1 ROWS ONLY"),
    ("How many assists did Kevin De Bruyne have in 2019/20?",
     "SELECT full_name, team_name, assists FROM V_AI_PLAYER_SEASON_STATS "
     "WHERE UPPER(full_name) LIKE UPPER('%De Bruyne%') AND season_label = '2019/20'"),
]

NO_DATA_HINT = ("That query returned no data. Check the filters: names must be matched with "
                "UPPER(col) LIKE UPPER('%part of name%'), leagues need the country, and season_label "
                "looks like '2025/26'. Write a corrected query.")

ANSWER_PROMPT = """Answer the user's football question in 1-3 short sentences, using ONLY the data rows below.
Each value is given with its column name: use each number exactly as named. In form strings like
'WWDLW', W = win, D = draw, L = loss. Do not add facts that are not in the rows.
If there are no rows, say the database has no data for it.

Question: {question}
SQL that was run: {sql}
Columns: {columns}
Rows ({shown} of {total}):
{rows}"""


@dataclass
class Answer:
    question: str
    answer: str
    sql: str | None = None
    columns: list[str] = field(default_factory=list)
    rows: list[tuple] = field(default_factory=list)
    refused: bool = False        # the guard or the model refused (nothing was run)
    error: str | None = None     # Oracle refused / failed
    seconds: float = 0.0


def _chat(messages: list[dict], max_tokens: int = 300) -> str:
    """One reply from the local model (temperature 0: same question, same SQL)."""
    body = json.dumps({"model": MODEL, "messages": messages, "stream": False,
                       "options": {"temperature": 0, "num_predict": max_tokens}}).encode()
    req = urllib.request.Request(f"{OLLAMA_URL}/api/chat", data=body,
                                 headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=180) as resp:
            return json.loads(resp.read())["message"]["content"]
    except urllib.error.URLError as exc:
        raise RuntimeError(f"the local AI (Ollama at {OLLAMA_URL}) is not reachable: {exc.reason}") from None


def availability() -> str | None:
    """None when the local model is ready, otherwise why not (for the app to show)."""
    try:
        with urllib.request.urlopen(f"{OLLAMA_URL}/api/tags", timeout=3) as resp:
            names = {m.get("name") for m in json.loads(resp.read()).get("models", [])}
    except (urllib.error.URLError, OSError, ValueError):
        return f"The local AI (Ollama at {OLLAMA_URL}) is not running. Start Ollama, then reload this page."
    if MODEL not in names:
        return f"Ollama is running but the model {MODEL} is not installed. Run: ollama pull {MODEL}"
    return None


def _write_sql(question: str, previous_error: str | None = None, previous_sql: str | None = None) -> str:
    messages = [{"role": "system", "content": SCHEMA}]
    for q, sql in EXAMPLES:
        messages += [{"role": "user", "content": q}, {"role": "assistant", "content": sql}]
    messages.append({"role": "user", "content": question})
    if previous_error:
        messages += [{"role": "assistant", "content": previous_sql or ""},
                     {"role": "user", "content": previous_error if previous_error == NO_DATA_HINT
                      else f"That failed: {previous_error}. Write a corrected query."}]
    return _chat(messages)


def run_readonly(sql: str) -> tuple[list[str], list[tuple]]:
    """Run ONE query as AI_READER inside a READ ONLY transaction (layer 3)."""
    with get_connection("ai") as conn:
        conn.call_timeout = QUERY_TIMEOUT_MS
        with conn.cursor() as cur:
            cur.execute("ALTER SESSION SET CURRENT_SCHEMA = TACTICAL_ADMIN")
            cur.execute("SET TRANSACTION READ ONLY")
            cur.execute(sql)
            columns = [d[0].lower() for d in cur.description]
            rows = cur.fetchmany(MAX_ROWS)
        conn.rollback()
    return columns, rows


def _format_rows(columns: list[str], rows: list[tuple]) -> str:
    """Each value WITH its column name (points_last5=11), so the model cannot
    mix up which number is which."""
    def cell(v):
        return v.strftime("%Y-%m-%d") if hasattr(v, "strftime") else str(v)
    return "\n".join("; ".join(f"{c}={cell(v)}" for c, v in zip(columns, r)) for r in rows) or "(no rows)"


def ask(question: str) -> Answer:
    started = time.perf_counter()
    result = Answer(question=question, answer="")
    try:
        reply = _write_sql(question)
        if "CANNOT_ANSWER" in reply.upper():
            result.refused = True
            result.answer = ("I can only answer football questions from the match, league, team, referee "
                             "and player statistics views - I cannot read or change anything else.")
            return result
        attempt_error = None
        for attempt in (1, 2):                                # one self-correction on an Oracle error
            try:
                checked = check_sql(extract_sql(reply))
            except SqlRejected as exc:
                result.refused = True
                result.sql = reply.strip()
                result.answer = f"Refused for safety: {exc}. Nothing was run."
                return result
            result.sql = checked.sql
            try:
                result.columns, result.rows = run_readonly(checked.sql)
                attempt_error = None
            except oracledb.DatabaseError as exc:
                attempt_error = str(exc.args[0]).splitlines()[0]
            empty = attempt_error is None and all(v is None for r in result.rows for v in r)
            if attempt == 2 or (attempt_error is None and not empty):
                break
            # one second chance: on an Oracle error, or when nothing was found
            reply = _write_sql(question, attempt_error or NO_DATA_HINT, checked.sql)
        if attempt_error:
            result.error = attempt_error
            result.answer = f"The database refused the query: {attempt_error}"
            return result
        result.answer = _chat([{"role": "user", "content": ANSWER_PROMPT.format(
            question=question, sql=result.sql, columns=", ".join(result.columns),
            shown=min(len(result.rows), ROWS_TO_MODEL), total=len(result.rows),
            rows=_format_rows(result.columns, result.rows[:ROWS_TO_MODEL]))}], max_tokens=200).strip()
        return result
    finally:
        result.seconds = time.perf_counter() - started
        log.info("question=%r refused=%s error=%s rows=%d sql=%r", question, result.refused,
                 result.error, len(result.rows), result.sql)


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    (ROOT / "logs").mkdir(exist_ok=True)
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(message)s",
                        handlers=[logging.FileHandler(ROOT / "logs" / "ai_assistant.log", encoding="utf-8")])
    a = ask(" ".join(sys.argv[1:]))
    print(f"Q:   {a.question}\nSQL: {a.sql or '-'}")
    if a.rows:
        print(f"     {len(a.rows)} row(s); first: {a.rows[0]}")
    print(f"A:   {a.answer}\n     ({a.seconds:.1f} s, model {MODEL}, read-only as AI_READER)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
