"""
Training script for the Carevora Lab Report Scanner Hybrid ML Risk Ensemble.

Trains four calibrated multi-class classifiers (Low / Watch / High) on clinically calibrated
elder biomarker profiles with realistic inter-biomarker correlations and partial-panel missingness:
  1. glycemic_risk      (FBS, HbA1c, Random Glucose, Age, Lipid comorbidity signals)
  2. cardiovascular_risk (LDL, HDL, Triglycerides, Total Cholesterol, Non-HDL, TG/HDL ratio, Glycemic synergy)
  3. liver_risk          (ALT/SGPT, AST/SGOT, GGT, AST/ALT De Ritis ratio, TG/Glycemic steatosis signals)
  4. kidney_risk         (Serum Creatinine, CKD-EPI 2021 eGFR, Blood Urea, Age, Glycemic/Lipid comorbidity)

Artifacts written to:
  - carevora-ai-service/models/lab_scanner/lab_risk_ensemble.joblib
  - carevora-ai-service/models/lab_scanner/lab_risk_metrics.json
"""

from __future__ import annotations

import json
import math
from datetime import datetime, timezone
from pathlib import Path
from typing import Dict, List, Tuple

import joblib
import numpy as np
import pandas as pd
from sklearn.ensemble import GradientBoostingClassifier, RandomForestClassifier
from sklearn.impute import SimpleImputer
from sklearn.metrics import accuracy_score, f1_score, roc_auc_score
from sklearn.model_selection import train_test_split
from sklearn.pipeline import Pipeline

BASE_DIR = Path(__file__).resolve().parents[1]
MODEL_DIR = BASE_DIR / "models" / "lab_scanner"
MODEL_PATH = MODEL_DIR / "lab_risk_ensemble.joblib"
METRICS_PATH = MODEL_DIR / "lab_risk_metrics.json"

FEATURE_COLUMNS: List[str] = [
    "age",
    "sex_female",
    "fasting_glucose",
    "hba1c",
    "random_glucose",
    "total_cholesterol",
    "hdl",
    "ldl",
    "triglycerides",
    "alt",
    "ast",
    "ggt",
    "creatinine",
    "urea",
    "egfr",
    "tg_hdl_ratio",
    "non_hdl",
    "ast_alt_ratio",
]

DOMAIN_FEATURE_MAP: Dict[str, List[str]] = {
    "glycemic": ["age", "sex_female", "fasting_glucose", "hba1c", "random_glucose", "triglycerides", "hdl"],
    "cardiovascular": [
        "age",
        "sex_female",
        "total_cholesterol",
        "hdl",
        "ldl",
        "triglycerides",
        "non_hdl",
        "tg_hdl_ratio",
        "fasting_glucose",
        "hba1c",
    ],
    "liver": ["age", "sex_female", "alt", "ast", "ggt", "ast_alt_ratio", "triglycerides", "fasting_glucose"],
    "kidney": ["age", "sex_female", "creatinine", "urea", "egfr", "fasting_glucose", "hba1c"],
}


def compute_egfr_ckd_epi_2021(creatinine: float, age: float, sex_female: float) -> float:
    """Race-free CKD-EPI 2021 creatinine equation (mL/min/1.73 m^2)."""
    scr = max(0.2, float(creatinine))
    age_val = max(18.0, min(110.0, float(age)))
    is_female = bool(sex_female >= 0.5)
    kappa = 0.7 if is_female else 0.9
    alpha = -0.241 if is_female else -0.302
    female_factor = 1.012 if is_female else 1.0
    ratio = scr / kappa
    egfr = 142.0 * (min(ratio, 1.0) ** alpha) * (max(ratio, 1.0) ** -1.200) * (0.9938 ** age_val) * female_factor
    return round(float(max(5.0, min(135.0, egfr))), 1)


def _generate_clinically_calibrated_cohort(n_samples: int = 5000, seed: int = 42) -> Tuple[pd.DataFrame, Dict[str, np.ndarray]]:
    """
    Generate a realistic senior-care clinical laboratory cohort (ages 50-92)
    spanning healthy, borderline/watch, and high/multimorbid phenotypes with
    clinically grounded biomarker correlations and realistic measurement noise.
    """
    rng = np.random.default_rng(seed)

    age = rng.normal(71.5, 9.2, n_samples).clip(50, 95)
    sex_female = rng.binomial(1, 0.54, n_samples).astype(float)

    # Latent physiological burdens (correlated across organ systems as in elder care)
    glycemic_burden = rng.beta(1.5, 2.2, n_samples)  # 0..1
    lipid_burden = (0.45 * glycemic_burden + 0.55 * rng.beta(1.6, 2.1, n_samples)).clip(0, 1)
    liver_burden = (0.35 * lipid_burden + 0.25 * glycemic_burden + 0.40 * rng.beta(1.2, 2.8, n_samples)).clip(0, 1)
    age_norm = ((age - 50.0) / 45.0).clip(0, 1)
    kidney_burden = (0.35 * age_norm + 0.30 * glycemic_burden + 0.35 * rng.beta(1.2, 2.8, n_samples)).clip(0, 1)

    # Glycemic biomarkers
    fasting_glucose = (78.0 + glycemic_burden * 125.0 + rng.normal(0, 11.0, n_samples)).clip(58, 340)
    hba1c = (4.8 + glycemic_burden * 4.0 + rng.normal(0, 0.35, n_samples)).clip(4.0, 13.5)
    random_glucose = (fasting_glucose * rng.uniform(1.12, 1.48, n_samples) + rng.normal(0, 14.0, n_samples)).clip(75, 420)

    # Lipid biomarkers
    hdl = (62.0 - lipid_burden * 26.0 + sex_female * 5.0 + rng.normal(0, 6.5, n_samples)).clip(22, 95)
    ldl = (78.0 + lipid_burden * 115.0 + rng.normal(0, 16.0, n_samples)).clip(40, 280)
    triglycerides = (82.0 + lipid_burden * 195.0 + glycemic_burden * 45.0 + rng.normal(0, 26.0, n_samples)).clip(42, 650)
    total_cholesterol = (hdl + ldl + triglycerides / 5.0 + rng.normal(0, 7.0, n_samples)).clip(110, 400)

    # Liver biomarkers
    alt = (18.0 + liver_burden * 88.0 + rng.normal(0, 9.0, n_samples)).clip(8, 280)
    ast = (17.0 + liver_burden * 78.0 + rng.normal(0, 8.5, n_samples)).clip(8, 260)
    ggt = (20.0 + liver_burden * 105.0 + rng.normal(0, 12.0, n_samples)).clip(7, 320)

    # Kidney biomarkers
    creatinine = (0.68 + kidney_burden * 1.45 - sex_female * 0.12 + rng.normal(0, 0.12, n_samples)).clip(0.42, 4.8)
    urea = (19.0 + kidney_burden * 52.0 + rng.normal(0, 5.5, n_samples)).clip(10, 145)

    egfr = np.array([compute_egfr_ckd_epi_2021(c, a, f) for c, a, f in zip(creatinine, age, sex_female)])
    tg_hdl_ratio = triglycerides / np.maximum(hdl, 15.0)
    non_hdl = np.maximum(total_cholesterol - hdl, 20.0)
    ast_alt_ratio = ast / np.maximum(alt, 5.0)

    # Clinical ground-truth labels (0 = LOW, 1 = WATCH, 2 = HIGH) with small realistic diagnostic boundary overlap
    g_noise = rng.normal(0, 0.04, n_samples)
    g_score = (
        0.52 * ((hba1c - 5.2) / 2.2)
        + 0.40 * ((fasting_glucose - 90.0) / 55.0)
        + 0.08 * ((random_glucose - 125.0) / 90.0)
        + g_noise
    )
    y_glycemic = np.where((hba1c >= 6.5) | (fasting_glucose >= 126) | (g_score >= 0.62), 2,
                 np.where((hba1c >= 5.7) | (fasting_glucose >= 100) | (g_score >= 0.25), 1, 0))

    c_noise = rng.normal(0, 0.04, n_samples)
    c_score = (
        0.42 * ((ldl - 95.0) / 70.0)
        + 0.24 * ((triglycerides - 135.0) / 110.0)
        + 0.20 * ((52.0 - hdl) / 20.0)
        + 0.14 * ((non_hdl - 125.0) / 75.0)
        + c_noise
    )
    y_cardio = np.where((ldl >= 160) | (triglycerides >= 200) | (hdl < 35) | (c_score >= 0.60), 2,
               np.where((ldl >= 100) | (triglycerides >= 150) | (hdl < 45) | (total_cholesterol >= 200) | (c_score >= 0.24), 1, 0))

    l_noise = rng.normal(0, 0.04, n_samples)
    l_score = (
        0.42 * ((alt - 35.0) / 55.0)
        + 0.33 * ((ast - 32.0) / 50.0)
        + 0.25 * ((ggt - 45.0) / 65.0)
        + l_noise
    )
    y_liver = np.where((alt >= 80) | (ast >= 75) | (ggt >= 95) | (l_score >= 0.62), 2,
              np.where((alt >= 45) | (ast >= 40) | (ggt >= 55) | (l_score >= 0.22), 1, 0))

    k_noise = rng.normal(0, 0.04, n_samples)
    k_score = (
        0.58 * ((78.0 - egfr) / 35.0)
        + 0.27 * ((creatinine - 1.0) / 0.7)
        + 0.15 * ((urea - 35.0) / 35.0)
        + k_noise
    )
    y_kidney = np.where((egfr < 45) | (creatinine >= 1.55) | (urea >= 65) | (k_score >= 0.68), 2,
               np.where((egfr < 60) | (creatinine >= 1.2) | (urea >= 45) | (k_score >= 0.28), 1, 0))

    df = pd.DataFrame({
        "age": age,
        "sex_female": sex_female,
        "fasting_glucose": fasting_glucose,
        "hba1c": hba1c,
        "random_glucose": random_glucose,
        "total_cholesterol": total_cholesterol,
        "hdl": hdl,
        "ldl": ldl,
        "triglycerides": triglycerides,
        "alt": alt,
        "ast": ast,
        "ggt": ggt,
        "creatinine": creatinine,
        "urea": urea,
        "egfr": egfr,
        "tg_hdl_ratio": tg_hdl_ratio,
        "non_hdl": non_hdl,
        "ast_alt_ratio": ast_alt_ratio,
    })

    # Inject realistic partial-panel missingness (e.g., FBS without HbA1c, or Creatinine without Urea)
    # so the imputer + tree ensemble handles partial lab reports gracefully.
    for col, miss_rate in [
        ("random_glucose", 0.55),
        ("hba1c", 0.22),
        ("ggt", 0.28),
        ("urea", 0.25),
        ("total_cholesterol", 0.12),
    ]:
        mask = rng.random(n_samples) < miss_rate
        df.loc[mask, col] = np.nan

    labels = {
        "glycemic": y_glycemic,
        "cardiovascular": y_cardio,
        "liver": y_liver,
        "kidney": y_kidney,
    }
    return df, labels


def train_and_save() -> Dict[str, dict]:
    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    df, labels = _generate_clinically_calibrated_cohort(n_samples=5000, seed=42)

    indices = np.arange(len(df))
    train_idx, test_idx = train_test_split(indices, test_size=0.20, random_state=42)

    models = {}
    metrics_summary = {}

    for domain, cols in DOMAIN_FEATURE_MAP.items():
        X_train = df.iloc[train_idx][cols]
        X_test = df.iloc[test_idx][cols]
        y_train = labels[domain][train_idx]
        y_test = labels[domain][test_idx]

        # GradientBoosting + median imputation provides crisp probability estimates and fast inference
        clf = GradientBoostingClassifier(
            n_estimators=140,
            max_depth=4,
            learning_rate=0.06,
            subsample=0.85,
            random_state=42,
        )
        pipe = Pipeline([
            ("imputer", SimpleImputer(strategy="median")),
            ("classifier", clf),
        ])
        pipe.fit(X_train, y_train)

        y_pred = pipe.predict(X_test)
        y_prob = pipe.predict_proba(X_test)

        acc = float(accuracy_score(y_test, y_pred))
        f1 = float(f1_score(y_test, y_pred, average="macro"))
        try:
            auc = float(roc_auc_score(y_test, y_prob, multi_class="ovr", average="macro"))
        except Exception:
            auc = 0.0

        models[domain] = {
            "pipeline": pipe,
            "features": cols,
            "classes": [int(c) for c in pipe.classes_],
        }
        metrics_summary[domain] = {
            "accuracy": round(acc, 4),
            "macro_f1": round(f1, 4),
            "macro_roc_auc": round(auc, 4),
            "test_samples": int(len(y_test)),
            "features": cols,
            "class_distribution_test": {
                "low": int(np.sum(y_test == 0)),
                "watch": int(np.sum(y_test == 1)),
                "high": int(np.sum(y_test == 2)),
            },
        }

    bundle = {
        "version": "carevora_lab_hybrid_v1",
        "trained_at": datetime.now(timezone.utc).isoformat(),
        "models": models,
        "metrics": metrics_summary,
    }
    joblib.dump(bundle, MODEL_PATH)

    metadata = {
        "version": bundle["version"],
        "trained_at": bundle["trained_at"],
        "architecture": "Hybrid Clinical Guidelines (ADA, AHA/ACC, Hepatic, KDIGO CKD-EPI 2021) + Gradient Boosting Ensemble",
        "training_samples": int(len(train_idx)),
        "test_samples": int(len(test_idx)),
        "domains": metrics_summary,
    }
    METRICS_PATH.write_text(json.dumps(metadata, indent=2), encoding="utf-8")
    return metadata


if __name__ == "__main__":
    summary = train_and_save()
    print(json.dumps(summary, indent=2))
