"""The "Ask the AI" assistant.

An AI model (Google Gemini, or Claude) answers questions about ARMS data by
writing SQL, but it can only reach the database through one tool, run_sql,
and that tool:

  1. accepts a single SELECT that names only v_ai_* views (checked here), and
  2. runs it as AI_READER, a database user that can only SELECT from the
     v_ai_* views (enforced by Oracle, see 14_ai_reader_user.sql), and
  3. returns at most 200 rows.

The v_ai_* views hold no names or student IDs, only counts and rates for
groups of at least 10 students.

Credentials, in website\.env (never committed):
  GEMINI_API_KEY=...     Google Gemini, free key from aistudio.google.com (used first)
  ANTHROPIC_API_KEY=...  Claude, paid key from console.anthropic.com
"""

from __future__ import annotations

import json
import os
import re
import warnings
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Optional

import anthropic
import pandas as pd

import arms_db

CLAUDE_MODEL = "claude-opus-5-5"
GEMINI_MODEL = "gemini-3.8-flash"   # free tier; change with GEMINI_MODEL=... in website\.env
MAX_TOOL_ROUNDS = 6

# google-auth warns that Python 3.9 is old; it still works, so keep the console quiet
warnings.filterwarnings("ignore", category=FutureWarning, module=r"google\..*")


class AiError(Exception):
    """A problem with the AI service, with a message fit to show the user."""

RUN_SQL_TOOL = {
    "name": "run_sql",
    "description": (
        "Run one read-only Oracle SELECT on the ARMS analysis views and get the rows back "
        "as JSON (at most 200 rows). Only the v_ai_* views listed in the system prompt can "
        "be used. Use Oracle SQL: FETCH FIRST n ROWS ONLY, not LIMIT. No semicolon."
    ),
    "input_schema": {
        "type": "object",
        "properties": {
            "sql": {"type": "string", "description": "One SELECT (or WITH ... SELECT) statement."},
            "purpose": {"type": "string", "description": "In a few words, what this query finds out."},
        },
        "required": ["sql", "purpose"],
        "additionalProperties": False,
    },
    "strict": True,
}

SYSTEM_TEMPLATE = """You are the data assistant of ARMS, the Academic Records Management System \
of a university, used by its staff and students. You answer questions about student outcomes \
using the run_sql tool on these read-only Oracle views (the real Open University Learning \
Analytics dataset: 22 course offerings, 2013-2014, about 32,600 enrollments):

{catalog}

How to answer:
- Get every number from run_sql; never invent or estimate a figure. If the views cannot \
answer the question, say so and say what they can answer.
- The views contain no names or IDs of people, only groups of at least 10 students. Do not \
try to identify individuals.
- Rates are percentages already (pass_rate_pct = 51.8 means 51.8%).
- Answer in short plain language: the direct answer first, then the key figures. Mention \
which view the numbers come from. Use a small markdown table when comparing several groups.
- Point out when a difference could have other causes (correlation is not causation)."""


class SqlGuardError(ValueError):
    pass


_FORBIDDEN = re.compile(
    r"\b(insert|update|delete|merge|drop|alter|create|grant|revoke|truncate|rename|"
    r"begin|declare|exec|execute|call|commit|rollback|lock|dbms_\w+|utl_\w+|"
    r"sys_context|userenv|for\s+update)\b",
    re.IGNORECASE,
)
_TABLE_REF = re.compile(r"\b(?:from|join)\s+([a-z_][\w$#.\"]*)", re.IGNORECASE)
_ALLOWED_TABLE = re.compile(r'^(?:"?[a-z_]\w*"?\.)?"?v_ai_\w+"?$', re.IGNORECASE)


def check_sql(sql: str) -> str:
    """Accept only one SELECT over v_ai_* views. Returns the cleaned SQL.

    This is the website's own check; the database permissions of AI_READER
    are the second, independent check.
    """
    text = (sql or "").strip().rstrip(";").strip()
    if not text:
        raise SqlGuardError("The query is empty.")
    if len(text) > 4000:
        raise SqlGuardError("The query is too long (4000 characters at most).")
    if ";" in text:
        raise SqlGuardError("Only one statement is allowed.")
    if "--" in text or "/*" in text:
        raise SqlGuardError("Comments are not allowed in the query.")
    if not re.match(r"^(select|with)\b", text, re.IGNORECASE):
        raise SqlGuardError("Only SELECT queries are allowed.")
    bad = _FORBIDDEN.search(text)
    if bad:
        raise SqlGuardError(f"'{bad.group(0)}' is not allowed; only reading v_ai_* views.")
    # package.function(...) calls: only built-in SQL functions may be used
    call = re.search(r"\b([a-z_][\w$#]*\s*\.\s*[a-z_][\w$#]*)\s*\(", text, re.IGNORECASE)
    if call:
        raise SqlGuardError(f"Calling '{call.group(1)}' is not allowed; only built-in SQL functions.")
    # Names defined in a WITH clause may be used like views
    ctes = {m.lower() for m in re.findall(r"(?:with|,)\s*([a-z_]\w*)\s+as\s*\(", text, re.IGNORECASE)}
    tables = _TABLE_REF.findall(text)
    if not tables:
        raise SqlGuardError("The query must read from a v_ai_* view.")
    for name in tables:
        if name.lower() in ctes or name.lower() == "dual":
            continue
        if not _ALLOWED_TABLE.match(name):
            raise SqlGuardError(f"'{name}' is not one of the v_ai_* views.")
    # FROM a, b: every name after a comma in a FROM list must also be a v_ai_ view
    for listed in re.findall(r"\bfrom\s+([^()]*?)(?:\bwhere\b|\bgroup\b|\border\b|\bfetch\b|\)|$)",
                             text, re.IGNORECASE | re.DOTALL):
        for part in listed.split(",")[1:]:
            name = part.strip().split()[0] if part.strip() else ""
            if name and name.lower() not in ctes and not _ALLOWED_TABLE.match(name):
                raise SqlGuardError(f"'{name}' is not one of the v_ai_* views.")
    return text


@dataclass
class QueryLog:
    purpose: str
    sql: str
    rows: Optional[pd.DataFrame] = None
    error: Optional[str] = None


@dataclass
class Answer:
    text: str
    queries: list = field(default_factory=list)
    note: Optional[str] = None


def run_sql_tool(tool_input: Any) -> tuple:
    """Execute one run_sql call. Returns (tool_result content, is_error, QueryLog)."""
    if not isinstance(tool_input, dict) or not isinstance(tool_input.get("sql"), str):
        return "Error: run_sql needs a 'sql' text.", True, QueryLog("", "", error="bad input")
    log = QueryLog(str(tool_input.get("purpose", "")), tool_input["sql"])
    try:
        sql = check_sql(tool_input["sql"])
        log.sql = sql
        frame = arms_db.ai_select(sql)
        log.rows = frame
        payload = {
            "columns": list(frame.columns),
            "rows": json.loads(frame.to_json(orient="values", date_format="iso")),
            "row_count": len(frame),
            "truncated_at_200": len(frame) >= arms_db.MAX_AI_ROWS,
        }
        return json.dumps(payload), False, log
    except (SqlGuardError, arms_db.ArmsError) as e:
        log.error = str(e)
        return f"Error: {e}", True, log


def load_key_file() -> None:
    """Read website\\.env again, so a key added while the website runs works at once."""
    arms_db.load_settings()


def provider() -> Optional[str]:
    """Which AI is configured: 'gemini', 'claude', or None."""
    load_key_file()
    if os.environ.get("GEMINI_API_KEY"):
        return "gemini"
    if os.environ.get("ANTHROPIC_API_KEY") or os.environ.get("ANTHROPIC_AUTH_TOKEN"):
        return "claude"
    if (Path.home() / ".config" / "anthropic").is_dir():
        return "claude"
    return None


def has_credentials() -> bool:
    return provider() is not None


def ask(question: str, history: list, catalog: str) -> Answer:
    """Answer one question. `history` holds earlier turns and is extended in place.
    Raises AiError when the AI service cannot be used."""
    which = provider()
    if which == "gemini":
        return _ask_gemini(question, history, catalog)
    if which == "claude":
        return _ask_claude(question, history, catalog)
    raise AiError("No AI key. Add GEMINI_API_KEY=... to website\\.env.")


# ---------------------------------------------------------------- Gemini

def _gemini_error(e) -> str:
    text = str(e)
    if (e.code == 400 and "API key" in text) or e.code in (401, 403):
        return "Gemini did not accept the API key. Check GEMINI_API_KEY in `website\\.env`."
    if e.code == 429:
        return "The free Gemini limit is reached for now. Wait a minute and ask again."
    if e.code == 404:
        return (f"Gemini does not know the model '{_gemini_model()}'. "
                "Set GEMINI_MODEL=... in `website\\.env` to a current model.")
    return f"Gemini returned an error ({e.code})."


def _gemini_model() -> str:
    return os.environ.get("GEMINI_MODEL") or GEMINI_MODEL


def _ask_gemini(question: str, history: list, catalog: str) -> Answer:
    from google import genai
    from google.genai import errors, types

    # A conversation started with the other AI cannot be continued here
    if history and not isinstance(history[0], types.Content):
        history.clear()

    client = genai.Client(api_key=os.environ["GEMINI_API_KEY"])
    schema = {k: v for k, v in RUN_SQL_TOOL["input_schema"].items() if k != "additionalProperties"}
    config = types.GenerateContentConfig(
        system_instruction=SYSTEM_TEMPLATE.format(catalog=catalog),
        tools=[types.Tool(function_declarations=[types.FunctionDeclaration(
            name=RUN_SQL_TOOL["name"],
            description=RUN_SQL_TOOL["description"],
            parameters_json_schema=schema,
        )])],
        # The website runs the tool itself, after its own SQL check
        automatic_function_calling=types.AutomaticFunctionCallingConfig(disable=True),
    )
    contents = history + [types.Content(role="user", parts=[types.Part.from_text(text=question)])]
    queries: list = []
    note = None

    for _ in range(MAX_TOOL_ROUNDS + 1):
        try:
            response = client.models.generate_content(
                model=_gemini_model(), contents=contents, config=config)
        except errors.ClientError as e:
            raise AiError(_gemini_error(e)) from e
        except errors.ServerError as e:
            raise AiError("Gemini is not available right now. Try again in a minute.") from e

        candidate = response.candidates[0] if response.candidates else None
        if candidate is None or candidate.content is None or not candidate.content.parts:
            return Answer("Gemini gave no answer to this question.", queries)
        contents.append(candidate.content)

        calls = response.function_calls or []
        if not calls:
            if candidate.finish_reason == types.FinishReason.MAX_TOKENS:
                note = "The answer was cut off because it became too long."
            break

        parts = []
        for call in calls:
            if call.name != "run_sql":
                result = {"error": f"Unknown tool {call.name}."}
            else:
                content, is_error, log = run_sql_tool(dict(call.args or {}))
                queries.append(log)
                result = {"error": content} if is_error else {"result": json.loads(content)}
            part = types.Part.from_function_response(name=call.name, response=result)
            if call.id:
                part.function_response.id = call.id
            parts.append(part)
        contents.append(types.Content(role="user", parts=parts))
    else:
        return Answer("Stopped after too many queries. Try a narrower question.", queries)

    text = "".join(p.text for p in candidate.content.parts if getattr(p, "text", None)).strip()
    history[:] = contents
    return Answer(text or "(No answer text.)", queries, note)


# ---------------------------------------------------------------- Claude

def _ask_claude(question: str, history: list, catalog: str) -> Answer:
    if history and not isinstance(history[0], dict):
        history.clear()
    try:
        return _claude_loop(question, history, catalog)
    except anthropic.AuthenticationError as e:
        raise AiError("Claude did not accept the API key. Check ANTHROPIC_API_KEY "
                      "in `website\\.env`.") from e
    except anthropic.RateLimitError as e:
        raise AiError("The AI is busy (rate limit). Try again in a minute.") from e
    except anthropic.APIConnectionError as e:
        raise AiError("Cannot reach the Claude API. Check the internet connection.") from e
    except anthropic.APIStatusError as e:
        raise AiError(f"The Claude API returned an error ({e.status_code}).") from e


def _claude_loop(question: str, history: list, catalog: str) -> Answer:
    # Zero-argument client: uses ANTHROPIC_API_KEY or an `ant auth login` profile.
    client = anthropic.Anthropic()
    system = SYSTEM_TEMPLATE.format(catalog=catalog)
    messages = history + [{"role": "user", "content": question}]
    queries: list = []

    for _ in range(MAX_TOOL_ROUNDS + 1):
        response = client.beta.messages.create(
            model=CLAUDE_MODEL,
            max_tokens=16000,
            system=system,
            tools=[RUN_SQL_TOOL],
            messages=messages,
            output_config={"effort": "medium"},
            cache_control={"type": "ephemeral"},
            # If a safety classifier declines, the API retries on a fallback model.
            betas=["server-side-fallback-2026-07-01"],
            fallbacks="default",
        )

        if response.stop_reason == "refusal":
            return Answer("The AI declined to answer this question.", queries)

        messages.append({"role": "assistant", "content": response.content})

        if response.stop_reason == "pause_turn":
            continue
        if response.stop_reason == "max_tokens":
            note = "The answer was cut off because it became too long."
            break

        calls = [b for b in response.content if b.type == "tool_use"]
        if response.stop_reason != "tool_use" or not calls:
            note = None
            break

        results = []
        for call in calls:
            if call.name != "run_sql":
                content, is_error = f"Error: unknown tool {call.name}.", True
            else:
                content, is_error, log = run_sql_tool(call.input)
                queries.append(log)
            results.append({"type": "tool_result", "tool_use_id": call.id,
                            "content": content, "is_error": is_error})
        messages.append({"role": "user", "content": results})
    else:
        # The conversation ends on tool results; do not keep this turn
        return Answer("Stopped after too many queries. Try a narrower question.", queries)

    text = "\n\n".join(b.text for b in response.content if b.type == "text").strip()
    history[:] = messages
    return Answer(text or "(No answer text.)", queries, note)
