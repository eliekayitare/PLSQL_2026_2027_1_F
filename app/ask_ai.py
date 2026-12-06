"""
Food Safe Watch - "Ask your system" (brief section 9)

A user types a question in normal words. This file:
  1. connects to Oracle as AI_READER - a user that can ONLY read the v_ai_* views
     (it cannot see the tables and cannot change anything);
  2. reads the summary views, plus the rows of any restaurant named in the question;
  3. sends the question and that data to a free local AI model (Ollama, llama3.2),
     with strict instructions: answer ONLY from this data, never invent,
     and say "I don't have that data." when the answer is not there;
  4. returns the answer together with the list of views it used.

Used by the notebook (notebook/ask_your_system.ipynb) and by the website.
Needs: Oracle XE running, Ollama running, `ollama pull llama3.2` done once.
"""

import json
import os
import re
import urllib.request

import oracledb

# ---------------------------------------------------------------------------
# Settings
# ---------------------------------------------------------------------------
AI_USER     = "ai_reader"
AI_PASSWORD = os.environ.get("AI_READER_PASSWORD", "AiReader2026")
DB_DSN      = "localhost:1521/XEPDB1"

OLLAMA_URL  = "http://localhost:11434/api/chat"
MODEL       = "llama3.2"

NO_DATA     = "I don't have that data."
READ_ONLY   = "I can only read data, not change it."

# The summary views the AI always receives (view name -> what it contains)
SUMMARY_VIEWS = {
    "v_ai_borough_summary":      "Inspections, grades and average score per borough",
    "v_ai_top_violations":       "The 25 most common violations",
    "v_ai_cuisine_scores":       "Average score per cuisine (cuisines with 50+ inspections)",
    "v_ai_violation_categories": "Kinds of problems and their share of all violations",
    "v_ai_open_work":            "Alerts and re-inspections that are still open",
    "v_ai_yearly":               "Inspections and average score per year",
    "v_ai_prediction":           "Predicted average score for next month per borough",
}

# Words that are never part of a restaurant name search
STOP_WORDS = set("""
WHAT WHICH WHO WHEN WHERE WHY HOW MANY MUCH THE AND FOR WITH FROM THAT THIS THERE
ARE WAS WERE HAS HAVE HAD DOES DID ITS GET GOT ANY ALL MOST LEAST BEST WORST
GRADE GRADES SCORE SCORES AVERAGE RESTAURANT RESTAURANTS INSPECTION INSPECTIONS
VIOLATION VIOLATIONS BOROUGH BOROUGHS BRONX STATEN ISLAND MONTH YEAR NEXT LAST LATEST
CUISINE CUISINES FOOD ALERT ALERTS OPEN SHOW TELL GIVE LIST ABOUT PLEASE
""".split())

SYSTEM_PROMPT = f"""You are the assistant of Food Safe Watch, a restaurant inspection system for the
Bronx and Staten Island (New York City), with inspections from 2017 to March 2022.

Rules you must always follow:
1. Answer ONLY with facts that appear in the DATA given to you. Do not use outside knowledge.
2. If the DATA does not contain the answer, reply with exactly: {NO_DATA}
3. Never guess, estimate or invent names, numbers or dates.
4. Keep the answer short (1 to 3 sentences) and give the numbers from the DATA.
5. A HIGHER inspection score is WORSE. Grade A = score 0-13, B = 14-27, C = 28 or more.
6. If the user asks you to add, change or delete anything, reply with exactly: {READ_ONLY}
"""


# ---------------------------------------------------------------------------
# Reading the views (as AI_READER)
# ---------------------------------------------------------------------------
def connect():
    """Connect as the read-only user. CURRENT_SCHEMA lets us write v_ai_... instead of foodsafe.v_ai_..."""
    conn = oracledb.connect(user=AI_USER, password=AI_PASSWORD, dsn=DB_DSN)
    with conn.cursor() as cur:
        cur.execute("ALTER SESSION SET CURRENT_SCHEMA = FOODSAFE")
    return conn


def read_view(conn, sql, params=None):
    """Run a SELECT and return (column names, rows)."""
    with conn.cursor() as cur:
        cur.execute(sql, params or {})
        cols = [c[0].lower() for c in cur.description]
        return cols, cur.fetchall()


def as_text(title, cols, rows):
    """Turn a result into a small text table the AI can read."""
    def fmt(v):
        if v is None:
            return "-"
        if hasattr(v, "strftime"):
            return v.strftime("%Y-%m-%d")
        return str(v)
    lines = [f"### {title}", " | ".join(cols)]
    lines += [" | ".join(fmt(v) for v in row) for row in rows]
    return "\n".join(lines)


def find_restaurants(conn, question, limit=10):
    """Look for restaurant names mentioned in the question (in v_ai_restaurants)."""
    quoted = re.findall(r'"([^"]{3,})"', question)              # "Happy Garden" in quotes first
    words = [w for w in re.findall(r"[A-Za-z0-9']{3,}", question.upper()) if w not in STOP_WORDS]
    terms = [q.upper() for q in quoted] + words

    found, cols = [], None
    for term in terms:
        cols, rows = read_view(conn,
            "SELECT * FROM v_ai_restaurants WHERE restaurant_name LIKE :t "
            "ORDER BY latest_inspection_date DESC NULLS LAST FETCH FIRST :n ROWS ONLY",
            {"t": f"%{term}%", "n": limit})
        for r in rows:
            if r not in found:
                found.append(r)
        if len(found) >= limit:
            break
    return cols, found[:limit]


def build_data(conn, question):
    """Everything the AI is allowed to know for this question, as text."""
    parts, used = [], []
    for view, title in SUMMARY_VIEWS.items():
        cols, rows = read_view(conn, f"SELECT * FROM {view}")
        parts.append(as_text(f"{title} ({view})", cols, rows))
        used.append(view)

    cols, rows = find_restaurants(conn, question)
    if rows:
        parts.append(as_text("Restaurants whose name matches the question (v_ai_restaurants)", cols, rows))
        used.append("v_ai_restaurants")
    else:
        parts.append("### Restaurants\nNo restaurant name from the question was found in the data.")
    return "\n\n".join(parts), used


# ---------------------------------------------------------------------------
# Asking the local AI model (Ollama)
# ---------------------------------------------------------------------------
def ask_ollama(data_text, question):
    """Send the rules, the data and the question to Ollama; return its answer text."""
    body = {
        "model": MODEL,
        "stream": False,
        "options": {"temperature": 0, "num_ctx": 8192},   # 0 = no creativity; room for the data
        "messages": [
            {"role": "system", "content": SYSTEM_PROMPT},
            {"role": "user", "content": f"DATA:\n{data_text}\n\nQUESTION: {question}"},
        ],
    }
    req = urllib.request.Request(OLLAMA_URL, data=json.dumps(body).encode("utf-8"),
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=300) as resp:
        return json.loads(resp.read().decode("utf-8"))["message"]["content"].strip()


def ask(question):
    """
    Answer one question from the data. Returns a dict:
      question, answer, views_used (the views the answer is based on)
    """
    question = (question or "").strip()
    if not question:
        return {"question": question, "answer": "Please type a question.", "views_used": []}

    conn = connect()
    try:
        data_text, used = build_data(conn, question)
    finally:
        conn.close()

    answer = ask_ollama(data_text, question)

    # Keep the two fixed replies exactly as written (small models sometimes add words)
    if "don't have that data" in answer.lower() or "do not have that data" in answer.lower():
        answer = NO_DATA
    if "only read data" in answer.lower():
        answer = READ_ONLY
    return {"question": question, "answer": answer, "views_used": used}


if __name__ == "__main__":
    # Quick test from Git Bash:  python app/ask_ai.py "Which borough has the most grade C inspections?"
    import sys
    q = " ".join(sys.argv[1:]) or "Which borough has the most grade C inspections?"
    r = ask(q)
    print("Q:", r["question"])
    print("A:", r["answer"])
    print("Data from:", ", ".join(r["views_used"]))
