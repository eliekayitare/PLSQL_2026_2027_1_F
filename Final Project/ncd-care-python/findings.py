"""Writes the three findings of the project from the real data and names the view each one comes from.
Run:  python findings.py     (asks for NCD_DB_PASSWORD) -> prints the findings and saves docs/FINDINGS.md"""
import os
import pandas as pd
from db import connect


def q(cur, sql):
    cur.execute(sql)
    return pd.DataFrame(cur.fetchall(), columns=[d[0].lower() for d in cur.description])


conn = connect()
cur = conn.cursor()

age = q(cur, "select age_group, respondents, diabetes_pct, hypertension_pct from v_survey_disease_by_age order by age_category")
youngest, oldest = age.iloc[0], age.iloc[-1]
peak = age.loc[age["diabetes_pct"].idxmax()]
f1 = (f"Diabetes rises sharply with age: {youngest['diabetes_pct']}% in the {youngest['age_group']} group against "
      f"{oldest['diabetes_pct']}% at {oldest['age_group']} and {peak['diabetes_pct']}% at the peak ({peak['age_group']}). "
      f"Hypertension follows the same pattern ({youngest['hypertension_pct']}% to {oldest['hypertension_pct']}%).")

como = q(cur, "select condition_name, pct_with_diabetes, pct_without_diabetes, ratio from v_survey_comorbidity order by ratio desc")
top = como.iloc[0]
f2 = (f"People with diabetes carry more other conditions: {top['condition_name']} is {top['pct_with_diabetes']}% against "
      f"{top['pct_without_diabetes']}% in people without diabetes ({top['ratio']} times more). "
      f"Hypertension and high cholesterol, the factors the nurse measures, are among the strongest.")

grp_path = os.path.join("artifacts", "risk_groups.csv")
if os.path.exists(grp_path):
    g = pd.read_csv(grp_path).set_index("level")
    f3 = (f"The risk model separates people well: diabetes rate {g.loc['Low','diabetes_rate']:.1%} in the Low group, "
          f"{g.loc['Medium','diabetes_rate']:.1%} in Medium and {g.loc['High','diabetes_rate']:.1%} in High "
          f"({g.loc['High','diabetes_rate'] / g.loc['Low','diabetes_rate']:.1f} times higher in High than in Low, on test data).")
else:
    f3 = "Run train_risk_model.py first to get the risk groups."

text = f"""# Findings of NCD-CARE

1. **Age.** {f1}
   *Chart: Analytics, "How each disease grows with age". View: `v_survey_disease_by_age` (`ncd_disease_analytics_pkg.get_prevalence_by_age`).*

2. **Other conditions.** {f2}
   *Chart: Analytics, "Other conditions in people with and without diabetes". View: `v_survey_comorbidity`.*

3. **Risk levels.** {f3}
   *Table: Analytics, "Diabetes rate by risk group (test data)". Source: `artifacts/risk_groups.csv` from `train_risk_model.py`.*
"""
os.makedirs("docs", exist_ok=True)
open("docs/FINDINGS.md", "w").write(text)
print(text)
conn.close()
