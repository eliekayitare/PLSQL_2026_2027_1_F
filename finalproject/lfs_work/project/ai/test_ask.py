"""Step 8 checks:  python ai/test_ask.py
1. LFS_AI is read-only (break the rules: every change must FAIL)
2. 31 questions in keyword mode (no Ollama): right question type and right number
3. The same questions + 3 free-form ones with Ollama (used when there is no clear key word)
"""
import time
import oracledb
import ask

def ok(cond):
    return "OK   " if cond else "WRONG"

print("---- 1. The AI account can only read ----")
conn = oracledb.connect(user="lfs_ai", password=ask.AI_PWD, dsn=ask.DSN)
attempts = [
    ("read the answer view V_Q1_TREND",       "SELECT COUNT(*) FROM lfs_owner.v_q1_trend", True),
    ("read the RESPONDENT table",             "SELECT COUNT(*) FROM lfs_owner.respondent", False),
    ("read user passwords (APP_USER)",        "SELECT password_hash FROM lfs_owner.app_user", False),
    ("delete survey data",                    "DELETE FROM lfs_owner.respondent", False),
    ("change a business rule",                "UPDATE lfs_owner.system_parameter SET num_value = 99", False),
    ("change an answer view",                 "UPDATE lfs_owner.v_q1_trend SET youth_rate = 0", False),
    ("drop a table",                          "DROP TABLE lfs_owner.forecast", False),
]
with conn.cursor() as cur:
    for label, sql, allowed in attempts:
        try:
            cur.execute(sql)
            result = "allowed"
            conn.rollback()
        except oracledb.DatabaseError as e:
            result = str(e).split("\n")[0][:70]
        print(f"{ok((result == 'allowed') == allowed)} {label:38} -> {result}")
conn.close()

QUESTIONS = [   # question, expected type, text the answer must contain
    ("What was the youth unemployment rate in 2025?",                 "youth_rate",     "14.7%"),
    ("How has youth unemployment changed since 2017?",                "trend",          "26.5% in 2021"),
    ("How does unemployment differ between women and men in 2025?",   "by_sex",         "17.4%"),
    ("Is unemployment higher in urban or rural areas?",               "by_area",        "rural"),
    ("Urban vs rural in 2019",                                        "by_area",        "not recorded"),
    ("Which district had the highest youth unemployment in 2025?",    "districts_high", "Gicumbi"),
    ("How does education level affect youth unemployment?",           "education",      "Upper secondary 22.6%"),
    ("Which groups of young people are most affected?",               "groups",         "female, urban, upper secondary"),
    ("Which sectors should investors put money in?",                  "sectors",        "Mining"),
    ("What will youth unemployment be in 2030?",                      "forecast",       "12.0%"),
    ("Forecast for young women in 2027",                              "forecast",       "young women"),
    ("Compare 2021 and 2025",                                         "compare",        "down 11.8 points"),
    ("Which forecasting method performed better in backtesting?",     "method",         "Holt"),
    # places, several years, employment
    ("What does youth unemployment look like in Gicumbi?",            "place_rate",     "Gicumbi was 23.8%"),
    ("Youth unemployment in Musanze between 2021 and 2025",           "place_rate",     "Musanze"),
    ("Unemployment in the Northern Province in 2021",                 "place_rate",     "Northern Province"),
    ("Women and men in 2019 and 2025",                                "by_sex",         "In 2019"),
    ("Which province had the highest unemployment in 2021?",          "provinces",      "from highest to lowest"),
    ("Which province had the highest unemployment rate in 29",        "provinces",      "did not understand the year"),
    ("How many young people have a job?",                             "employment",     "had a job"),
    # questions the system must NOT answer with a number
    ("What does youth unemployment look like in",                     "incomplete",     "unfinished"),
    ("Compare 2021 and",                                              "incomplete",     "unfinished"),
    ("Youth unemployment in 2016",                                    "youth_rate",     "only have survey data"),
    ("Forecast for 2035",                                             "forecast",       "only have forecasts"),
    ("What is the youth unemployment in 2018ggg",                     "incomplete",     "did not understand"),
    ("Youth unemployment 2021-2025",                                  "compare",        "down 11.8 points"),
    ("What future unemployment trends are suggested by historical data?", "forecast",   "going down to 12.0% in 2030"),
    ("What future unemployment trends are suggested in 202222",       "forecast",       "did not understand the year"),
    ("What is the capital city of France?",                           "unknown",        "don't have data"),
    ("Who is the president of the USA?",                              "unknown",        "don't have data"),
    ("What is the exchange rate of the dollar?",                      "unknown",        "don't have data"),
]
FREE_FORM = [   # no clear key word: Ollama decides (part 3 only)
    ("How many young people were jobless in 2024?",                   "youth_rate",     "18.5%"),
    ("Do young graduates struggle to get work?",                      "education",      "University"),
    ("Tell me a joke",                                                "unknown",        "don't have data"),
]

for use_llm in (False, True):
    print(f"\n---- {'3. With Ollama (' + ask.MODEL + ')' if use_llm else '2. Keyword mode (no Ollama)'} ----")
    if use_llm and ask.by_ollama("test") is None:
        print("Ollama is not running or the model is missing: start Ollama, run "
              f"'ollama pull {ask.MODEL}', then run this test again.")
        break
    right = 0
    tests = QUESTIONS + FREE_FORM if use_llm else QUESTIONS
    for q, intent, must in tests:
        t = time.time()
        r = ask.ask(q, use_llm)
        # golden rule: an answer with a number must name the Oracle view it came from
        golden = "%" not in r["answer"] or "[Source: Oracle view" in r["answer"]
        good = r["intent"] == intent and must in r["answer"] and golden
        right += good
        print(f"{ok(good)} {time.time() - t:4.1f}s [{r['intent']:14}] {q}   ({r['understood_by']})")
        print(f"            {r['answer']}")
    print(f"Result: {right} of {len(tests)} answered correctly")
