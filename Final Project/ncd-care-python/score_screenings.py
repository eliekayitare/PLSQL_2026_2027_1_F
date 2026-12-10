"""Score every screening of the user's own centre that has no risk assessment yet.
Login as a nurse or doctor. Usage: python score_screenings.py [--email doctor@ncdcare.test] [--model artifacts/risk_model_v1.joblib]"""
import argparse, os
import joblib
import pandas as pd
from db import connect, app_login, app_logout


def rows(cursor_obj):
    cols = [d[0].lower() for d in cursor_obj.description]
    return [dict(zip(cols, r)) for r in cursor_obj.fetchall()]


def score_pending(conn, pipe, features, method, log=print):
    """Scores every unscored screening of the logged-in user's centre; returns the number scored."""
    import oracledb
    cur = conn.cursor()
    rc = cur.var(oracledb.DB_TYPE_CURSOR)
    cur.execute("begin :c := ncd_risk_pkg.get_unscored_screenings; end;", c=rc)
    todo = rows(rc.getvalue())
    log(f"{len(todo)} screening(s) to score")
    for s in todo:
        c2 = cur.var(oracledb.DB_TYPE_CURSOR)
        cur.execute("begin :c := ncd_risk_pkg.get_model_inputs(:id); end;", c=c2, id=s["screening_id"])
        inp = rows(c2.getvalue())[0]
        x = pd.DataFrame([[float(inp[f]) for f in features]], columns=features)
        score = float(pipe.predict_proba(x)[0, 1])
        out = cur.var(int)
        cur.execute("begin :r := ncd_risk_pkg.store_prediction(:s, :score, :m); end;",
                    r=out, s=s["screening_id"], score=round(score, 4), m=method)
        conn.commit()
        log(f"screening {s['screening_id']}  {s['patient_name']}  score {score:.3f}  assessment {out.getvalue()}")
    return len(todo)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--email", default=os.environ.get("NCD_SCORER_EMAIL", "doctor@ncdcare.test"))
    ap.add_argument("--model", default="artifacts/risk_model_v1.joblib")
    a = ap.parse_args()

    bundle = joblib.load(a.model)
    pipe, features, method = bundle["pipeline"], bundle["features"], bundle["method"]

    conn = connect()
    app_login(conn, a.email)
    score_pending(conn, pipe, features, method)

    app_logout(conn)
    conn.close()
    print("done")


if __name__ == "__main__":
    main()
