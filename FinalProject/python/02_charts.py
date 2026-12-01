# charts and findings, all numbers come from the views and the predictions table
import os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd
from db import connect

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "charts")
os.makedirs(OUT, exist_ok=True)

conn = connect()

def query(sql):
    cur = conn.cursor()
    cur.execute(sql)
    cols = [c[0].lower() for c in cur.description]
    return pd.DataFrame(cur.fetchall(), columns=cols)

def save(name):
    plt.tight_layout()
    plt.savefig(os.path.join(OUT, name), dpi=150)
    plt.close()
    print("saved", name)

plt.rcParams.update({"font.size": 10, "axes.grid": True, "grid.color": "#cccccc", "grid.linewidth": 0.5})

dtp3 = query("select country, iso3, year, coverage_pct from v_coverage_history where vaccine = 'DTP3'")

# chart 1 (question 2): rwanda since 2000, compared with its neighbours and the average of all countries
plt.figure(figsize=(8, 4.5))
styles = {"RWA": ("-", "o"), "UGA": ("--", "s"), "BDI": ("-.", "^"), "COD": (":", "d"), "TZA": ((0, (5, 1, 1, 1, 1, 1)), "v")}
for iso, (ls, mk) in styles.items():
    d = dtp3[(dtp3.iso3 == iso) & (dtp3.year >= 2000)].sort_values("year")
    plt.plot(d.year, d.coverage_pct, linestyle=ls, marker=mk, markersize=3, color="black", label=d.country.iloc[0])
avg = dtp3.groupby("year").coverage_pct.mean()
avg2 = avg[avg.index >= 2000]
plt.plot(avg2.index, avg2.values, "-", color="gray", linewidth=3, label="average of all countries")
plt.axhline(95, color="black", linewidth=0.8)
plt.text(2000.3, 95.8, "target 95%", fontsize=8)
plt.xlabel("year"); plt.ylabel("DTP3 coverage (%)"); plt.ylim(0, 102)
plt.title("Rwanda and its neighbours: DTP3 coverage since 2000"); plt.legend(loc="lower right", fontsize=8)
save("chart1_dtp3_over_time.png")

# chart 2: the countries with the most children not vaccinated, latest year
gap = query("select country, year, dtp3_coverage, estimated_unvaccinated from v_latest_gap order by estimated_unvaccinated desc")
top = gap.head(10).iloc[::-1]
plt.figure(figsize=(8, 4.5))
plt.barh(top.country, top.estimated_unvaccinated / 1000, color="gray", edgecolor="black")
plt.xlabel("estimated children not vaccinated with DTP3 (thousands, births of the year)")
plt.title("Where the unvaccinated children are (year " + str(int(top.year.iloc[0])) + ")")
save("chart2_unvaccinated_children.png")

# chart 3: how many countries are under 80 percent each year
low = dtp3[dtp3.coverage_pct < 80].groupby("year").size().reindex(sorted(dtp3.year.unique()), fill_value=0)
plt.figure(figsize=(8, 4.5))
plt.bar(low.index, low.values, color="gray", edgecolor="black")
plt.xlabel("year"); plt.ylabel("number of countries"); plt.title("Countries with DTP3 coverage under 80%")
save("chart3_countries_under_80.png")

# chart 4: the two prediction methods compared on the past years
# the errors are rebuilt here from the saved predictions of the target year for the lowest countries
pred = query("""select c.name as country, p.method, p.predicted_pct, p.error_mae, p.is_best
                from predictions p join countries c on c.country_id = p.country_id
                join vaccines v on v.vaccine_id = p.vaccine_id and v.code = 'DTP3'
                where p.target_year = 2026""")
mae = pred.groupby("method").error_mae.first()
plt.figure(figsize=(5, 4))
plt.bar(mae.index, mae.values, color=["white", "gray"], edgecolor="black")
for i, v in enumerate(mae.values):
    plt.text(i, v + 0.05, str(v), ha="center")
plt.ylabel("mean absolute error (points)"); plt.title("Backtest 2019 to 2025: error of each method")
save("chart4_method_error.png")

# chart 5: the 10 lowest predicted coverages for 2026 against the last real value
best = pred[pred.is_best == "Y"].merge(dtp3[dtp3.year == 2025][["country", "coverage_pct"]], on="country")
low10 = best.sort_values("predicted_pct").head(10).iloc[::-1]
plt.figure(figsize=(8, 4.5))
ypos = range(len(low10))
plt.barh([y + 0.2 for y in ypos], low10.coverage_pct, height=0.4, color="white", edgecolor="black", label="real 2025")
plt.barh([y - 0.2 for y in ypos], low10.predicted_pct, height=0.4, color="gray", edgecolor="black", label="predicted 2026")
plt.yticks(list(ypos), low10.country)
plt.xlabel("DTP3 coverage (%)"); plt.title("Lowest predicted coverage for 2026"); plt.legend(loc="lower right", fontsize=8)
save("chart5_predicted_lowest.png")

# chart 6 (question 3): how far each vaccine is behind DTP3 in the latest year, average of the countries that report it
cov = query("select country, vaccine, year, coverage_pct from v_coverage_history")
last_year = int(cov.year.max())
wide = cov[cov.year == last_year].pivot(index="country", columns="vaccine", values="coverage_pct")
wide = wide.dropna(subset=["DTP3"])
gaps = {v: (wide[v] - wide["DTP3"]).dropna() for v in wide.columns if v != "DTP3"}
avg_gap = pd.Series({v: g.mean() for v, g in gaps.items()}).sort_values(ascending=False)
plt.figure(figsize=(8, 4.5))
plt.barh(avg_gap.index, avg_gap.values, color="gray", edgecolor="black")
plt.axvline(0, color="black", linewidth=0.8)
plt.xlabel("average difference to DTP3 (percentage points, negative = behind DTP3)")
plt.title("Which vaccines fall behind DTP3 (year " + str(last_year) + ")")
save("chart6_vaccines_behind_dtp3.png")

# the numbers behind the three findings
print()
total = gap.estimated_unvaccinated.sum()
top5 = gap.head(5)
print("FINDING 1: the 5 countries", ", ".join(top5.country), "have", int(top5.estimated_unvaccinated.sum()),
      "of", int(total), "estimated unvaccinated children =", round(100 * top5.estimated_unvaccinated.sum() / total, 1), "percent")
c = dtp3.groupby("year").apply(lambda d: (d.coverage_pct < 80).sum())
print("FINDING 2: countries under 80 percent, 2019:", int(c.get(2019, 0)), "2021:", int(c.get(2021, 0)),
      "2024:", int(c.get(2024, 0)), "2025:", int(c.get(2025, 0)))
a = avg.round(1)
print("average dtp3 of all countries, 2019:", a.get(2019), "2021:", a.get(2021), "2025:", a.get(2025))
drop = dtp3[dtp3.year.isin([2019, 2021])].pivot(index="country", columns="year", values="coverage_pct").dropna()
drop["change"] = drop[2021] - drop[2019]
print("biggest falls 2019 to 2021:")
print(drop.sort_values("change").head(5).round(1).to_string())
r = dtp3[dtp3.iso3 == "RWA"].set_index("year").coverage_pct
reached = (dtp3[dtp3.year == 2025].coverage_pct >= 95).sum()
print("FINDING 3: rwanda 2025:", r.get(2025), "average of all countries 2025:", a.get(2025),
      "countries that reach the 95 percent target in 2025:", int(reached), "of", int((dtp3.year == 2025).sum()))
print()
print("QUESTION 2: rwanda and its neighbours,", last_year, "and 2000:")
for iso in ["RWA", "UGA", "BDI", "COD", "TZA"]:
    x = dtp3[dtp3.iso3 == iso].set_index("year").coverage_pct
    print("  ", iso, "2000:", x.get(2000), last_year, ":", x.get(last_year))
print("QUESTION 3: average gap to DTP3 in", last_year, "(points) and number of countries that report the vaccine:")
for v in avg_gap.index:
    print("  ", v, round(avg_gap[v], 1), "countries:", len(gaps[v]))
worst = avg_gap.index[-1]
print("the countries where", worst, "is furthest behind DTP3:")
print((wide[worst] - wide["DTP3"]).dropna().sort_values().head(5).round(1).to_string())
conn.close()
