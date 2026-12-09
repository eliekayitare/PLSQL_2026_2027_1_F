import json
import urllib.request
import oracledb
from getpass import getpass

# ==========================================
# HECCMS AI CONFIGURATION
# ==========================================

MODEL = "qwen2.5:1.5b"
OLLAMA_URL = "http://localhost:11434/api/chat"


# ==========================================
# ORACLE DATABASE CONNECTION
# ==========================================

print("\n===== HECCMS AI ASSISTANT =====")

password = getpass("Enter your HECCMS database password: ")

try:
    connection = oracledb.connect(
        user="HECCMS",
        password=password,
        dsn="localhost:1521/XEPDB1"
    )

    print("Oracle database connected successfully!")

except Exception as error:
    print("Database connection failed:", error)
    raise SystemExit


# ==========================================
# DATABASE QUERIES
# ==========================================

QUERIES = {

    "latest_consumption": """
        SELECT TO_CHAR(billing_month, 'Month YYYY'),
               ROUND(total_consumption_kwh, 3)
        FROM vw_monthly_consumption
        ORDER BY billing_month DESC
        FETCH FIRST 1 ROW ONLY
    """,

    "highest_consumption": """
        SELECT TO_CHAR(billing_month, 'Month YYYY'),
               ROUND(total_consumption_kwh, 3)
        FROM vw_monthly_consumption
        ORDER BY total_consumption_kwh DESC
        FETCH FIRST 1 ROW ONLY
    """,

    "latest_cost": """
        SELECT TO_CHAR(billing_month, 'Month YYYY'),
               estimated_cost
        FROM vw_monthly_electricity_cost
        ORDER BY billing_month DESC
        FETCH FIRST 1 ROW ONLY
    """,

    "predictions": """
        SELECT TO_CHAR(prediction_date, 'Month YYYY'),
               prediction_method,
               ROUND(predicted_consumption, 3)
        FROM consumption_predictions
        ORDER BY prediction_date, prediction_method
    """,

    "alerts": """
        SELECT alert_type, severity, alert_message, alert_status
        FROM consumption_alerts
        ORDER BY alert_date DESC
        FETCH FIRST 10 ROWS ONLY
    """,

    "bills": """
        SELECT COUNT(*),
               ROUND(SUM(total_cost), 2),
               SUM(CASE WHEN payment_status = 'UNPAID'
                   THEN 1 ELSE 0 END)
        FROM electricity_bills
    """,

    "trend": """
        SELECT TO_CHAR(billing_month, 'Month YYYY'),
               ROUND(total_consumption_kwh, 3)
        FROM (
            SELECT billing_month, total_consumption_kwh
            FROM vw_monthly_consumption
            ORDER BY billing_month DESC
            FETCH FIRST 6 ROWS ONLY
        )
        ORDER BY billing_month
    """
}


# ==========================================
# AI QUESTION CLASSIFICATION
# ==========================================

def classify_question(question):

    prompt = f"""
You are a question classifier for an electricity monitoring system.

Choose exactly one category from this list:

latest_consumption
highest_consumption
latest_cost
predictions
alerts
bills
trend
unknown

Rules:

- Questions about most recent electricity usage:
  latest_consumption

- Questions about highest electricity usage:
  highest_consumption

- Questions about electricity costs:
  latest_cost

- Questions about forecasts or predicted usage:
  predictions

- Questions about warnings or alerts:
  alerts

- Questions about bills or payments:
  bills

- Questions about consumption trends or increases:
  trend

- Anything else:
  unknown

Return ONLY JSON in this format:

{{"category":"category_name"}}

Question: {question}
"""

    data = json.dumps({
        "model": MODEL,
        "messages": [
            {"role": "user", "content": prompt}
        ],
        "stream": False
    }).encode("utf-8")

    request = urllib.request.Request(
        OLLAMA_URL,
        data=data,
        headers={"Content-Type": "application/json"}
    )

    response = urllib.request.urlopen(request, timeout=120)

    result = json.loads(response.read())

    answer = result["message"]["content"]

    answer = answer.replace("```json", "").replace("```", "").strip()

    return json.loads(answer)["category"]


# ==========================================
# RETRIEVE INFORMATION FROM ORACLE
# ==========================================

def get_database_information(category):

    if category not in QUERIES:
        return None

    cursor = connection.cursor()

    try:
        cursor.execute(QUERIES[category])

        return cursor.fetchall()

    finally:
        cursor.close()


# ==========================================
# GENERATE AI ANSWER
# ==========================================

def generate_answer(question, category, database_data):

    prompt = f"""
You are the official HECCMS electricity monitoring assistant.

Answer the user's question using ONLY the supplied Oracle database results.

STRICT RULES:


1. Never invent or modify database figures.
2. Report electricity consumption in kWh.
3. Report electricity costs as monetary amounts, NEVER as kWh.
4. The cost is based on the demonstration tariff in the database.
5. When reporting predictions, list EACH prediction method separately.
6. Never calculate an average of different prediction methods unless requested.
7. Do not describe different predictions as a range.
8. Clearly identify which prediction belongs to which method.
9. If information is missing, say it is unavailable.
10. Use simple, clear language.
11. Be concise and professional.
12. Never describe a prediction as an actual measurement.
User question:
{question}

Database category:
{category}

Actual Oracle database results:
{database_data}

Provide the answer:
"""

    data = json.dumps({
        "model": MODEL,
        "messages": [
            {"role": "user", "content": prompt}
        ],
        "stream": False
    }).encode("utf-8")

    request = urllib.request.Request(
        OLLAMA_URL,
        data=data,
        headers={"Content-Type": "application/json"}
    )

    response = urllib.request.urlopen(request, timeout=120)

    result = json.loads(response.read())

    return result["message"]["content"]


# ==========================================
# MAIN AI ASSISTANT
# ==========================================

print("\nHECCMS AI is ready!")

print("Ask questions about:")
print("- Electricity consumption")
print("- Electricity costs")
print("- Bills and payments")
print("- Consumption alerts")
print("- Consumption trends")
print("- Electricity predictions")

print("\nType 'exit' to close.\n")


try:

    while True:

        question = input("You: ").strip()

        if question.lower() in ["exit", "quit"]:
            break

        if not question:
            continue

        try:

            # Understand the question
            category = classify_question(question)

            if category not in QUERIES:

                print(
                    "AI: I can answer questions about electricity "
                    "consumption, costs, bills, alerts, trends "
                    "and predictions.\n"
                )

                continue

            # Retrieve actual database information
            database_data = get_database_information(category)

            if not database_data:

                print("AI: No matching information was found.\n")

                continue

            # Generate the response
            answer = generate_answer(
                question,
                category,
                database_data
            )

            print("\nHECCMS AI:", answer, "\n")

        except Exception as error:

            print("An error occurred:", error, "\n")


finally:

    connection.close()

    print("HECCMS AI closed.")