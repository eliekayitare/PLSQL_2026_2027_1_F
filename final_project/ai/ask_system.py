import os
import re
import requests
from importlib import import_module

DB_DSN     = os.getenv("ORA_DSN", "localhost:1521/XEPDB1")
DB_USER    = os.getenv("ORA_AI_USER", "ai_reader")
DB_PASS    = os.getenv("ORA_AI_PASS", "AiRead_28750#")
OLLAMA_URL = os.getenv("OLLAMA_URL", "http://localhost:11434/api/generate")
MODEL      = os.getenv("OLLAMA_MODEL", "qwen2.5-coder:3b")

SCHEMA_PROMPT = """You are an Oracle 21c SQL assistant for the Rwanda Coffee & Tea Climate Advisor.
Output ONLY a single valid Oracle SELECT query (no markdown fences, no explanation, no trailing semicolon).

Available read-only views and their EXACT columns:
- ai_sites(site_code, site_name, cooperative_name, district_name, crop_name, latitude, longitude)
- ai_weather_recent(site_code, site_name, crop_name, weather_date, temp_max, temp_min, rain_mm, et0_mm)
- ai_alerts(alert_id, site_code, site_name, crop_name, alert_source, severity, status, reading_value, detail, created_at)
- ai_advisories(advisory_id, site_code, site_name, crop_name, status, message_text, approved_at)
- ai_forecasts(site_code, target_date, variable, method, predicted_value, best_method)
- ai_annual_summary(site_code, site_name, crop_name, yr, avg_temp_max, total_rain_mm, rainy_days)
- ai_heat_days(site_code, site_name, crop_name, yr, heat_days)
- ai_best_method(variable, method, mean_abs_error)

CRITICAL RULES:
1. ai_forecasts ONLY has: site_code, target_date, variable, method, predicted_value, best_method (no site_name, no weather_date).
2. In ai_forecasts, variable is ONLY 'RAIN_MM' or 'TEMP_MAX', and best_method is ONLY 'YES' or 'no'.
3. To filter ai_forecasts by district_name or crop_name, JOIN ai_forecasts f JOIN ai_sites s ON s.site_code = f.site_code.
4. Use FETCH FIRST 10 ROWS ONLY when returning lists.
5. Never reference tables outside the list above.
"""

FORBIDDEN_KEYWORDS = re.compile(
    r"\b(INSERT|UPDATE|DELETE|MERGE|DROP|ALTER|CREATE|TRUNCATE|GRANT|REVOKE|EXEC|EXECUTE|CALL)\b",
    re.IGNORECASE,
)

def generate_sql(question: str) -> str:
    resp = requests.post(
        OLLAMA_URL,
        json={
            "model": MODEL,
            "prompt": f"{SCHEMA_PROMPT}\nQuestion: {question}\nSQL:",
            "stream": False,
        },
        timeout=90,
    )
    resp.raise_for_status()
    raw = resp.json()["response"]
    sql = re.sub(r"```sql|```|;", "", raw).strip()

    if not sql.upper().startswith(("SELECT", "WITH")):
        raise ValueError(f"Blocked non-SELECT query: {sql}")
    if FORBIDDEN_KEYWORDS.search(sql) or "--" in sql:
        raise ValueError(f"Blocked unsafe SQL token in: {sql}")
    return sql

def run_query(sql: str):
    oracledb = import_module("oracledb")
    with oracledb.connect(user=DB_USER, password=DB_PASS, dsn=DB_DSN) as conn:
        with conn.cursor() as cur:
            cur.execute(sql)
            cols = [d[0] for d in cur.description]
            rows = cur.fetchall()
            print(" | ".join(cols))
            print("-" * 70)
            if not rows:
                print("(0 rows)")
            for r in rows:
                print(" | ".join(str(x) for x in r))

if __name__ == "__main__":
    print(f"Connected to {DB_DSN} as {DB_USER} | Model: {MODEL}")
    while True:
        q = input("\nAsk Rwanda Climate Advisor (or 'exit'): ").strip()
        if q.lower() in ("exit", "quit"):
            break
        if not q:
            continue
        try:
            sql = generate_sql(q)
            print(f"\n[Generated SQL]\n{sql}\n")
            run_query(sql)
        except Exception as exc:
            print(f"[Error] {exc}")
