"""
download_weather.py
Step 1 of the data pipeline: download REAL daily weather from Open-Meteo,
one JSON file per site, into data/raw/pristine/.

Run from the project root:   python python/download_weather.py
It is safe to re-run: sites that already have a file are skipped.
"""
import json
import pathlib
import time

import requests

from sites_config import SITES

URL = "https://archive-api.open-meteo.com/v1/archive"   # archive endpoint from the Open-Meteo docs
START, END = "2020-01-01", "2025-12-31"                  # 6 full years (2,192 days per site)
OUT = pathlib.Path("data/raw/pristine")
OUT.mkdir(parents=True, exist_ok=True)

for code, name, district, crop, coop, lat, lon in SITES:
    target = OUT / f"{code}.json"
    if target.exists():
        print(f"skip  {code} (already downloaded)")
        continue

    params = {
        "latitude": lat,
        "longitude": lon,
        "start_date": START,
        "end_date": END,
        "daily": "temperature_2m_max,temperature_2m_min,precipitation_sum,et0_fao_evapotranspiration",
        "timezone": "Africa/Kigali",    # the API requires a timezone when daily values are requested
    }

    response = None
    for attempt in range(1, 4):         # try up to 3 times, waiting longer each time
        response = requests.get(URL, params=params, timeout=60)
        if response.status_code == 200:
            break
        print(f"retry {code}: HTTP {response.status_code} (attempt {attempt})")
        time.sleep(10 * attempt)
    response.raise_for_status()

    data = response.json()
    data["site_code"] = code            # we add our own key so each file says which site it is
    target.write_text(json.dumps(data), encoding="utf-8")
    print(f"saved {code}: {len(data['daily']['time'])} days")
    time.sleep(2)                       # be polite to the free API

print("Done. Next: python python/make_messy_copy.py")
