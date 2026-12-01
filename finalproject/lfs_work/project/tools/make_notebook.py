"""Builds notebook/analysis.ipynb (charts + findings). Run once: python tools/make_notebook.py"""
from pathlib import Path
import nbformat as nbf

cells = []
md = lambda t: cells.append(nbf.v4.new_markdown_cell(t))
code = lambda t: cells.append(nbf.v4.new_code_cell(t))

md("""# Rwanda Youth Employment – answers, charts and findings
**INSY 8311 final project – Rwigamba Irakoze Corban (20251SEN254)**

All numbers come from the Oracle **views** (`V_Q1_…` to `V_Q6_…`) and the `FORECAST` table, which hold **weighted** rates
(business rule 7). This notebook only reads and draws; it never changes data.

Before running: `pip install oracledb pandas matplotlib` and make sure Oracle XE is running.""")

code("""import oracledb, pandas as pd, matplotlib.pyplot as plt
from pathlib import Path

# read-only use: we only SELECT from views
conn = oracledb.connect(user="lfs_owner", password="Owner#2026", dsn="localhost:1521/XEPDB1")
CHARTS = Path("../docs/charts"); CHARTS.mkdir(parents=True, exist_ok=True)

def load(view):
    \"\"\"Read one view into a table (column names in lower case).\"\"\"
    with conn.cursor() as cur:
        cur.execute(f"SELECT * FROM {view}")
        return pd.DataFrame(cur.fetchall(), columns=[d[0].lower() for d in cur.description])

def save(fig, name):
    fig.tight_layout(); fig.savefig(CHARTS / name, dpi=120); plt.show()

YEAR = 2025   # the year for the district and group charts: change to any year 2017-2025, then Run All

plt.rcParams.update({"figure.figsize": (9, 4.5), "axes.grid": True, "grid.alpha": .3,
                     "axes.spines.top": False, "axes.spines.right": False})""")

md("## Q1 – What is youth unemployment today, and how has it changed since 2017?")
code("""trend = load("v_q1_trend").sort_values("survey_year")
last = trend.iloc[-1]
for r in trend.itertuples():
    print(f"Youth (16-30) unemployment in {r.survey_year}: {r.youth_rate:.1f}%  (all ages: {r.unemployment_rate:.1f}%)")
fig, ax = plt.subplots()
ax.plot(trend.survey_year, trend.youth_rate, marker="o", lw=2.5, label="Youth 16-30")
ax.plot(trend.survey_year, trend.unemployment_rate, marker="o", label="All 16+")
ax.plot(trend.survey_year, trend.adult_rate, marker="o", ls="--", label="Adults 31+")
for x, y in zip(trend.survey_year, trend.youth_rate):
    ax.annotate(f"{y:.1f}", (x, y), textcoords="offset points", xytext=(0, 7), ha="center", fontsize=8)
ax.set(title="Unemployment rate in Rwanda, 2017-2025 (weighted)", xlabel="Survey year", ylabel="Unemployment rate (%)")
ax.legend(); save(fig, "q1_trend.png")
trend""")

code("""fig, ax = plt.subplots()
ax.plot(trend.survey_year, trend.youth_participation, marker="o", lw=2.5, label="Labour force participation")
ax.plot(trend.survey_year, trend.youth_employment_ratio, marker="o", lw=2.5, label="Employment-to-population")
ax.set(title="Youth (16-30): who is in the labour market, and who has a job", xlabel="Survey year", ylabel="% of all youth")
ax.legend(); save(fig, "q1_participation.png")
trend[["survey_year", "youth_participation", "youth_employment_ratio"]]""")

md("## Q2 – How does unemployment differ by sex and location?")
code("""sex = load("v_q2_by_sex").pivot(index="survey_year", columns="sex", values="youth_rate")
fig, ax = plt.subplots()
ax.plot(sex.index, sex["Female"], marker="o", lw=2.5, label="Young women")
ax.plot(sex.index, sex["Male"], marker="o", lw=2.5, label="Young men")
ax.fill_between(sex.index, sex["Male"], sex["Female"], alpha=.12)
ax.set(title="Youth (16-30) unemployment by sex", xlabel="Survey year", ylabel="Unemployment rate (%)")
ax.legend(); save(fig, "q2_sex.png")
sex.assign(gap=sex["Female"] - sex["Male"]).round(2)""")

code("""area = load("v_q2_by_area").pivot(index="survey_year", columns="area", values="youth_rate")
ax = area.plot(kind="bar", rot=0, title="Youth unemployment, urban vs rural (2019: not recorded)")
ax.set(xlabel="Survey year", ylabel="Unemployment rate (%)"); save(ax.figure, "q2_area.png")
area""")

code("""dist = load("v_q2_by_district").query("survey_year == @YEAR").sort_values("youth_rate")
fig, ax = plt.subplots(figsize=(8, 8))
ax.barh(dist.district_name, dist.youth_rate)
for i, (r, n) in enumerate(zip(dist.youth_rate, dist.youth_sample)):
    ax.text(r + .2, i, f"{r:.1f}%  (n={n})", va="center", fontsize=8)
ax.set(title=f"Youth unemployment by district, {YEAR}", xlabel="Unemployment rate (%)",
       xlim=(0, dist.youth_rate.max() * 1.3))
save(fig, f"q2_district_{YEAR}.png")""")

md("## Q3 – How do employment outcomes differ by education level?")
code("""edu = load("v_q3_by_education")
order = ["None / incomplete primary", "Primary", "Lower secondary", "Upper secondary", "University"]
years = [2017, 2021, 2025]
piv = edu[edu.survey_year.isin(years)].pivot(index="education", columns="survey_year", values="youth_rate").loc[order]
ax = piv.rename(index={order[0]: "None /\\nincomplete primary"}).plot(
    kind="bar", rot=0, title="Youth unemployment by education completed")
ax.legend(title="Year")
ax.set(xlabel="", ylabel="Unemployment rate (%)"); save(ax.figure, "q3_education.png")
piv""")

md("## Q4 – Which groups of young people face the highest unemployment? (chosen YEAR, groups of ≥100 people)")
code("""grp = load("v_q4_high_risk_groups").query("survey_year == @YEAR").sort_values("rank_in_year").head(10)
grp["group"] = grp.sex + ", " + grp.area + ", " + grp.education
fig, ax = plt.subplots(figsize=(9, 5))
ax.barh(grp.group[::-1], grp.youth_rate[::-1])
ax.set(title=f"Top 10 youth groups by unemployment rate, {YEAR}", xlabel="Unemployment rate (%)")
save(fig, f"q4_groups_{YEAR}.png")
grp[["rank_in_year", "group", "youth_rate", "sample_size"]]""")

md("## Q5 – Which sectors are creating jobs for young people, and what evidence supports investing in them?")
code("""ev = load("v_q5_sector_evidence").dropna(subset=["evidence_score"])
fig, ax = plt.subplots(figsize=(10, 6))
colors = ev.evidence_score.map({3: "tab:green", 2: "tab:orange", 1: "tab:gray", 0: "tab:red"})
ax.scatter(ev.growth_pct, ev.youth_share, s=ev.jobs / 2500, c=colors, alpha=.6, edgecolor="k")
for _, r in ev.iterrows():
    ax.annotate(r.sector_name.split(",")[0].split(" and ")[0], (r.growth_pct, r.youth_share), fontsize=8,
                xytext=(5, 5), textcoords="offset points")
ax.axvline(ev.national_growth_pct.iloc[0], ls="--", c="k", lw=1)
ax.axhline(ev.national_youth_share.iloc[0], ls="--", c="k", lw=1)
ax.set(title=f"Sectors: job growth {int(ev.base_year.iloc[0])}-{int(ev.last_year.iloc[0])} vs youth share "
             "(bubble = jobs, green = 3/3 criteria)",
       xlabel="Job growth (%)  - dashed line = national", ylabel="Youth share of jobs (%)  - dashed line = national")
save(fig, "q5_sector_evidence.png")
ev.sort_values(["evidence_score", "growth_pct"], ascending=False)[
    ["sector_name", "jobs", "growth_pct", "youth_share", "median_income", "evidence_score", "evidence"]]""")

md("""## Q6 – What will youth unemployment be up to 2030, and which method is more reliable?
`FORECAST_PKG` (Oracle) tried two methods: a straight **linear** trend and **Holt** smoothing with a damped trend
(recent years count more, and the trend slows down further ahead).
**Backtest:** each method predicted 2023-2025 using only 2017-2022; the smaller average miss (MAE) wins.
The shaded band is the forecast ± that MAE. The backtest covers 3 years ahead, so 2029-2030 are a direction, not a tested number.""")
code("""fc = load("forecast").query("indicator_code == 'YOUTH_UR'")
series = load("v_q6_series")
limit = load("system_parameter").set_index("param_code").num_value["YOUTH_UR_ALERT_PCT"]
backtest = fc[fc.target_year == fc.target_year.min()].pivot(index="group_value", columns="method", values="backtest_mae")
chosen = fc[fc.is_selected == "Y"].sort_values("target_year")
nat = chosen[chosen.group_value == "ALL"]
print(f"Better method: {nat.method.iloc[0]} (MAE {nat.backtest_mae.iloc[0]:.2f} points). Youth unemployment forecast: "
      + ", ".join(f"{r.predicted_value:.1f}% in {r.target_year}" for r in nat.itertuples())
      + f" (alert limit {limit:g}%).")

fig, ax = plt.subplots(figsize=(10, 5))
for g, label in [("ALL", "All youth"), ("Female", "Young women"), ("Male", "Young men")]:
    s = series[series.group_value == g].sort_values("survey_year")
    f = chosen[chosen.group_value == g]
    line, = ax.plot(s.survey_year, s.youth_rate, marker="o", lw=2.5 if g == "ALL" else 1.5, label=label)
    x = [s.survey_year.iloc[-1]] + list(f.target_year)
    y = [s.youth_rate.iloc[-1]] + list(f.predicted_value)
    ax.plot(x, y, ls="--", marker="o", c=line.get_color())
    mae = f.backtest_mae.iloc[0]
    low  = [y[0]] + [v - mae for v in y[1:]]     # the band opens from the last real value
    high = [y[0]] + [v + mae for v in y[1:]]
    ax.fill_between(x, low, high, color=line.get_color(), alpha=.08)
ax.axhline(limit, c="red", lw=1, ls=":", label=f"Alert limit ({limit:g}%)")
ax.axvline(s.survey_year.iloc[-1] + .5, c="gray", lw=1)
ax.set(title="Youth unemployment: actual (solid) and forecast (dashed, ± backtest error)",
       xlabel="Year", ylabel="Unemployment rate (%)")
ax.legend(); save(fig, "q6_forecast.png")
backtest.assign(better=backtest.idxmin(axis=1))""")

md("## The findings (computed, not typed)")
code("""f_years = (sex["Female"] > sex["Male"]).sum()
gap = (sex["Female"] - sex["Male"]).mean()
top_edu = edu.loc[edu.groupby("survey_year").youth_rate.idxmax(), ["survey_year", "education", "youth_rate"]]
n_upper = (top_edu.education == "Upper secondary").sum()
peak = trend.loc[trend.youth_rate.idxmax()]
last = trend.iloc[-1]

print(f"1. Young women are more unemployed than young men in {f_years} of {len(sex)} years "
      f"(average gap {gap:.1f} points; 2025: {sex['Female'].iloc[-1]:.1f}% vs {sex['Male'].iloc[-1]:.1f}%).")
print(f"2. Upper-secondary graduates have the highest youth unemployment in {n_upper} of {len(top_edu)} years "
      f"(2025: {edu.query('survey_year==2025 and edu_level_id==4').youth_rate.iloc[0]:.1f}% vs "
      f"{edu.query('survey_year==2025 and edu_level_id==1').youth_rate.iloc[0]:.1f}% for no schooling).")
print(f"3. Youth unemployment peaked at {peak.youth_rate:.1f}% in {int(peak.survey_year)} and fell to "
      f"{last.youth_rate:.1f}% in {int(last.survey_year)}, the lowest of the 9 years; "
      f"youth are still {last.youth_rate / last.adult_rate:.1f}x more unemployed than adults. "
      f"The fall is real job growth: youth participation rose from {peak.youth_participation:.1f}% to "
      f"{last.youth_participation:.1f}% and the share of youth with a job from "
      f"{peak.youth_employment_ratio:.1f}% to {last.youth_employment_ratio:.1f}%.")
best = ev[ev.evidence_score == 3].sort_values("jobs", ascending=False)
print(f"4. Strongest evidence for job-creating investment: {', '.join(best.sector_name)} - each grew faster than "
      f"all jobs ({ev.national_growth_pct.iloc[0]:.0f}%), employs more youth than average "
      f"({ev.national_youth_share.iloc[0]:.0f}%) and pays at least the national median "
      f"({ev.national_median_income.iloc[0]:,.0f} RWF/month).")""")

md("""## Measures to be taken (recommendations for decision makers)
Each measure is built from the numbers above, so it changes if the data changes.
The data shows **where** unemployment is high, not **why**; the measures are evidence-based suggestions,
not certainties, and the investment evidence is not financial advice (no costs, profits or risks included).""")

code("""top_dist = load("v_q2_by_district").query("survey_year == @last.survey_year").nlargest(3, "youth_rate")
top_grp = grp.iloc[0]
measures = pd.DataFrame([
  ["Q1", f"Youth unemployment is {last.youth_rate:.1f}% ({int(last.survey_year)}), still "
         f"{last.youth_rate / last.adult_rate:.1f}x the adult rate",
   "Keep youth-employment programmes; follow the rate every quarter with an automatic alert above the limit"],
  ["Q2", f"Young women {sex['Female'].iloc[-1]:.1f}% vs young men {sex['Male'].iloc[-1]:.1f}% "
         f"(higher in {f_years} of {len(sex)} years); highest districts: {', '.join(top_dist.district_name)}",
   "Target young women first; prioritise the highest-rate districts"],
  ["Q3", f"Upper-secondary leavers have the highest youth rate "
         f"({edu.query('survey_year == @last.survey_year and edu_level_id == 4').youth_rate.iloc[0]:.1f}%)",
   "Expand TVET and school-to-work programmes for secondary-school leavers"],
  ["Q4", f"Highest group: {top_grp.group} ({top_grp.youth_rate:.1f}%)",
   "Design a programme specifically for this group"],
  ["Q5", f"{', '.join(best.sector_name)} grow faster than all jobs, hire more youth and pay at least the median",
   "Direct job-creation investment and skills training towards these sectors"],
  ["Q6", f"{nat.method.iloc[0]} forecast (backtest error ±{nat.backtest_mae.iloc[0]:.1f}): "
         f"{nat.predicted_value.iloc[0]:.1f}% in {nat.target_year.iloc[0]} going to "
         f"{nat.predicted_value.iloc[-1]:.1f}% in {nat.target_year.iloc[-1]}; "
         f"{'above' if nat.predicted_value.max() > limit else 'below'} the {limit:g}% alert limit",
   "Re-run the forecast after every new survey; the trigger raises an alert if a forecast crosses the limit"],
], columns=["Question", "Evidence", "Measure to be taken"])
pd.set_option("display.max_colwidth", None)
measures""")

nb = nbf.v4.new_notebook(); nb["cells"] = cells
out = Path(__file__).resolve().parent.parent / "notebook" / "analysis.ipynb"
nbf.write(nb, out); print("written", out)
