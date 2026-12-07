"""
AgriTrack Rwanda - web/ai.py
"Ask the AI": plain-language questions, plain-language answers.

The AI (Google Gemini) never touches the database. The website reads the
facts from Oracle through the packages (as AGRITRACK_WEB, with the user's
role), turns them into short sentences, and sends them to Gemini with the
question. Gemini must answer from those facts only.

Settings in .env:
    GEMINI_API_KEY=your key from https://aistudio.google.com
    GEMINI_MODEL=gemini-3.5-flash      (any Gemini model your key may use)
"""
import os
import time

from dotenv import load_dotenv

load_dotenv()

INSTRUCTIONS = """You are the assistant of AgriTrack Rwanda, a system holding
Rwandan farm survey data (NISR Seasonal Agricultural Survey 2024 Season A and
Agricultural Household Survey 2024).

Rules:
- Answer ONLY from the FACTS given below. Do not invent numbers.
- If the facts do not contain the answer, say so plainly and say which
  question you can answer instead.
- These are totals of the SURVEYED farms and households (a sample), not
  national totals. Say so when you give totals.
- Write for a farmer or an officer: short, plain sentences, no jargon,
  numbers rounded and with units (kg, tonnes, litres, %).
- Answer in the same language as the question (English, Kinyarwanda or French).
- At most 6 sentences, or a short list if the question asks for one.
"""


def _num(value, digits=0):
    if value is None:
        return "-"
    return f"{value:,.{digits}f}"


# the facts change rarely: keep them 5 minutes per role, so the next
# questions do not read the 9 reports from Oracle again
_FACTS_CACHE = {}
_FACTS_SECONDS = 300


def build_facts(report, role="ANY"):
    """
    Read the facts from Oracle and write them as short lines of text.
    `report` is db.report, so every read goes through the packages and the
    user's role (an ANALYST gets the forecast, a DATA_ENTRY user does not).
    Returns (facts_text, list_of_sources).
    """
    cached = _FACTS_CACHE.get(role)
    if cached and time.time() - cached[0] < _FACTS_SECONDS:
        return cached[1], cached[2]

    lines, sources = [], []

    s = report("pkg_reports.summary")[0]
    lines.append(
        f"Survey totals: {_num(s['FARMERS'])} farmers, {_num(s['PLOTS'])} plots, "
        f"{_num(s['HARVEST_TONNES'])} tonnes harvested, {s['CROPS']} crops; "
        f"{_num(s['HOUSEHOLDS'])} households keeping {_num(s['ANIMALS'])} animals and "
        f"producing {_num(s['MILK_LITRES'])} litres of milk in 12 months; "
        f"{s['OPEN_ALERTS']} data alerts open.")
    sources.append("summary")

    crops = report("pkg_reports.top_crops")
    lines.append("Top 10 crops by harvest (tonnes, number of farmers, middle yield t/ha): " +
                 "; ".join(f"{c['CROP_NAME']} {_num(c['TONNES'])} t, {_num(c['FARMERS'])} farmers, "
                           f"{c['MEDIAN_YIELD_T_HA']} t/ha" for c in crops) + ".")
    sources.append("top_crops")

    districts = report("pkg_reports.harvest_by_district")
    lines.append("Harvest by district (tonnes, farmers): " +
                 "; ".join(f"{d['DISTRICT_NAME']} ({d['PROVINCE_NAME']}) {_num(d['TONNES'])} t, "
                           f"{_num(d['FARMERS'])} farmers" for d in districts) + ".")
    sources.append("districts")

    uses = report("pkg_reports.harvest_use_shares")
    lines.append("What farmers do with their harvest (% of all kg): " +
                 "; ".join(f"{u['USE_NAME']} {u['PCT']}%" for u in uses) + ".")
    sources.append("harvest_use")

    losses = report("pkg_reports.loss_by_crop")
    lines.append("Crops losing the biggest share of their harvest: " +
                 "; ".join(f"{l['CROP_NAME']} {l['LOSS_PCT']}%" for l in losses) + ".")
    sources.append("losses")

    sexes = report("pkg_reports.farmers_by_sex")
    lines.append("Small-scale individual farmers by sex: " +
                 "; ".join(f"{x['SEX']}: {_num(x['FARMERS'])} farmers, average harvest "
                           f"{_num(x['AVG_HARVEST_KG'])} kg, {x['SOLD_PCT']}% sold" for x in sexes) + ".")
    sources.append("sex")

    animals = report("pkg_reports.livestock_by_species")
    lines.append("Animals kept (animals, households): " +
                 "; ".join(f"{a['SPECIES']} {_num(a['ANIMALS'])}, {_num(a['HOUSEHOLDS'])} households"
                           for a in animals) + ".")
    sources.append("livestock")

    milk = report("pkg_reports.milk_by_month")
    lines.append("Milk by month (litres produced, litres sold): " +
                 "; ".join(f"{m['MONTH_LABEL']} {_num(m['LITRES'])} L, {_num(m['LITRES_SOLD'])} L sold"
                           for m in milk) + ".")
    sources.append("milk")

    try:                                    # only roles allowed to see predictions
        forecast = [f for f in report("pkg_forecast.milk_forecast", 6) if f["KIND"] == "FORECAST"]
        if forecast:
            lines.append(
                f"Milk forecast (straight-line trend, R2 = {forecast[0]['R2']}, "
                f"{_num(forecast[0]['LITRES_PER_MONTH'])} litres per month): " +
                "; ".join(f"{f['MONTH_LABEL']} {_num(f['LITRES'])} L" for f in forecast) + ".")
            sources.append("forecast")
    except Exception:
        pass

    facts = "\n".join(lines)
    _FACTS_CACHE[role] = (time.time(), facts, sources)
    return facts, sources


def ask_gemini(question, facts):
    """Send the question and the facts to Gemini; return the answer text."""
    key = os.getenv("GEMINI_API_KEY")
    if not key:
        raise RuntimeError("The AI is not set up yet: add GEMINI_API_KEY to the .env file.")

    from google import genai                 # imported here: the site works even without it
    from google.genai import types

    client = genai.Client(api_key=key)
    model = os.getenv("GEMINI_MODEL", "gemini-3.5-flash")
    contents = f"FACTS:\n{facts}\n\nQUESTION: {question}"
    try:
        # "thinking" makes newer models slower; these questions are simple
        config = types.GenerateContentConfig(
            system_instruction=INSTRUCTIONS, temperature=0.2, max_output_tokens=400,
            thinking_config=types.ThinkingConfig(thinking_level="low"))
        response = client.models.generate_content(model=model, contents=contents, config=config)
    except Exception as e:
        if "thinking" not in str(e).lower():
            raise
        # this model does not accept the thinking setting: ask without it
        config = types.GenerateContentConfig(
            system_instruction=INSTRUCTIONS, temperature=0.2, max_output_tokens=400)
        response = client.models.generate_content(model=model, contents=contents, config=config)
    answer = (response.text or "").strip()
    if not answer:
        raise RuntimeError("The AI gave an empty answer. Please ask again in other words.")
    return answer