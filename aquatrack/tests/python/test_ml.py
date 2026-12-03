"""Offline unit tests for the AquaTrack ML training & evaluation pipeline."""

from __future__ import annotations

from pathlib import Path
import sys

AQUATRACK_ROOT = Path(__file__).resolve().parents[2]
if str(AQUATRACK_ROOT) not in sys.path:
    sys.path.insert(0, str(AQUATRACK_ROOT))

from python.ml.train_and_score import load_imported_points_offline, train_and_evaluate


def test_offline_ml_metrics_and_features():
    df = load_imported_points_offline()
    assert len(df) == 6108
    scored_df, metrics = train_and_evaluate(df)
    assert len(scored_df) == 6108
    assert scored_df["risk_score"].between(0.0, 1.0).all()
    assert metrics["train_rows"] + metrics["test_rows"] == metrics["labeled_points_used"]
    assert 0.5 <= metrics["method_1_district_baseline"]["roc_auc"] <= 1.0
    assert 0.5 <= metrics["method_2_logistic_regression"]["roc_auc"] <= 1.0
    assert metrics["method_2_logistic_regression"]["roc_auc"] > metrics["method_1_district_baseline"]["roc_auc"]
