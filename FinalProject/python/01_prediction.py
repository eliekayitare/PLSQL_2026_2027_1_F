# prediction of the dtp3 coverage of next year for each country, two methods compared
import numpy as np
from db import connect

TARGET_YEAR = 2026      # the year we predict
WINDOW = 5              # the method looks at the last 5 years
ALPHA = 0.5             # weight of the newest value in the smoothing
BACKTEST_YEARS = range(2019, 2026)   # years we pretend not to know, to measure the error

def linear(years, values, target):
    # a straight line through the last years, extended to the target year
    slope, intercept = np.polyfit(years, values, 1)
    return slope * target + intercept

def smoothing(years, values, target):
    # exponential smoothing: new values count more than old ones, the last level is the forecast
    level = values[0]
    for v in values[1:]:
        level = ALPHA * v + (1 - ALPHA) * level
    return level

METHODS = {"LINEAR": linear, "SMOOTHING": smoothing}

def clip(x):
    return float(min(100, max(0, x)))

conn = connect()
cur = conn.cursor()

# the history of dtp3 coverage, read from the view
cur.execute("""select c.country_id, h.country, h.year, h.coverage_pct
               from v_coverage_history h join countries c on c.iso3 = h.iso3
               where h.vaccine = 'DTP3' order by c.country_id, h.year""")
data = {}
for cid, name, year, pct in cur:
    data.setdefault(cid, {"name": name, "points": {}})["points"][year] = float(pct)
cur.execute("select vaccine_id from vaccines where code = 'DTP3'")
vaccine_id = cur.fetchone()[0]

def window_before(points, year):
    # the last WINDOW values before the given year
    years = sorted(y for y in points if y < year)[-WINDOW:]
    return years, [points[y] for y in years]

# the backtest: predict years we already know and compare with the real value
errors = {m: [] for m in METHODS}
for cid, info in data.items():
    for y in BACKTEST_YEARS:
        if y not in info["points"]:
            continue
        years, values = window_before(info["points"], y)
        if len(years) < WINDOW:
            continue
        for m, f in METHODS.items():
            errors[m].append(abs(clip(f(years, values, y)) - info["points"][y]))

mae = {m: float(np.mean(e)) for m, e in errors.items()}
best = min(mae, key=mae.get)
print("backtest on", len(errors["LINEAR"]), "predictions of the years", BACKTEST_YEARS[0], "to", BACKTEST_YEARS[-1])
for m in METHODS:
    print(" ", m, "mean absolute error:", round(mae[m], 2), "points")
print("best method:", best)

# the real prediction of the target year
rows = []
forecast_best = []
for cid, info in data.items():
    points = info["points"]
    if (TARGET_YEAR - 1) not in points:
        continue
    years, values = window_before(points, TARGET_YEAR)
    if len(years) < WINDOW:
        continue
    for m, f in METHODS.items():
        pct = round(clip(f(years, values, TARGET_YEAR)), 2)
        rows.append((cid, vaccine_id, TARGET_YEAR, m, pct, round(mae[m], 2), "Y" if m == best else "N"))
        if m == best:
            forecast_best.append((pct, points[TARGET_YEAR - 1], info["name"]))

# the saving and the alerts go through the plsql package, which checks the role of the person
cur.callproc("security_pkg.login", ["officer1", "Pass2026"])
cur.executemany("begin prediction_pkg.save_prediction(:1, :2, :3, :4, :5, :6, :7); end;", rows)
created = cur.var(int)
cur.execute("begin :n := prediction_pkg.create_predicted_alerts(:y); end;", {"n": created, "y": TARGET_YEAR})
conn.commit()
cur.callproc("security_pkg.logout")
print("predictions saved:", len(rows), "for", len(rows) // 2, "countries")
print("alerts created:", created.getvalue())

print("the 10 lowest predicted coverages for", TARGET_YEAR, "(best method):")
for pct, last, name in sorted(forecast_best)[:10]:
    print("  ", name, "predicted", pct, "last real", last)
conn.close()
