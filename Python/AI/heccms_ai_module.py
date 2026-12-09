import json
import urllib.request
import oracledb

MODEL = "qwen2.5:1.5b"
OLLAMA_URL = "http://localhost:11434/api/chat"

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


def ask_ollama(prompt):
    data = json.dumps({
        "model": MODEL,
        "messages": [{"role": "user", "content": prompt}],
        "stream": False
    }).encode("utf-8")

    request = urllib.request.Request(
        OLLAMA_URL,
        data=data,
        headers={"Content-Type": "application/json"}
    )

    with urllib.request.urlopen(request, timeout=120) as response:
        result = json.loads(response.read())

    return result["message"]["content"]


def classify_question(question):
    prompt = f"""
You classify questions for an electricity monitoring system.

Choose exactly one category:
latest_consumption, highest_consumption, latest_cost,
predictions, alerts, bills, trend, unknown.

Rules:
- Most recent electricity usage: latest_consumption
- Highest electricity usage: highest_consumption
- Electricity costs: latest_cost
- Forecasts or predicted usage: predictions
- Warnings or alerts: alerts
- Bills or payments: bills
- Consumption trends: trend
- Anything else: unknown

Return only JSON:
{{"category":"category_name"}}

Question: {question}
"""

    answer = ask_ollama(prompt)
    answer = answer.replace("```json", "").replace("```", "").strip()

    result = json.loads(answer)
    category = result.get("category", "unknown")

    return category if category in QUERIES else "unknown"


def get_database_information(connection, category):
    if category not in QUERIES:
        return None

    cursor = connection.cursor()

    try:
        cursor.execute(QUERIES[category])
        return cursor.fetchall()
    finally:
        cursor.close()


def generate_answer(question, category, database_data):
    prompt = f"""
You are the official HECCMS electricity monitoring assistant.

Answer using ONLY these Oracle database results.

Rules:
1. Never invent or modify database figures.
2. Report consumption in kWh.
3. Report electricity costs as monetary amounts, NEVER as kWh.
4. Costs use the demonstration tariff in the database.
5. List each prediction method separately.
6. Do not average different prediction methods unless requested.
7. Clearly identify prediction methods.
8. If information is missing, say it is unavailable.
9. Use simple, clear and concise language.
10. Never describe a prediction as an actual measurement.

User question:
{question}

Database category:
{category}

Actual Oracle results:
{database_data}

Answer:
"""

    return ask_ollama(prompt)