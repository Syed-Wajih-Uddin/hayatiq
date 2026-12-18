"""Diabetes / heart risk models (calibrated scikit-learn pipelines trained in notebook 04)."""
import json
import numpy as np, pandas as pd, joblib
from config import MODELS_DIR, THRESHOLDS, HEART_TARGET_1_MEANS_DISEASE

_cache = {}
ZERO_MISSING = {"diabetes": ["Glucose", "BloodPressure", "SkinThickness", "Insulin", "BMI"], "heart": []}


def _load(name):
    if name not in _cache:
        d = MODELS_DIR / "risk"
        bundle = joblib.load(d / f"{name}_model.joblib")
        meta = json.load(open(d / f"{name}_meta.json"))
        _cache[name] = (bundle["model"], bundle["features"], meta)
    return _cache[name]


def _band(p, med, high):
    return "high" if p >= high else "moderate" if p >= med else "low"


def predict(name, values: dict):
    model, features, meta = _load(name)
    row = {}
    for f in features:
        v = values.get(f)
        if v is None or (name in ZERO_MISSING and f in ZERO_MISSING[name] and v == 0):
            row[f] = np.nan
        else:
            row[f] = float(v)
    X = pd.DataFrame([row], columns=features)
    p1 = float(model.predict_proba(X)[0, 1])
    p = p1 if (name == "diabetes" or HEART_TARGET_1_MEANS_DISEASE) else 1.0 - p1
    band = _band(p, THRESHOLDS[f"{name}_medium"], THRESHOLDS[f"{name}_high"])
    provided = [f for f in features if not np.isnan(row[f])]
    imp = meta.get("feature_importance", {})
    top = [{"feature": f, "value": row[f], "importance": imp.get(f)} for f in sorted(provided, key=lambda x: -(imp.get(x) or 0))[:4]]
    return {
        "model": name, "risk_probability": round(p, 4), "risk_level": band,
        "inputs_provided": len(provided), "inputs_total": len(features),
        "missing_inputs_filled_with_typical_values": [f for f in features if f not in provided],
        "top_factors": top, "flags": _flags(name, values),
        "recommendation": _rec(name, band),
        "model_info": {"algorithm": meta["best_algorithm"], "test_auc": round(meta["test_auc"], 3), "n_train": meta["n_train"]},
        "notes": _notes(name),
    }


def _flags(name, v):
    f = []
    g = lambda k: v.get(k)
    if name == "diabetes":
        if g("BMI") and g("BMI") >= 30: f.append("BMI is in the obese range (30+)")
        elif g("BMI") and g("BMI") >= 25: f.append("BMI is in the overweight range (25-29.9)")
        if g("Age") and g("Age") >= 45: f.append("Age 45+ is a risk factor for type 2 diabetes")
    else:
        if g("trestbps") and g("trestbps") >= 140: f.append("Resting blood pressure is 140 or higher")
        if g("chol") and g("chol") >= 240: f.append("Cholesterol is 240 mg/dL or higher")
        if g("fbs") == 1: f.append("Fasting blood sugar above 120 mg/dL")
        if g("exang") == 1: f.append("Chest pain on exertion reported")
        if g("age") and g("age") >= 55: f.append("Age 55+ raises heart risk")
    return f


def _rec(name, band):
    base = {"low": "Your estimated risk is low. Keep a healthy lifestyle and have routine check-ups.",
            "moderate": "Your estimated risk is moderate. Improve diet, exercise and sleep, and discuss screening with your doctor.",
            "high": "Your estimated risk is high. Please arrange a medical check-up and relevant lab tests soon."}[band]
    if name == "diabetes":
        base += " Helpful steps: cut sugary drinks, walk 30 minutes most days, and ask for an HbA1c or fasting glucose test."
    else:
        base += " Helpful steps: do not smoke, control blood pressure and cholesterol, stay active, and see a doctor promptly for chest pain."
    return base


def _notes(name):
    if name == "diabetes":
        return ["Trained on the Pima Indians dataset (women aged 21+). 'Glucose' in that data is a 2-hour oral glucose tolerance test value; fasting or random sugar gives only an approximate result.",
                "Educational risk estimate, not a diagnosis."]
    return ["Trained on a small clinical dataset (about 300 patients) that includes ECG and stress-test fields. Treat as an educational estimate, not a clinical tool."]
