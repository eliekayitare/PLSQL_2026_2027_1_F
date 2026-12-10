"""NCD-CARE assistant: a rule-based chatbot. It understands a fixed set of questions, answers them by calling
the same PL/SQL packages as the dashboard (so the database still enforces the roles), and never invents numbers."""
import re
import pandas as pd

HELP = """I can answer:
- **my alerts** / **open alerts**
- **follow-ups due** (or *follow-ups due in 14 days*)
- **unscored screenings**
- **hypertension** / **obese patients** / **conditions**
- **find patient <name>**
- **risk of patient <id or name>**
- **district risk** / **age group risk** / **monthly screenings** (district managers)
- **what do Low, Medium and High mean?**
- **model accuracy** / **thresholds**
- **my notifications**"""


def _find_patient(text, frame):
    m = re.search(r"(?:patient|for|of)\s+(\d+)\b", text) or re.search(r"\b(\d+)\b", text)
    if m:
        return int(m.group(1)), None
    name = re.sub(r"^.*?(patient|of|for)\s+", "", text).strip(" ?.")
    if not name:
        return None, "Tell me the patient's name or id."
    df = frame("ncd_patient_pkg.list_patients", name)
    if df.empty:
        return None, f"No patient matches '{name}' at your health centre."
    if len(df) > 1:
        return None, ("More than one match, use the id:\n\n" +
                      "\n".join(f"- {r.patient_id}: {r.full_name}" for r in df.itertuples()))
    return int(df.iloc[0]["patient_id"]), None


def _use_ai(ai, can, *permissions):
    """The read-only AI user answers only when the logged-in user is allowed to see this kind of report."""
    return ai is not None and can is not None and any(can(p) for p in permissions)


def respond(text, frame, number, thresholds=None, ai=None, can=None):
    """Returns (message, DataFrame or None). frame(func, *args) and number(func, *args) call the packages.
    ai(view) reads a v_ai_* view with the read-only database user ai_reader; can(permission) is the permission of the logged-in user."""
    t = text.lower().strip()
    if t in ("help", "?"):
        return HELP, None
    if not t or t in ("hi", "hello", "hey"):
        return "Hello. How can I help?", None

    if re.search(r"what.*(low|medium|high)|risk level|mean", t):
        lo, hi = thresholds or ("the Medium threshold", "the High threshold")
        return (f"The model gives each screening a score from 0 to 1, the estimated chance of diabetes.\n\n"
                f"- **Low**: score below {lo}. Routine screening.\n"
                f"- **Medium**: from {lo} up to {hi}. Lifestyle advice and a recheck.\n"
                f"- **High**: {hi} or more. A follow-up within 30 days and an alert are created automatically.\n\n"
                "It is a screening aid, not a diagnosis. A doctor decides."), None

    if re.search(r"accuracy|auc|model|threshold", t):
        lo, hi = thresholds or ("?", "?")
        return (f"Logistic regression on the cleaned BRFSS 2015 survey (about 229,000 people), AUC about 0.80. "
                f"Medium from {lo}, High from {hi}. Details are on the Analytics page."), None

    if re.search(r"disease|prevalen|heart|stroke|comorbid|how common|diseases", t) and not re.search(r"district|age group", t):
        ai_ok = _use_ai(ai, can, "VIEW_AGGREGATES", "VIEW_CENTRE_PATIENTS")
        if re.search(r"comorbid|with diabetes|alongside", t):
            if ai_ok:
                return "Other conditions in people with and without diabetes (survey). Source: v_ai_comorbidity, read-only user.", ai("v_ai_comorbidity")
            return "Other conditions in people with and without diabetes (survey):", frame("ncd_disease_analytics_pkg.get_comorbidity")
        if ai_ok:
            return "How common each disease is in the survey (about 229,000 adults). Source: v_ai_disease_prevalence, read-only user.", ai("v_ai_disease_prevalence")
        return "How common each disease is in the survey (about 229,000 adults):", frame("ncd_disease_analytics_pkg.get_prevalence")

    if re.search(r"hypertens|blood pressure|\bbp\b", t) and not re.search(r"district", t):
        df = frame("ncd_condition_pkg.get_centre_conditions")
        df = df[df["hypertension"] == "Y"]
        return f"{len(df)} patient(s) with hypertension (blood pressure 140/90 or more) at your health centre:", df
    if re.search(r"obes|overweight|bmi", t) and not re.search(r"district|mean", t):
        df = frame("ncd_condition_pkg.get_centre_conditions")
        df = df[df["obese"] == "Y"]
        return f"{len(df)} obese patient(s) (BMI 30 or more) at your health centre:", df
    if re.search(r"condition", t) and re.search(r"district", t):
        return "Conditions by district:", frame("ncd_condition_pkg.get_district_conditions")
    if re.search(r"condition", t):
        return "Conditions of the patients at your health centre:", frame("ncd_condition_pkg.get_centre_conditions")

    if re.search(r"notification", t):
        return "Your unread notifications:", frame("ncd_alert_pkg.get_my_notifications", "Y")

    if re.search(r"alert", t):
        return "Open alerts at your health centre:", frame("ncd_alert_pkg.get_open_alerts")

    if re.search(r"follow", t):
        m = re.search(r"(\d+)\s*day", t)
        days = int(m.group(1)) if m else 7
        return f"Follow-ups overdue or due within {days} days:", frame("ncd_followup_pkg.get_due_followups", days)

    if re.search(r"unscored|not scored|waiting|to score|pending screening", t):
        return "Screenings waiting for a risk score:", frame("ncd_risk_pkg.get_unscored_screenings")

    if re.search(r"district", t) and re.search(r"follow", t) and _use_ai(ai, can, "VIEW_AGGREGATES"):
        return "Follow-ups by district. Source: v_ai_followup_summary, read-only user.", ai("v_ai_followup_summary")
    if re.search(r"district", t) and re.search(r"risk", t):
        if _use_ai(ai, can, "VIEW_AGGREGATES"):
            return "Risk by district. Source: v_ai_district_risk, read-only user.", ai("v_ai_district_risk")
        return "Risk by district:", frame("ncd_report_pkg.get_district_risk")
    if re.search(r"age", t) and re.search(r"risk|group", t):
        if _use_ai(ai, can, "VIEW_AGGREGATES"):
            return "Risk by age group. Source: v_ai_age_group_risk, read-only user.", ai("v_ai_age_group_risk")
        return "Risk by age group:", frame("ncd_report_pkg.get_age_group_risk")
    if re.search(r"month", t):
        if _use_ai(ai, can, "VIEW_AGGREGATES"):
            return "Screenings per month. Source: v_ai_monthly_screenings, read-only user.", ai("v_ai_monthly_screenings")
        return "Screenings per month:", frame("ncd_report_pkg.get_monthly_screenings")
    if re.search(r"prevalence", t):
        return "Survey prevalence:", frame("ncd_report_pkg.get_survey_prevalence")

    if re.search(r"risk|score|screening|history", t) and re.search(r"patient|of |for |\d", t):
        pid, err = _find_patient(t, frame)
        if err:
            return err, None
        df = frame("ncd_risk_pkg.get_latest_prediction", pid)
        if df.empty:
            return f"Patient {pid} has no risk score yet. Score the screening first.", None
        r = df.iloc[0]
        return f"Latest risk of patient {pid}: **{r['risk_level']}** (score {float(r['risk_score']):.1%}).", df

    if re.search(r"\bfind\b|\bsearch\b|patient", t):
        name = re.sub(r"^(find|search|show|list)?\s*(for)?\s*(patient|patients)?\s*", "", t).strip(" ?.")
        return "Patients at your health centre:", frame("ncd_patient_pkg.list_patients", name or None)

    return ("I don't have that data. I can only answer from the prevalence, risk, district and follow-up summaries "
            "and from the records you are allowed to see. Type **help** to see what I can answer."), None
