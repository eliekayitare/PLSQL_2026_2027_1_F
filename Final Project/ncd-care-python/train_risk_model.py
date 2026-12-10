"""Train the NCD-CARE diabetes risk model (logistic regression) and choose Low/Medium/High thresholds."""
import argparse, json, os
import numpy as np
import pandas as pd
import joblib
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from sklearn.compose import ColumnTransformer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import roc_auc_score, average_precision_score, brier_score_loss, roc_curve, precision_recall_curve
from sklearn.model_selection import train_test_split
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import StandardScaler

METHOD = "python_logreg_v1"
FEATURES = ["high_bp", "high_chol", "bmi", "smoker", "phys_activity", "gen_health", "age_category", "sex"]
SCALED = ["bmi", "gen_health", "age_category"]


def load(csv):
    if csv:
        df = pd.read_csv(csv)
    else:
        from db import connect
        conn = connect()
        cur = conn.cursor()
        cur.execute("select high_bp, high_chol, bmi, smoker, phys_activity, gen_health, age_category, sex, diabetes from v_risk_training_data")
        df = pd.DataFrame(cur.fetchall(), columns=FEATURES + ["diabetes"])
        conn.close()
    df.columns = [c.lower() for c in df.columns]
    return df.astype(float).dropna()


def choose_thresholds(y, p):
    prec, rec, thr = precision_recall_curve(y, p)
    prec, rec = prec[:-1], rec[:-1]
    ok = np.where(rec >= 0.80)[0]
    medium = float(thr[ok[-1]]) if len(ok) else float(np.quantile(p, 0.5))
    ok = np.where(prec >= 0.40)[0]
    high = float(thr[ok[0]]) if len(ok) else float(np.quantile(p, 0.95))
    if high <= medium:
        high = float(np.quantile(p, 0.95))
    return round(medium, 3), round(high, 3)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--csv")
    ap.add_argument("--out-dir", default="artifacts")
    ap.add_argument("--save-thresholds", action="store_true")
    a = ap.parse_args()
    os.makedirs(a.out_dir, exist_ok=True)

    df = load(a.csv)
    X, y = df[FEATURES], df["diabetes"]
    Xtr, Xte, ytr, yte = train_test_split(X, y, test_size=0.2, stratify=y, random_state=42)
    pre = ColumnTransformer([("s", StandardScaler(), SCALED)], remainder="passthrough")
    pipe = Pipeline([("pre", pre), ("lr", LogisticRegression(max_iter=1000))])
    pipe.fit(Xtr, ytr)
    p = pipe.predict_proba(Xte)[:, 1]

    auc = roc_auc_score(yte, p); ap_ = average_precision_score(yte, p); brier = brier_score_loss(yte, p)
    print(f"rows {len(df)}  diabetes rate {y.mean():.3f}")
    print(f"AUC {auc:.3f}  average precision {ap_:.3f}  Brier {brier:.4f}")

    names = SCALED + [f for f in FEATURES if f not in SCALED]
    coef = pd.DataFrame({"feature": names, "coefficient": pipe.named_steps["lr"].coef_[0]})
    print(coef.to_string(index=False))
    coef.to_csv(f"{a.out_dir}/coefficients.csv", index=False)

    cal = pd.DataFrame({"p": p, "y": yte.values})
    cal["decile"] = pd.qcut(cal.p, 10, labels=False, duplicates="drop") + 1
    cal = cal.groupby("decile").agg(avg_score=("p", "mean"), actual_rate=("y", "mean"), n=("y", "size")).reset_index()
    print(cal.round(3).to_string(index=False))
    cal.to_csv(f"{a.out_dir}/calibration.csv", index=False)

    medium, high = choose_thresholds(yte.values, p)
    lvl = np.where(p >= high, "High", np.where(p >= medium, "Medium", "Low"))
    groups = pd.DataFrame({"level": lvl, "y": yte.values}).groupby("level").agg(people=("y", "size"), diabetes_rate=("y", "mean")).reindex(["Low", "Medium", "High"])
    print(f"thresholds: Medium >= {medium}, High >= {high}")
    print(groups.round(3).to_string())
    groups.to_csv(f"{a.out_dir}/risk_groups.csv")

    joblib.dump({"pipeline": pipe, "features": FEATURES, "method": METHOD}, f"{a.out_dir}/risk_model_v1.joblib")
    json.dump({"method": METHOD, "auc": auc, "average_precision": ap_, "brier": brier,
               "medium_threshold": medium, "high_threshold": high, "rows": len(df)},
              open(f"{a.out_dir}/model_summary.json", "w"), indent=2)

    fpr, tpr, _ = roc_curve(yte, p)
    plt.figure(figsize=(5, 4)); plt.plot(fpr, tpr); plt.plot([0, 1], [0, 1], "--", c="grey")
    plt.xlabel("False positive rate"); plt.ylabel("True positive rate"); plt.title(f"ROC (AUC {auc:.3f})")
    plt.tight_layout(); plt.savefig(f"{a.out_dir}/roc_curve.png", dpi=150); plt.close()
    plt.figure(figsize=(5, 4)); plt.plot(cal.avg_score, cal.actual_rate, "o-"); m = max(cal.avg_score.max(), cal.actual_rate.max())
    plt.plot([0, m], [0, m], "--", c="grey"); plt.xlabel("Average score"); plt.ylabel("Actual rate"); plt.title("Calibration by decile")
    plt.tight_layout(); plt.savefig(f"{a.out_dir}/calibration.png", dpi=150); plt.close()
    plt.figure(figsize=(5, 4)); plt.hist(p, bins=40)
    plt.axvline(medium, c="orange"); plt.axvline(high, c="red"); plt.xlabel("Risk score"); plt.title("Score distribution")
    plt.tight_layout(); plt.savefig(f"{a.out_dir}/score_distribution.png", dpi=150); plt.close()

    if a.save_thresholds:
        from db import connect, app_login, app_logout
        conn = connect()
        app_login(conn, os.environ.get("NCD_ADMIN_EMAIL", "admin@ncdcare.test"))
        cur = conn.cursor()
        for k, v in (("risk_medium_threshold", medium), ("risk_high_threshold", high), ("risk_model_method", METHOD)):
            cur.execute("begin ncd_reference_pkg.set_config(:k, :v); end;", k=k, v=str(v))
        conn.commit(); app_logout(conn); conn.close()
        print("thresholds saved in system_config")


if __name__ == "__main__":
    main()
