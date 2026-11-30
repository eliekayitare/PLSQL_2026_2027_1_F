"""
make_messy_copy.py
Step 2 of the data pipeline.

Open-Meteo data is very tidy, so on its own it gives us almost nothing to clean.
This script copies the REAL downloaded data into data/load/ and injects realistic,
SIMULATED faults so the PL/SQL cleaning can be shown live. Every injected fault is
written to docs/dirt_log.csv, and the random seed is fixed so the same faults appear
on every run. Say this openly in your report and demo: real data, simulated faults,
fully documented.

Real nulls that were already in the source are also logged (REAL_NULL_FROM_SOURCE).

Run from the project root:   python python/make_messy_copy.py
Then copy everything in data/load/ into C:\\climate_data (the folder Oracle reads).
"""
import csv
import json
import pathlib
import random

from sites_config import SITES

random.seed(42)                                   # same faults every run
SRC = pathlib.Path("data/raw/pristine")
DST = pathlib.Path("data/load")
DOCS = pathlib.Path("docs")
DST.mkdir(parents=True, exist_ok=True)
DOCS.mkdir(parents=True, exist_ok=True)

log = []   # (file, row_index, column, fault)


def is_num(v):
    return isinstance(v, (int, float))


# ---------------------------------------------------------------
# 1. Weather JSON files
# ---------------------------------------------------------------
for src in sorted(SRC.glob("*.json")):
    d = json.loads(src.read_text(encoding="utf-8"))
    daily = d["daily"]
    n = len(daily["time"])
    fname = src.name

    # log the real nulls first (before we change anything)
    for col in ("temperature_2m_max", "temperature_2m_min", "precipitation_sum", "et0_fao_evapotranspiration"):
        for i, v in enumerate(daily[col]):
            if v is None:
                log.append((fname, i, col, "REAL_NULL_FROM_SOURCE"))

    # shuffle row numbers once, then hand out different rows to each fault type
    pool = list(range(n))
    random.shuffle(pool)

    def take(k):
        chosen = pool[:k]
        del pool[:k]
        return chosen

    for i in take(10):                            # rainfall written as text
        daily["precipitation_sum"][i] = "N/A"
        log.append((fname, i, "precipitation_sum", "RAIN_TEXT_NA"))

    for i in take(10):                            # old-system "no data" code
        daily["precipitation_sum"][i] = -999
        log.append((fname, i, "precipitation_sum", "RAIN_SENTINEL_-999"))

    for i in take(8):                             # unit mix-up: Fahrenheit instead of Celsius
        v = daily["temperature_2m_max"][i]
        if is_num(v):
            daily["temperature_2m_max"][i] = round(v * 9 / 5 + 32, 1)
            log.append((fname, i, "temperature_2m_max", "TEMP_IN_FAHRENHEIT"))

    for i in take(8):                             # European decimal comma, stored as text
        v = daily["temperature_2m_min"][i]
        if is_num(v):
            daily["temperature_2m_min"][i] = str(v).replace(".", ",")
            log.append((fname, i, "temperature_2m_min", "TEMP_COMMA_DECIMAL"))

    for i in take(6):                             # different date format
        y, m, dd = daily["time"][i].split("-")
        daily["time"][i] = f"{dd}/{m}/{y}"
        log.append((fname, i, "time", "DATE_DD_MM_YYYY"))

    for i in take(3):                             # min and max swapped
        a, b = daily["temperature_2m_max"][i], daily["temperature_2m_min"][i]
        if is_num(a) and is_num(b):
            daily["temperature_2m_max"][i], daily["temperature_2m_min"][i] = b, a
            log.append((fname, i, "temperature_2m_max", "MIN_ABOVE_MAX"))

    for i in take(5):                             # duplicate days added at the end of every array
        for col in daily:
            daily[col].append(daily[col][i])
        log.append((fname, i, "time", "DUPLICATE_DAY"))

    (DST / fname).write_text(json.dumps(d), encoding="utf-8")

# ---------------------------------------------------------------
# 2. Sites file (structured CSV source), with simulated faults
# ---------------------------------------------------------------
rows = []
for code, name, district, crop, coop, lat, lon in SITES:
    rows.append([code, name, district, crop, coop, str(lat), str(lon)])

rows[1][2] = "NYARUGURU"                          # shouting district name
rows[3][2] = "  kamonyi "                         # spaces + lower case
rows[6][3] = "coffee "                            # crop with trailing space
rows[11][3] = "Tea"                               # mixed-case crop
rows[4][5] = "-2,08"                              # decimal comma
rows[9][6] = ""                                   # missing longitude
rows.append(list(rows[0]))                        # duplicate site row

for r, what in [(1, "DISTRICT_UPPERCASE"), (3, "DISTRICT_SPACES_LOWERCASE"), (6, "CROP_TRAILING_SPACE"),
                (11, "CROP_MIXED_CASE"), (4, "LATITUDE_COMMA_DECIMAL"), (9, "LONGITUDE_MISSING")]:
    log.append(("sites_raw.csv", r, rows[r][0], what))
log.append(("sites_raw.csv", len(rows) - 1, rows[0][0], "DUPLICATE_SITE_ROW"))

with open(DST / "sites_raw.csv", "w", newline="", encoding="utf-8") as fh:
    w = csv.writer(fh, lineterminator="\n")
    w.writerow(["site_code", "site_name", "district", "crop", "cooperative_name", "latitude", "longitude"])
    w.writerows(rows)

# ---------------------------------------------------------------
# 3. The fault log (your evidence for the report)
# ---------------------------------------------------------------
with open(DOCS / "dirt_log.csv", "w", newline="", encoding="utf-8") as fh:
    w = csv.writer(fh, lineterminator="\n")
    w.writerow(["file", "row_index", "column_or_site", "fault"])
    w.writerows(log)

simulated = [x for x in log if x[3] != "REAL_NULL_FROM_SOURCE"]
print(f"Wrote {len(list(DST.glob('*.json')))} JSON files and sites_raw.csv to {DST}")
print(f"Injected {len(simulated)} simulated faults; {len(log) - len(simulated)} real nulls found in the source.")
print("Details: docs/dirt_log.csv. Now copy data/load/* into C:\\climate_data")
