# Findings of NCD-CARE

Data: cleaned BRFSS 2015 survey (228,890 adults) and the risk model trained on it. Each finding names the chart and the view or file it comes from.

## Finding 1: hypertension, high cholesterol and obesity are far more common than diabetes
Hypertension affects **45.4%** of the adults in the survey, high cholesterol **44.2%** and obesity (BMI 30 or more) **36.8%**, against **15.3%** for diabetes, **10.3%** for heart disease and **4.5%** for stroke. The three most common conditions are the ones a nurse can measure at screening (blood pressure, cholesterol and BMI).

*Chart: Analytics, "Diseases in the survey". View: `v_survey_disease_prevalence` (`ncd_disease_analytics_pkg.get_prevalence`).*

## Finding 2: high blood pressure is the strongest sign of diabetes risk in the model
In the risk model, the strongest effects on the diabetes risk are high blood pressure (coefficient **0.74**), high cholesterol (**0.58**), general health (**0.56**), BMI (**0.47**) and age category (**0.46**). Smoking (**-0.04**) and physical activity (**-0.02**) have almost no effect in this data. A nurse who finds high blood pressure should therefore pay special attention to the diabetes risk.

*Table: Analytics, "Model coefficients (effect on risk)". Source: `artifacts/coefficients.csv` from `train_risk_model.py`.*

## Finding 3: the risk levels separate people well
On test data the diabetes rate is **5.2%** in the Low group, **20.8%** in the Medium group and **40.0%** in the High group. People in the High group are about **7.7 times** more likely to have diabetes than people in the Low group. This is why a High level creates a follow-up and an alert automatically.

*Table: Analytics, "Diabetes rate by risk group (test data)". Source: `artifacts/risk_groups.csv` from `train_risk_model.py` (27,188 Low, 9,563 Medium, 9,027 High people).*

## What to say at the defence
Read each finding aloud with its number, name the chart, and name the view or file it comes from. The program `findings.py` can also write findings on age and on other conditions in people with diabetes from the views `v_survey_disease_by_age` and `v_survey_comorbidity`.
