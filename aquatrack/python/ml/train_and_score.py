"""Train baseline and logistic regression non-functional risk models and store scores via pkg_predict."""

from __future__ import annotations

import argparse
import csv
from datetime import datetime, timezone
import json
from pathlib import Path
import sys
import uuid

import numpy as np
import pandas as pd
from sklearn.compose import ColumnTransformer
from sklearn.impute import SimpleImputer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import f1_score, precision_score, recall_score, roc_auc_score
from sklearn.model_selection import train_test_split
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OneHotEncoder, StandardScaler

AQUATRACK_ROOT = Path(__file__).resolve().parents[2]
if str(AQUATRACK_ROOT) not in sys.path:
    sys.path.insert(0, str(AQUATRACK_ROOT))

from python.db import get_app_connection
from python.loader.verify_dataset import CSV_FILE, is_hxl_row

METRICS_OUT = AQUATRACK_ROOT / "docs" / "ml_metrics.json"
RISK_THRESHOLD = 0.70
REFERENCE_YEAR = 2026
RANDOM_STATE = 42

PROVINCE_NORMALIZATION = {
    "Amajyaruguru": "Northern",
    "Amajyepfo": "Southern",
    "Iburasirazuba": "Eastern",
    "Iburengerazuba": "Western",
    "Umujyi wa Kigali": "Kigali City",
}


def load_imported_points_from_db() -> pd.DataFrame:
    """Fetch cleaned WPDX_IMPORT water points from AQUATRACK.V_WATER_POINTS_ALL."""
    sql = """
        SELECT point_id,
               source_code,
               district_name,
               province_name,
               source_type_label AS water_source_type,
               install_year,
               imported_status
          FROM aquatrack.v_water_points_all
         WHERE data_origin = 'WPDX_IMPORT'
         ORDER BY point_id
    """
    with get_app_connection() as conn:
        with conn.cursor() as cur:
            cur.execute(sql)
            cols = [desc[0].lower() for desc in cur.description]
            rows = cur.fetchall()
    return pd.DataFrame(rows, columns=cols)


def load_imported_points_offline(csv_path: Path = CSV_FILE) -> pd.DataFrame:
    """Load the exact cleaning equivalent of WPDX_IMPORT points offline for validation."""
    records: list[dict[str, object]] = []
    with csv_path.open("r", encoding="utf-8", newline="") as handle:
        reader = csv.DictReader(handle)
        first = next(reader)
        if not any(str(v).strip().startswith("#") for v in first.values()):
            rows_iter = [first, *reader]
        else:
            rows_iter = list(reader)

    seen_codes: set[str] = set()
    for idx, row in enumerate(rows_iter, start=1):
        code = (row.get("wpdx_id") or "").strip()
        if not code or code in seen_codes:
            continue
        try:
            lat = float((row.get("lat_deg") or "").strip())
            lon = float((row.get("lon_deg") or "").strip())
        except ValueError:
            continue
        if not (-2.9 <= lat <= -1.0 and 28.8 <= lon <= 30.9):
            continue

        yr_raw = (row.get("install_year") or "").strip()
        install_year: int | None = None
        if yr_raw:
            try:
                yr_val = int(yr_raw)
            except ValueError:
                continue
            if yr_val < 1950 or yr_val > REFERENCE_YEAR:
                continue
            install_year = yr_val

        seen_codes.add(code)
        status_clean = (row.get("status_clean") or "").strip().upper()
        if status_clean == "FUNCTIONAL":
            imp_status = "FUNCTIONAL"
        elif status_clean == "FUNCTIONAL, NEEDS REPAIR":
            imp_status = "PARTIAL"
        elif status_clean == "NON-FUNCTIONAL":
            imp_status = "NON_FUNCTIONAL"
        else:
            imp_status = "UNKNOWN"

        prov_raw = (row.get("clean_adm1") or "").strip()
        records.append(
            {
                "point_id": idx,
                "source_code": code,
                "district_name": (row.get("clean_adm2") or "").strip(),
                "province_name": PROVINCE_NORMALIZATION.get(prov_raw, prov_raw),
                "water_source_type": (row.get("water_source_clean") or "").strip() or "Unknown / Unspecified",
                "install_year": install_year,
                "imported_status": imp_status,
            }
        )
    return pd.DataFrame(records)


def compute_metrics(y_true: np.ndarray, y_prob: np.ndarray, threshold: float = RISK_THRESHOLD) -> dict[str, float]:
    """Compute ROC-AUC plus thresholded F1, precision, and recall."""
    y_pred = (y_prob >= threshold).astype(int)
    return {
        "roc_auc": round(float(roc_auc_score(y_true, y_prob)), 4),
        "f1_at_0_70": round(float(f1_score(y_true, y_pred, zero_division=0)), 4),
        "precision_at_0_70": round(float(precision_score(y_true, y_pred, zero_division=0)), 4),
        "recall_at_0_70": round(float(recall_score(y_true, y_pred, zero_division=0)), 4),
        "flagged_count": int(y_pred.sum()),
    }


def prepare_features(df: pd.DataFrame) -> pd.DataFrame:
    """Build strictly allowed features: age (from install_year), water_source_type, district, province."""
    feats = pd.DataFrame(index=df.index)
    install_yr = pd.to_numeric(df["install_year"], errors="coerce")
    feats["age_years"] = REFERENCE_YEAR - install_yr
    feats["install_year_missing"] = install_yr.isna().astype(int)
    feats["water_source_type"] = df["water_source_type"].fillna("Unknown / Unspecified").astype(str)
    feats["district_name"] = df["district_name"].fillna("Unknown").astype(str)
    feats["province_name"] = df["province_name"].fillna("Unknown").astype(str)
    return feats


def train_and_evaluate(df: pd.DataFrame) -> tuple[pd.DataFrame, dict[str, object]]:
    """Train Method 1 (district baseline) and Method 2 (logistic regression) and score all points."""
    unknown_mask = df["imported_status"] == "UNKNOWN"
    unknown_count = int(unknown_mask.sum())
    labeled_df = df.loc[~unknown_mask].copy()
    if labeled_df.empty:
        raise ValueError("No labeled imported water points found for training.")

    labeled_df["target"] = (labeled_df["imported_status"] == "NON_FUNCTIONAL").astype(int)

    X_all_labeled = prepare_features(labeled_df)
    y_all = labeled_df["target"].to_numpy()

    X_train, X_test, y_train, y_test, idx_train, idx_test = train_test_split(
        X_all_labeled,
        y_all,
        labeled_df.index.to_numpy(),
        test_size=0.20,
        random_state=RANDOM_STATE,
        stratify=y_all,
    )

    # Method 1: District historical non-functional rate (computed strictly on train split)
    train_subset = labeled_df.loc[idx_train]
    global_train_rate = float(train_subset["target"].mean())
    district_rates = train_subset.groupby("district_name")["target"].mean().to_dict()
    baseline_test_probs = (
        labeled_df.loc[idx_test, "district_name"].map(district_rates).fillna(global_train_rate).to_numpy()
    )
    baseline_metrics = compute_metrics(y_test, baseline_test_probs)

    # Method 2: Logistic Regression with balanced class weights
    preprocessor = ColumnTransformer(
        transformers=[
            (
                "num",
                Pipeline(
                    steps=[
                        ("imputer", SimpleImputer(strategy="median")),
                        ("scaler", StandardScaler()),
                    ]
                ),
                ["age_years", "install_year_missing"],
            ),
            (
                "cat",
                OneHotEncoder(handle_unknown="ignore"),
                ["water_source_type", "district_name", "province_name"],
            ),
        ]
    )
    logreg_pipeline = Pipeline(
        steps=[
            ("prep", preprocessor),
            ("clf", LogisticRegression(class_weight="balanced", max_iter=1000, random_state=RANDOM_STATE)),
        ]
    )
    logreg_pipeline.fit(X_train, y_train)
    logreg_test_probs = logreg_pipeline.predict_proba(X_test)[:, 1]
    logreg_metrics = compute_metrics(y_test, logreg_test_probs)

    # Select the stronger model by ROC-AUC; store predictions from the selected model
    if logreg_metrics["roc_auc"] >= baseline_metrics["roc_auc"]:
        selected_model = "logistic_regression_balanced"
        scored_probs = logreg_pipeline.predict_proba(prepare_features(df))[:, 1]
    else:
        selected_model = "district_historical_baseline"
        full_district_rates = labeled_df.groupby("district_name")["target"].mean().to_dict()
        scored_probs = df["district_name"].map(full_district_rates).fillna(global_train_rate).to_numpy()

    scored_df = df[["point_id", "source_code", "district_name", "imported_status"]].copy()
    scored_df["risk_score"] = np.clip(np.round(scored_probs, 4), 0.0, 1.0)
    scored_df["model_name"] = selected_model

    auc_diff = round(logreg_metrics["roc_auc"] - baseline_metrics["roc_auc"], 4)
    if logreg_metrics["roc_auc"] >= 0.80:
        strength_note = "Strong discrimination (ROC-AUC >= 0.80)."
    elif logreg_metrics["roc_auc"] >= 0.70:
        strength_note = "Moderate discrimination (ROC-AUC between 0.70 and 0.80)."
    else:
        strength_note = "Modest discrimination (ROC-AUC < 0.70); age, source type, and district only partially explain status."

    metrics_payload = {
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "total_imported_points": int(len(df)),
        "excluded_unknown_status_points": unknown_count,
        "labeled_points_used": int(len(labeled_df)),
        "train_rows": int(len(X_train)),
        "test_rows": int(len(X_test)),
        "positive_rate_non_functional": round(float(y_all.mean()), 4),
        "threshold": RISK_THRESHOLD,
        "features_used": ["age_years (2026 - install_year)", "install_year_missing", "water_source_type", "district_name", "province_name"],
        "excluded_columns": "All WPdx analysis/prediction outputs and sparse management/payment fields",
        "method_1_district_baseline": baseline_metrics,
        "method_2_logistic_regression": logreg_metrics,
        "better_method_by_roc_auc": selected_model,
        "roc_auc_gain_over_baseline": auc_diff,
        "strength_assessment": strength_note,
        "points_scored": int(len(scored_df)),
        "points_flagged_at_0_70": int((scored_df["risk_score"] >= RISK_THRESHOLD).sum()),
    }
    return scored_df, metrics_payload


def store_scores_in_oracle(scored_df: pd.DataFrame, run_id: str) -> int:
    """Persist all scored points into AQUATRACK.PREDICTION via pkg_predict.store_predictions."""
    batch_size = 1000
    written = 0
    with get_app_connection() as conn:
        rec_type = conn.gettype("AQUATRACK.T_PRED_REC")
        tab_type = conn.gettype("AQUATRACK.T_PRED_TAB")

        records = scored_df.to_dict(orient="records")
        with conn.cursor() as cur:
            for start in range(0, len(records), batch_size):
                chunk = records[start : start + batch_size]
                tab_obj = tab_type.newobject()
                for item in chunk:
                    rec_obj = rec_type.newobject()
                    rec_obj.POINT_ID = int(item["point_id"])
                    rec_obj.MODEL_NAME = str(item["model_name"])
                    rec_obj.RUN_ID = run_id
                    rec_obj.RISK_SCORE = float(item["risk_score"])
                    tab_obj.append(rec_obj)
                cur.callproc("aquatrack.pkg_predict.store_predictions", [tab_obj])
                written += len(chunk)
        conn.commit()
    return written


def main() -> None:
    """CLI entrypoint for training, evaluation, and optional Oracle score storage."""
    parser = argparse.ArgumentParser(description="Train and score AquaTrack non-functional risk models.")
    parser.add_argument(
        "--offline",
        action="store_true",
        help="Evaluate on cleaned CSV data without connecting to Oracle.",
    )
    args = parser.parse_args()

    if args.offline:
        df = load_imported_points_offline()
    else:
        df = load_imported_points_from_db()

    scored_df, metrics = train_and_evaluate(df)
    run_id = f"RUN-{datetime.now(timezone.utc).strftime('%Y%m%d%H%M%S')}-{uuid.uuid4().hex[:6]}"
    metrics["run_id"] = run_id

    if not args.offline:
        written = store_scores_in_oracle(scored_df, run_id=run_id)
        metrics["rows_written_to_oracle"] = written

    METRICS_OUT.write_text(json.dumps(metrics, indent=2), encoding="utf-8")
    print(json.dumps(metrics, indent=2))


if __name__ == "__main__":
    main()
