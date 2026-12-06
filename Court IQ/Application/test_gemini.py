
import os
from dotenv import load_dotenv
from google import genai

load_dotenv()

api_key = os.getenv("GEMINI_API_KEY")

if not api_key:
    print("Gemini API key is missing.")
else:
    try:
        client = genai.Client(api_key=api_key)

        response = client.models.generate_content(
            model="gemini-3.5-flash-lite",
            contents=(
                "You are CourtIQ, an NBA basketball "
                "analysis assistant. Introduce yourself "
                "in two short sentences."
            )
        )

        print("GEMINI CONNECTION SUCCESSFUL!")
        print(response.text)

    except Exception as error:
        print("Gemini connection failed.")
        print(error)
