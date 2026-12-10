"""Adds demo patients and screenings through the packages (as the nurse), then scores them with the model.
The profiles are sampled from the real survey; blood pressure is generated to match the survey's high_bp flag.
Everything is named 'Demo Patient NNN' so it can be removed again.
  python seed_demo_data.py --count 80
  python seed_demo_data.py --remove"""
import argparse, os, random, time
from datetime import date, timedelta
import joblib
from db import connect, app_login, app_logout
from score_screenings import score_pending

AGE_FROM_CATEGORY = {1: 21, 2: 27, 3: 32, 4: 37, 5: 42, 6: 47, 7: 52, 8: 57, 9: 62, 10: 67, 11: 72, 12: 77, 13: 82}
FIRST = ["Jean", "Marie", "Eric", "Aline", "Patrick", "Claudine", "Olivier", "Chantal", "Emmanuel", "Diane", "Samuel", "Grace",
         "Innocent", "Josiane", "Fabrice", "Beatrice", "Claude", "Solange", "David", "Immaculee"]
LAST = ["Mugisha", "Uwase", "Habimana", "Mukamana", "Nshimiyimana", "Uwimana", "Niyonzima", "Ingabire", "Hakizimana", "Mutesi"]


def remove(conn):
    cur = conn.cursor()
    sub = "select patient_id from patients where full_name like 'Demo Patient%'"
    for sql in (
        f"delete from notifications where alert_id in (select alert_id from alerts where patient_id in ({sub}))",
        f"delete from alerts where patient_id in ({sub})",
        f"delete from follow_ups where patient_id in ({sub})",
        f"delete from referrals where patient_id in ({sub})",
        f"delete from care_plans where diagnosis_id in (select diagnosis_id from diagnoses where patient_id in ({sub}))",
        f"delete from diagnoses where patient_id in ({sub})",
        f"delete from risk_assessments where screening_id in (select screening_id from screenings where patient_id in ({sub}))",
        f"delete from screenings where patient_id in ({sub})",
        "delete from patients where full_name like 'Demo Patient%'",
    ):
        cur.execute(sql)
    conn.commit()
    print("demo data removed")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--count", type=int, default=80)
    ap.add_argument("--remove", action="store_true")
    ap.add_argument("--model", default="artifacts/risk_model_v1.joblib")
    ap.add_argument("--nurse", default="nurse@ncdcare.test")
    a = ap.parse_args()
    random.seed(7)
    conn = connect()

    if a.remove:
        remove(conn)
        return

    cur = conn.cursor()
    cur.execute("select trunc(sysdate) from dual")
    today = cur.fetchone()[0].date()          # the database's own date
    cur.execute("select district_id from districts order by district_id")
    districts = [r[0] for r in cur.fetchall()]
    cur.execute("""select high_bp, high_chol, bmi, smoker, phys_activity, gen_health, age_category, sex
                     from v_risk_training_data order by dbms_random.value fetch first :n rows only""", n=a.count)
    rows = cur.fetchall()

    app_login(conn, a.nurse)
    made = skipped = 0
    for i, (bp, chol, bmi, smoker, act, gh, agecat, sex) in enumerate(rows, 1):
        name = f"Demo Patient {i:03d} {random.choice(FIRST)} {random.choice(LAST)}"
        dob = date.today() - timedelta(days=int(AGE_FROM_CATEGORY[int(agecat)] * 365.25) + random.randint(-300, 300))
        if bp == 1:
            sys_bp, dia_bp = random.randint(140, 178), random.randint(88, 108)
        else:
            sys_bp, dia_bp = random.randint(104, 136), random.randint(64, 84)
        when = today if i <= 12 else today - timedelta(days=random.randint(0, 27))
        try:
            pid = cur.var(int)
            cur.execute("begin :r := ncd_patient_pkg.register_patient(:n, :s, :d, :p, :dist); end;",
                        r=pid, n=name, s="M" if sex == 1 else "F", d=dob, p="07" + f"{(int(time.time()) % 100000) * 1000 + i:08d}", dist=random.choice(districts))
            sid = cur.var(int)
            cur.execute("""begin :r := ncd_patient_pkg.record_screening(:p, :bmi, :sys, :dia, :chol, :smk, :act, :gh,
                                      'demo data', :dt); end;""",
                        r=sid, p=pid.getvalue(), bmi=float(bmi), sys=sys_bp, dia=dia_bp, chol=int(chol),
                        smk=int(smoker), act=int(act), gh=int(gh), dt=when)
            conn.commit()
            made += 1
        except Exception as e:
            conn.rollback()
            skipped += 1
            print("skipped:", str(e).split("\n")[0])
    print(f"{made} demo patients with a screening created, {skipped} skipped")

    bundle = joblib.load(a.model)
    score_pending(conn, bundle["pipeline"], bundle["features"], bundle["method"], log=lambda m: None)
    print("screenings scored with", bundle["method"])
    app_logout(conn)
    conn.close()


if __name__ == "__main__":
    main()
