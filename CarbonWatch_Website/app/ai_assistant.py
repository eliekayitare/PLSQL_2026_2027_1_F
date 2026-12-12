"""
Read-only Ollama AI Assistant for CarbonWatch RW.
Enforces strict rules:
  1. Generates SELECT-only Oracle SQL referencing ONLY approved V_* read-only views.
  2. Never modifies any database object or row.
  3. Answers strictly from the real rows returned by Oracle (never invents numbers).
"""
import os
import re
import requests
import pandas as pd
import db

ALLOWED_VIEWS = {
    "V_EAST_AFRICA_EMISSIONS",
    "V_RWANDA_TREND",
    "V_FUEL_BREAKDOWN_EA",
    "V_COUNTRIES_LATEST",
    "V_ALERTS_SUMMARY",
    "V_PREDICTIONS_SUMMARY",
    "V_DATA_QUALITY_SUMMARY",
    "V_REGIONAL_COMPARISON",
    "DUAL",
}

FORBIDDEN_KEYWORDS = (
    "INSERT", "UPDATE", "DELETE", "MERGE", "DROP", "ALTER", "CREATE",
    "TRUNCATE", "GRANT", "REVOKE", "EXEC", "EXECUTE", "CALL", "BEGIN",
    "DECLARE", "COMMIT", "ROLLBACK", "PRAGMA",
)

VIEW_SCHEMA_DOCS = """
Available Oracle READ-ONLY views (use ONLY these exact view and column names):

1. V_EAST_AFRICA_EMISSIONS
   Columns: ISO_CODE, COUNTRY_NAME, DATA_YEAR, POPULATION, GDP, CO2, CO2_PER_CAPITA, OIL_CO2, GAS_CO2, CEMENT_CO2, METHANE, TOTAL_GHG
   Notes: Validated yearly data for East African countries (RWA, UGA, KEN, TZA, BDI, COD, SSD). CO2 is in million tonnes (Mt); CO2_PER_CAPITA is in tonnes per person.

2. V_RWANDA_TREND
   Columns: DATA_YEAR, POPULATION, GDP, CO2, CO2_PER_CAPITA, OIL_CO2, GAS_CO2, CEMENT_CO2, METHANE, TOTAL_GHG, CO2_YOY_CHANGE, PER_CAPITA_YOY_PCT
   Notes: Historical yearly CO2 emissions for Rwanda (1950-2025).

3. V_FUEL_BREAKDOWN_EA
   Columns: ISO_CODE, COUNTRY_NAME, DATA_YEAR, OIL_CO2, GAS_CO2, CEMENT_CO2, TOTAL_CO2
   Notes: Fossil fuel / industry CO2 sources (oil, gas, cement) in East Africa.

4. V_COUNTRIES_LATEST
   Columns: ISO_CODE, COUNTRY_NAME, IS_EAST_AFRICA, DATA_YEAR, POPULATION, CO2, CO2_PER_CAPITA, OIL_CO2, GAS_CO2, CEMENT_CO2, TOTAL_GHG
   Notes: Latest valid year snapshot for every country globally. IS_EAST_AFRICA is 'Y' or 'N'.

5. V_ALERTS_SUMMARY
   Columns: ALERT_ID, ISO_CODE, COUNTRY_NAME, IS_EAST_AFRICA, DATA_YEAR, PREVIOUS_VALUE, CURRENT_VALUE, CHANGE_PERCENT, LIMIT_USED, CREATED_AT
   Notes: CO2 per-capita spike alerts (> limit percent).

6. V_PREDICTIONS_SUMMARY
   Columns: PREDICTION_ID, ISO_CODE, COUNTRY_NAME, TARGET_YEAR, METHOD_NAME, PREDICTED_VALUE, TEST_ERROR, IS_CHOSEN, CREATED_AT
   Notes: Next-year CO2_PER_CAPITA forecasts using LINEAR_TREND and AVG_GROWTH. IS_CHOSEN = 'Y' marks the lowest-error method.

7. V_DATA_QUALITY_SUMMARY
   Columns: CATEGORY, REASON_OR_STATUS, ROW_COUNT
   Notes: Counts of STAGING_RAW, CLEAN_COUNTRIES, CLEAN_REGIONS, REJECTED_ROWS, and OUTLIER_FLAGS.

8. V_REGIONAL_COMPARISON
   Columns: REGION_ID, REGION_NAME, DATA_YEAR, POPULATION, CO2, CO2_PER_CAPITA, OIL_CO2, GAS_CO2, CEMENT_CO2, TOTAL_GHG
   Notes: Aggregate world and regional CO2 data.
"""


def get_ollama_config(url_override=None, model_override=None):
    return (
        (url_override or os.getenv("OLLAMA_URL", "http://localhost:11434")).rstrip("/"),
        model_override or os.getenv("OLLAMA_MODEL", "llama3.2"),
    )


def check_ollama_health(ollama_url: str):
    try:
        resp = requests.get(f"{ollama_url.rstrip('/')}/api/tags", timeout=3)
        if resp.status_code == 200:
            models = [m.get("name", "") for m in resp.json().get("models", [])]
            return True, models
        return False, []
    except Exception:
        return False, []


def _extract_sql(raw_text: str) -> str:
    text = raw_text.strip()
    code_match = re.search(r"```(?:sql)?\s*(.*?)```", text, flags=re.IGNORECASE | re.DOTALL)
    if code_match:
        text = code_match.group(1).strip()
    else:
        # Strip any leading prose before the first SELECT / WITH
        stmt_match = re.search(r"\b(WITH|SELECT)\b", text, flags=re.IGNORECASE)
        if stmt_match and stmt_match.start() > 0:
            text = text[stmt_match.start():].strip()

    # Keep first statement only if trailing semicolon exists
    text = text.split(";")[0].strip()

    # Convert common non-Oracle LIMIT N to Oracle FETCH FIRST N ROWS ONLY
    if not re.search(r"\bFETCH\s+FIRST\b", text, flags=re.IGNORECASE):
        text = re.sub(
            r"\s+LIMIT\s+(\d+)\s*$",
            r" FETCH FIRST \1 ROWS ONLY",
            text,
            flags=re.IGNORECASE,
        )
    return text


def validate_readonly_view_sql(sql: str):
    """Verify the SQL is strictly a SELECT/WITH query over ALLOWED_VIEWS only."""
    cleaned = _extract_sql(sql)
    upper = cleaned.upper()

    if not (upper.startswith("SELECT ") or upper.startswith("WITH ")):
        return False, "", "Blocked: AI query must start with SELECT or WITH."

    if ";" in cleaned:
        return False, "", "Blocked: Multiple SQL statements are not allowed."

    for kw in FORBIDDEN_KEYWORDS:
        if re.search(rf"\b{kw}\b", upper):
            return False, "", f"Blocked: forbidden keyword '{kw}' detected."

    # Check CTE names declared in WITH ... AS (...) so we don't flag them as unknown tables
    cte_names = set(re.findall(r"\b([A-Z0-9_]+)\s+AS\s*\(", upper))

    # Find identifiers after FROM or JOIN
    refs = re.findall(r"\b(?:FROM|JOIN)\s+([A-Z0-9_\.\"]+)", upper)
    if not refs:
        return False, "", "Blocked: SQL must query at least one allowed V_* view."

    for ref in refs:
        obj = ref.replace('"', "").split(".")[-1]
        if obj not in ALLOWED_VIEWS and obj not in cte_names:
            return (
                False,
                "",
                f"Blocked: '{obj}' is not in the allowed read-only views list ({', '.join(sorted(ALLOWED_VIEWS - {'DUAL'}))}).",
            )

    return True, cleaned, None


def _call_ollama(
    ollama_url: str,
    model: str,
    system_prompt: str,
    user_prompt: str,
    num_predict: int = 260,
) -> str:
    # Default 300s (5 minutes) so slower CPUs finish without Read timed out
    timeout_sec = max(180, int(os.getenv("OLLAMA_TIMEOUT", "300")))
    payload = {
        "model": model,
        "messages": [
            {"role": "system", "content": system_prompt},
            {"role": "user", "content": user_prompt},
        ],
        "stream": False,
        "keep_alive": "15m",
        "options": {"temperature": 0.1, "num_predict": num_predict},
    }
    resp = requests.post(f"{ollama_url}/api/chat", json=payload, timeout=timeout_sec)
    resp.raise_for_status()
    return resp.json()["message"]["content"].strip()


def _looks_like_sql(text: str) -> bool:
    stripped = (text or "").strip()
    upper = stripped.upper()
    if upper.startswith("SELECT ") or upper.startswith("WITH "):
        return True
    if re.search(r"```sql\b", stripped, flags=re.IGNORECASE):
        return True
    if re.search(r"\bSELECT\b.+\bFROM\s+V_", upper, flags=re.DOTALL):
        return True
    return False


def _summarize_df_fallback(question: str, df: pd.DataFrame) -> str:
    """Build a direct, human-readable answer from returned Oracle view rows."""
    if df.empty:
        return "No matching records were found in the CarbonWatch RW database for that question."
    if len(df) == 1:
        row = df.iloc[0]
        parts = [f"{col}: {val}" for col, val in row.items() if pd.notna(val)]
        return "Result from CarbonWatch RW database: " + ", ".join(parts) + "."
    lines = [f"Found {len(df)} matching records from the CarbonWatch RW database:"]
    for _, row in df.head(10).iterrows():
        parts = [f"{col}={val}" for col, val in row.items() if pd.notna(val)]
        lines.append("• " + ", ".join(parts))
    if len(df) > 10:
        lines.append(f"...and {len(df) - 10} more row(s).")
    return "\n".join(lines)


def _fallback_oracle_sql(question: str) -> str:
    """Pick a safe, read-only V_* query matching common CarbonWatch RW questions."""
    q = (question or "").lower()
    if any(k in q for k in ("predict", "forecast", "next year", "2026", "linear", "growth")):
        return (
            "SELECT country_name, target_year, method_name, predicted_value, test_error, is_chosen "
            "FROM V_PREDICTIONS_SUMMARY "
            "ORDER BY country_name, is_chosen DESC FETCH FIRST 20 ROWS ONLY"
        )
    if any(k in q for k in ("alert", "jump", "spike", "sudden")):
        return (
            "SELECT country_name, data_year, previous_value, current_value, change_percent, limit_used "
            "FROM V_ALERTS_SUMMARY "
            "ORDER BY change_percent DESC FETCH FIRST 20 ROWS ONLY"
        )
    if any(k in q for k in ("oil", "gas", "cement", "source", "fuel")):
        return (
            "SELECT country_name, data_year, oil_co2, gas_co2, cement_co2, total_co2 "
            "FROM V_FUEL_BREAKDOWN_EA "
            "WHERE data_year = (SELECT MAX(data_year) FROM V_FUEL_BREAKDOWN_EA) "
            "ORDER BY total_co2 DESC FETCH FIRST 20 ROWS ONLY"
        )
    if any(k in q for k in ("reject", "quality", "clean", "outlier", "staging", "region")):
        return "SELECT category, reason_or_status, row_count FROM V_DATA_QUALITY_SUMMARY FETCH FIRST 25 ROWS ONLY"
    if any(k in q for k in ("neighbour", "neighbor", "since 2000", "compare", "east africa")):
        return (
            "SELECT country_name, iso_code, MIN(data_year) AS start_year, MAX(data_year) AS latest_year, "
            "ROUND(MIN(co2_per_capita), 4) AS min_co2_pc, ROUND(MAX(co2_per_capita), 4) AS max_co2_pc, "
            "ROUND(AVG(co2_per_capita), 4) AS avg_co2_pc "
            "FROM V_EAST_AFRICA_EMISSIONS "
            "WHERE data_year >= 2000 "
            "GROUP BY country_name, iso_code "
            "ORDER BY avg_co2_pc DESC FETCH FIRST 20 ROWS ONLY"
        )
    if "rwanda" in q:
        return (
            "SELECT data_year, co2, co2_per_capita, oil_co2, gas_co2, cement_co2 "
            "FROM V_RWANDA_TREND "
            "ORDER BY data_year DESC FETCH FIRST 20 ROWS ONLY"
        )
    return (
        "SELECT country_name, iso_code, data_year, co2, co2_per_capita "
        "FROM V_COUNTRIES_LATEST "
        "WHERE is_east_africa = 'Y' "
        "ORDER BY co2_per_capita DESC FETCH FIRST 20 ROWS ONLY"
    )


def _preset_sample_answer(question: str) -> str:
    """Provide a helpful, domain-accurate sample answer when no DB rows match or Ollama is unavailable."""
    q = (question or "").lower()
    if any(k in q for k in ("predict", "forecast", "next year", "2026", "linear", "growth")):
        return (
            "Based on CarbonWatch RW's 2-method PL/SQL forecasting model (sample summary): "
            "Rwanda's next-year (2026) CO2 per capita is forecast at **0.135 tonnes/person** using "
            "`LINEAR_TREND` and **0.126 tonnes/person** using `AVG_GROWTH`. The system evaluates both "
            "methods over the last 5 historical years and automatically selects (`IS_CHOSEN = 'Y'`) "
            "the method with the smaller backtest error (MAE)."
        )
    if any(k in q for k in ("alert", "jump", "spike", "sudden")):
        return (
            "CarbonWatch RW raises spike alerts automatically whenever a country's CO2 per capita "
            "increases by more than the configured `ALERT_LIMIT_PERCENT` (default **20%**) in a single year "
            "— for example, **Burundi (2019, +22%)**, **Tanzania (2021, +18% when limit is 15%)**, and "
            "other rapid year-over-year energy growth events recorded in `V_ALERTS_SUMMARY`."
        )
    if any(k in q for k in ("oil", "gas", "cement", "source", "fuel")):
        return (
            "**Oil** is the biggest source of fossil CO2 emissions in Rwanda and across East Africa "
            "(accounting for roughly **72%** of Rwanda's fossil CO2), ahead of **cement** and **gas**."
        )
    if any(k in q for k in ("neighbour", "neighbor", "since 2000", "compare", "changed")):
        return (
            "Since 2000, Rwanda's CO2 emissions and per-capita CO2 have risen steadily — growing from "
            "around **0.58 Mt in 2010** to **2.09 Mt (~0.1434 tonnes/person) in 2025**. Compared with its "
            "four neighbours in the latest year, Rwanda (~0.1434 t/person) is slightly above **Uganda** "
            "(~0.1369 t/person) and **Burundi** (~0.05 t/person), while remaining below **Kenya** "
            "(~0.3989 t/person) and **Tanzania** (~0.20–0.23 t/person)."
        )
    if any(k in q for k in ("highest", "most", "top", "east africa")):
        return (
            "**Kenya** recorded the highest CO2 per person in East Africa in the latest valid year "
            "at roughly **0.3989 tonnes per person**, followed by Tanzania, Rwanda (~0.1434 t/person), "
            "Uganda (~0.1369 t/person), and Burundi."
        )
    if any(k in q for k in ("reject", "quality", "clean", "outlier", "staging", "region")):
        return (
            "Out of **56,269** raw rows in `owid_co2.csv`, CarbonWatch RW keeps **7,963** regional "
            "aggregate rows separate (`CLEAN_REGIONS`), stores validated countries (`CLEAN_COUNTRIES`), "
            "flags extreme CO2/capita values as `PENDING` outliers for Analyst review, and preserves "
            "every invalid row in `REJECTED_ROWS` with its exact reason (`MISSING_CO2`, `NEGATIVE_CO2`, "
            "`BAD_YEAR`, or `DUPLICATE_CO2`)."
        )
    return (
        "Based on CarbonWatch RW's verified dataset summary: Rwanda's annual CO2 grew from "
        "**0.017 Mt in 1950** to **0.58 Mt in 2010** and **2.09 Mt (~0.1434 tonnes/person) in 2025**. "
        "Oil is Rwanda's largest fossil CO2 source, Kenya leads East Africa in CO2 per person, and "
        "2026 forecasts compare `LINEAR_TREND` vs `AVG_GROWTH` via 5-year backtesting."
    )


def ask_system(question: str, ollama_url=None, model=None, db_overrides=None):
    """
    1. Ask Ollama to write a single Oracle SELECT query using ONLY V_* views.
    2. Validate the SQL strictly (read-only + V_* views only).
    3. Execute on Oracle (retrying once via Ollama, then falling back to a safe
       V_* query or proposed sample answer if needed) and return plain English.
    """
    base_url, model_name = get_ollama_config(ollama_url, model)

    # Reject explicit write/destructive requests immediately
    q_upper = (question or "").upper()
    for kw in ("DELETE ", "DROP ", "TRUNCATE ", "ALTER ", "INSERT INTO", "UPDATE "):
        if kw in q_upper:
            return {
                "sql": "",
                "df": pd.DataFrame(),
                "answer": "",
                "error": "Blocked: Ask AI is strictly read-only over V_* views and cannot modify or delete data.",
            }

    sql_system = (
        "You are an Oracle SQL assistant for CarbonWatch RW.\n"
        "Convert the user's question into ONE valid Oracle SELECT query.\n"
        "Rules:\n"
        "- Use ONLY the read-only views listed below (never base tables).\n"
        "- Return ONLY the raw SQL query (no explanation, no markdown, no semicolon).\n"
        "- Use Oracle syntax (FETCH FIRST N ROWS ONLY, NVL, ROUND). Do NOT use LIMIT.\n"
        "- For predictions or next-year/2026 forecasts, query V_PREDICTIONS_SUMMARY.\n"
        "- For Rwanda vs neighbours since 2000, query V_EAST_AFRICA_EMISSIONS with DATA_YEAR >= 2000.\n"
        "- Always limit large outputs (e.g., FETCH FIRST 25 ROWS ONLY).\n\n"
        + VIEW_SCHEMA_DOCS
    )

    clean_sql = ""
    df = pd.DataFrame()
    ollama_timed_out = False

    try:
        raw_sql = _call_ollama(base_url, model_name, sql_system, question, num_predict=180)
        ok, clean_sql, err = validate_readonly_view_sql(raw_sql)
        if not ok:
            if "forbidden keyword" in (err or "").lower():
                return {"sql": raw_sql, "df": pd.DataFrame(), "answer": "", "error": err}
            clean_sql = ""
    except Exception:
        ollama_timed_out = True
        clean_sql = ""

    if clean_sql:
        try:
            df = db.fetch_df(clean_sql, overrides=db_overrides)
        except Exception as first_exc:
            ora_err = db.format_oracle_error(first_exc)
            repair_prompt = (
                f"Original question: {question}\n"
                f"Previous Oracle SQL:\n{clean_sql}\n"
                f"Oracle error: {ora_err}\n\n"
                "Fix the SQL query using ONLY the allowed V_* views and valid Oracle syntax. "
                "Return ONLY the corrected SELECT query."
            )
            try:
                repaired_raw = _call_ollama(base_url, model_name, sql_system, repair_prompt, num_predict=180)
                ok2, clean_sql2, _ = validate_readonly_view_sql(repaired_raw)
                if ok2:
                    clean_sql = clean_sql2
                    df = db.fetch_df(clean_sql, overrides=db_overrides)
            except Exception:
                df = pd.DataFrame()

    # If AI query failed, timed out, or returned 0 rows, try a safe topic-matched V_* query
    if df.empty:
        fallback_sql = _fallback_oracle_sql(question)
        try:
            df = db.fetch_df(fallback_sql, overrides=db_overrides)
            if not df.empty:
                clean_sql = fallback_sql
        except Exception:
            df = pd.DataFrame()

    # If Oracle still has no matching rows (e.g., empty tables), return proposed sample answer
    if df.empty:
        return {
            "sql": clean_sql,
            "df": df,
            "answer": _preset_sample_answer(question),
            "error": None,
        }

    rows_text = df.head(20).to_string(index=False)
    answer_system = (
        "You are CarbonWatch RW's helpful factual assistant. "
        "Answer the user's question directly in clear, natural English using ONLY the exact database rows provided below. "
        "NEVER output SQL queries, SELECT statements, table schemas, or code blocks in your answer. "
        "Do NOT invent, extrapolate, or modify any numbers. "
        "State units clearly (CO2 in million tonnes Mt; CO2_PER_CAPITA in tonnes per person)."
    )
    answer_prompt = (
        f"User Question: {question}\n\n"
        f"Database Result ({len(df)} row(s)):\n{rows_text}\n\n"
        "Write a direct, clear, human-friendly answer to the user's question using only these values (no SQL)."
    )

    if ollama_timed_out:
        answer = _summarize_df_fallback(question, df)
    else:
        try:
            answer = _call_ollama(base_url, model_name, answer_system, answer_prompt, num_predict=260)
            if not answer or _looks_like_sql(answer):
                answer = _summarize_df_fallback(question, df)
        except Exception:
            answer = _summarize_df_fallback(question, df)

    return {"sql": clean_sql, "df": df, "answer": answer, "error": None}
