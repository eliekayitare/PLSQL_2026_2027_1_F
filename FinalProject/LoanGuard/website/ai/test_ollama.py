
import requests

url = "http://localhost:11434/api/generate"

payload = {
    "model": "llama3.2:3b",
    "prompt": "You are LoanGuard AI. Explain what a loan default means in two short sentences.",
    "stream": False
}

try:
    response = requests.post(url, json=payload, timeout=180)
    response.raise_for_status()

    result = response.json()

    print("Ollama connection successful!")
    print("\nAI RESPONSE:")
    print(result["response"])

except requests.RequestException as error:
    print("Ollama connection failed:")
    print(error)
