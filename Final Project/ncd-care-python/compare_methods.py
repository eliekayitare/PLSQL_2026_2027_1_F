"""Compare three prediction methods on the same test data (same split as train_risk_model.py).

A  points_rule        a simple clinical points score (no learning)
B  decision_tree      a small decision tree (depth 4)
C  logistic_regression  the method used by the system (python_logreg_v1)

Writes artifacts/method_comparison.csv and artifacts/method_comparison.png.
Run:  python compare_methods.py            (reads v_risk_training_data from the database, asks for NCD_DB_PASSWORD)
      python compare_methods.py --csv file.csv   (a csv with the 8 features and the column diabetes)
"""
import argparse, os
import numpy as np
import pandas as pd
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from sklearn.compose import ColumnTransformer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import roc_auc_score, average_precision_score, brier_score_loss
from sklearn.model_selection import train_test_split
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import StandardScaler
from sklearn.tree import DecisionTreeClassifier

from train_risk_model import FEATURES, SCALED, load


def points(x):
    """Clinical points: the more risk factors, the higher the score."""
    s = 2 * x["high_bp"] + 1 * x["high_chol"]
    s += np.where(x["bmi"] >= 30, 2, np.where(x["bmi"] >= 25, 1, 0))
    s += np.where(x["age_category"] >= 9, 2, np.where(x["age_category"] >= 6, 1, 0))
    s += np.where(x["gen_health"] >= 4, 2, np.where(x["gen_health"] == 3, 1, 0))
    return s / 9.0


def top_decile_rate(y, p):
    """Diabetes rate among the 10 percent of people with the highest score."""
    n = max(1, int(len(p) * 0.10))
    idx = np.argsort(-np.asarray(p), kind="stable")[:n]
    return float(np.asarray(y)[idx].mean())


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--csv")
    ap.add_argument("--out-dir", default="artifacts")
    a = ap.parse_args()
    os.makedirs(a.out_dir, exist_ok=True)

    df = load(a.csv)
    X, y = df[FEATURES], df["diabetes"]
    Xtr, Xte, ytr, yte = train_test_split(X, y, test_size=0.2, stratify=y, random_state=42)

    scores = {"points_rule": points(Xte).astype(float)}
    tree = DecisionTreeClassifier(max_depth=4, min_samples_leaf=200, random_state=42).fit(Xtr, ytr)
    scores["decision_tree"] = tree.predict_proba(Xte)[:, 1]
    pre = ColumnTransformer([("s", StandardScaler(), SCALED)], remainder="passthrough")
    lr = Pipeline([("pre", pre), ("lr", LogisticRegression(max_iter=1000))]).fit(Xtr, ytr)
    scores["logistic_regression"] = lr.predict_proba(Xte)[:, 1]

    rows = []
    for name, p in scores.items():
        rows.append({"method": name, "test_people": len(yte),
                     "auc": round(roc_auc_score(yte, p), 3),
                     "average_precision": round(average_precision_score(yte, p), 3),
                     "top_10pct_diabetes_rate": round(top_decile_rate(yte.values, p), 3)})
    out = pd.DataFrame(rows)
    best = out.loc[out["auc"].idxmax(), "method"]
    out["selected"] = np.where(out["method"] == best, "yes", "")
    print(out.to_string(index=False))
    print(f"best method on the same test data: {best}")
    out.to_csv(f"{a.out_dir}/method_comparison.csv", index=False)

    plt.figure(figsize=(6, 4))
    plt.bar(out["method"], out["auc"], color=["#93C5FD", "#60A5FA", "#1E3A8A"])
    plt.ylim(0.5, 1.0); plt.ylabel("AUC (higher is better)"); plt.title("Three methods, same test data")
    for i, v in enumerate(out["auc"]):
        plt.text(i, v + 0.005, f"{v:.3f}", ha="center")
    plt.tight_layout(); plt.savefig(f"{a.out_dir}/method_comparison.png", dpi=150); plt.close()


if __name__ == "__main__":
    main()
