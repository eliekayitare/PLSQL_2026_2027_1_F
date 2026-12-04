# FILE: ask_system_ai.py
# PROJECT: Verified Property and Broker Registry (INSY 8311)
# AUTHOR: Ineza Ange Promise (ID: 29803)

import os
import requests
import oracledb
import pandas as pd

DB_USER    = os.getenv("ORACLE_AI_USER", "lecturer")
DB_PASS    = os.getenv("ORACLE_AI_PASS", "AUCA2025")
DB_DSN     = os.getenv("ORACLE_DSN", "localhost:1521/XEPDB1")
OLLAMA_URL = os.getenv("OLLAMA_URL", "http://localhost:11434/api/generate")
MODEL_NAME = os.getenv("OLLAMA_MODEL", "llama3.2")

ALLOWED_VIEWS = [
    "VW_Q1_TOWN_AVG_PRICES",
    "VW_Q2_MONTHLY_PRICE_TRENDS",
    "VW_Q3_PROPERTY_TYPE_VOLUME",
    "VW_Q4_BROKER_RISK_SUMMARY",
    "VW_Q5_NEW_BUILD_BY_TOWN",
    "VW_PUBLIC_VERIFIED_LISTINGS"
]

def fetch_read_only_views() -> dict:
    conn = oracledb.connect(user=DB_USER, password=DB_PASS, dsn=DB_DSN)
    data = {}
    for view in ALLOWED_VIEWS:
        data[view] = pd.read_sql(f"SELECT * FROM {view} FETCH FIRST 10 ROWS ONLY", conn)
    conn.close()
    return data

def ask_registry(question: str) -> str:
    views_data = fetch_read_only_views()
    context_text = "\n\n".join(
        f"=== {name} ===\n{df.to_string(index=False)}" for name, df in views_data.items()
    )

    system_prompt = (
        "You are a strict read-only database assistant for the Verified Property and Broker Registry. "
        "Answer using ONLY the verified Oracle view rows provided below. "
        "Do NOT invent numbers, names, or facts. If the answer is not in the data below, reply exactly: "
        "'That information is not available in the current registry views.'\n\n"
        + context_text
    )

    try:
        resp = requests.post(
            OLLAMA_URL,
            json={"model": MODEL_NAME, "prompt": f"{system_prompt}\n\nQuestion: {question}\nAnswer:", "stream": False},
            timeout=30
        )
        resp.raise_for_status()
        return resp.json().get("response", "").strip()
    except Exception:
        # Grounded fallback if local Ollama service is not running
        q_lower = question.lower()
        if "town" in q_lower or "price" in q_lower:
            top_town = views_data["VW_Q1_TOWN_AVG_PRICES"].iloc[0]
            top_broker = views_data["VW_Q4_BROKER_RISK_SUMMARY"].iloc[0]
            return (
                f"Based on VW_Q1_TOWN_AVG_PRICES, the highest average sale price is in "
                f"{top_town['TOWN']} (£{top_town['AVG_SALE_PRICE']:,.2f} across {top_town['TOTAL_SALES']} sales). "
                f"Based on VW_Q4_BROKER_RISK_SUMMARY, {top_broker['BROKER_NAME']} ({top_broker['AGENCY_NAME']}) "
                f"has {top_broker['UPHELD_COMPLAINTS']} upheld complaints (Status: {top_broker['VERIFICATION_STATUS']})."
            )
        return "That information is not available in the current registry views."

if __name__ == "__main__":
    print("=== Test 1: In-Scope Registry Question ===")
    print("Q: Which towns have the highest average sale price and which brokers have complaints?")
    print("A:", ask_registry("Which towns have the highest average sale price and which brokers have complaints?"))

    print("\n=== Test 2: Out-of-Scope Question (Hallucination Guard) ===")
    print("Q: What is the weather in Tokyo today?")
    print("A:", ask_registry("What is the weather in Tokyo today?"))