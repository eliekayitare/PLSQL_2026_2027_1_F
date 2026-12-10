"""
AgriTrack Rwanda - web/ml/predict.py
Uses the trained model (harvest_model.joblib, made by train_model.py)
to predict the kg of one harvest, then hands the prediction to Oracle
(pkg_forecast.save_prediction), which stores it and raises an alert
when the real kg is far from it.
"""
import os

import numpy as np
import pandas as pd

from ml.train_model import MODEL_FILE, features

_model = None


def _load():
    """Load the model once, the first time it is needed."""
    global _model
    if _model is None and os.path.exists(MODEL_FILE):
        import joblib
        _model = joblib.load(MODEL_FILE)
    return _model


def predict_and_save(report, cursor, harvest_id):
    """
    Predict the kg of one harvest and save it in Oracle.
    Returns (predicted_kg, result) - result is 'OK', 'TOO_HIGH' or 'TOO_LOW' -
    or None when there is no trained model yet.
    """
    model = _load()
    if model is None:
        return None
    rows = report("pkg_forecast.harvest_features", harvest_id)
    if not rows:
        return None
    df = pd.DataFrame(rows)
    df.columns = [c.lower() for c in df.columns]
    kg = float(np.expm1(model["pipe"].predict(features(df))[0]).clip(min=0))
    result = cursor.callfunc("pkg_forecast.save_prediction", str, [harvest_id, round(kg, 2)])
    return kg, result