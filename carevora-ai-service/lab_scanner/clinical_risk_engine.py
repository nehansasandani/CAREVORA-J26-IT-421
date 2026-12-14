"""
Hybrid Clinical Guidelines + Machine Learning Risk & Recommendation Engine
for the independent Carevora Lab Report Scanner module.

Evaluates four clinical organ/health domains directly from OCR-extracted & verified lab biomarkers:
  1. Glycemic / Diabetes Control       (ADA Clinical Guidelines + ML)
  2. Cardiovascular / Lipid Profile    (AHA/ACC Clinical Guidelines + ML)
  3. Liver / Hepatic Health            (Hepatic Enzyme & De Ritis Guidelines + ML)
  4. Kidney / Renal Function           (KDIGO + CKD-EPI 2021 eGFR Equation + ML)

Produces:
  - Per-domain risk tier (LOW | WATCH | HIGH | CRITICAL | NOT_ASSESSED)
  - Hybrid risk score (60% Clinical Guideline + 40% Calibrated ML Probability + Hard Critical Safety Override)
  - Overall Lab Wellness Score (0..100)
  - Calculated clinical indices (eGFR, Non-HDL, TG/HDL ratio, AST/ALT ratio)
  - Personalized bilingual (English + Sinhala) recommendations grouped by Medical Follow-up,
    Sri Lankan Elder Diet Plan, and Daily Lifestyle & Caregiver Monitoring.
"""

from __future__ import annotations

import json
import logging
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import joblib
import numpy as np
import pandas as pd

from .biomarker_parser import BIOMARKER_SPECS, SPEC_BY_KEY, classify_biomarker_status
from .train_lab_risk_model import (
    METRICS_PATH,
    MODEL_PATH,
    compute_egfr_ckd_epi_2021,
    train_and_save,
)

logger = logging.getLogger(__name__)

_MODEL_BUNDLE: Optional[dict] = None


def _load_model_bundle() -> Optional[dict]:
    global _MODEL_BUNDLE
    if _MODEL_BUNDLE is not None:
        return _MODEL_BUNDLE
    try:
        if not MODEL_PATH.exists():
            logger.info("Lab risk ML model not found at %s; training initial ensemble...", MODEL_PATH)
            train_and_save()
        _MODEL_BUNDLE = joblib.load(MODEL_PATH)
        return _MODEL_BUNDLE
    except Exception as exc:
        logger.warning("Could not load lab risk ML ensemble (falling back to pure clinical guidelines): %s", exc)
        return None


def get_model_info() -> Dict[str, Any]:
    bundle = _load_model_bundle()
    metrics: Dict[str, Any] = {}
    if METRICS_PATH.exists():
        try:
            metrics = json.loads(METRICS_PATH.read_text(encoding="utf-8"))
        except Exception:
            metrics = {}
    elif bundle:
        metrics = {
            "version": bundle.get("version"),
            "trained_at": bundle.get("trained_at"),
            "domains": bundle.get("metrics", {}),
        }
    return {
        "ml_loaded": bundle is not None,
        "version": metrics.get("version", "carevora_lab_hybrid_v1"),
        "architecture": metrics.get(
            "architecture",
            "Hybrid Clinical Guidelines (ADA, AHA/ACC, Hepatic, KDIGO CKD-EPI 2021) + Gradient Boosting Ensemble",
        ),
        "trained_at": metrics.get("trained_at"),
        "domains": metrics.get("domains", {}),
        "supported_biomarkers": [
            {
                "key": s.key,
                "label": s.label,
                "panel": s.panel,
                "unit": s.standard_unit,
                "reference_range": s.reference_range_text,
            }
            for s in BIOMARKER_SPECS
        ],
    }


def _tier_from_score(score: float, has_critical: bool) -> str:
    if has_critical:
        return "CRITICAL"
    if score >= 0.62:
        return "HIGH"
    if score >= 0.30:
        return "WATCH"
    return "LOW"


def _tier_severity(tier: str) -> int:
    return {"NOT_ASSESSED": -1, "LOW": 0, "WATCH": 1, "HIGH": 2, "CRITICAL": 3}.get(tier, 0)


def _predict_ml_risk(domain: str, feature_row: Dict[str, Optional[float]]) -> Optional[Dict[str, Any]]:
    bundle = _load_model_bundle()
    if not bundle:
        return None
    spec = bundle.get("models", {}).get(domain)
    if not spec:
        return None
    cols: List[str] = spec["features"]
    pipe = spec["pipeline"]
    df = pd.DataFrame([{c: feature_row.get(c, np.nan) for c in cols}])
    probs = pipe.predict_proba(df)[0]
    classes = list(pipe.classes_)
    p_low = float(probs[classes.index(0)]) if 0 in classes else 0.0
    p_watch = float(probs[classes.index(1)]) if 1 in classes else 0.0
    p_high = float(probs[classes.index(2)]) if 2 in classes else 0.0
    # Expected continuous risk severity in [0, 1]
    ml_risk_score = round(0.0 * p_low + 0.48 * p_watch + 1.0 * p_high, 4)
    return {
        "p_low": round(p_low, 4),
        "p_watch": round(p_watch, 4),
        "p_high": round(p_high, 4),
        "risk_score": ml_risk_score,
    }


def _evaluate_glycemic(vals: Dict[str, float]) -> Tuple[bool, float, bool, List[str], List[str]]:
    fbs = vals.get("fasting_glucose")
    hba1c = vals.get("hba1c")
    rbs = vals.get("random_glucose")
    if fbs is None and hba1c is None and rbs is None:
        return False, 0.0, False, [], []

    score = 0.08
    critical = False
    drivers_en: List[str] = []
    drivers_si: List[str] = []

    if hba1c is not None:
        if hba1c >= 9.5:
            score = max(score, 0.96)
            critical = True
            drivers_en.append(f"HbA1c is critically elevated at {hba1c}% (target < 5.7%).")
            drivers_si.append(f"HbA1c අගය ඉතා ඉහළ මට්ටමක ({hba1c}%) පවතී (සාමාන්‍ය < 5.7%).")
        elif hba1c >= 6.5:
            score = max(score, 0.78)
            drivers_en.append(f"HbA1c is in the diabetic range at {hba1c}% (>= 6.5%).")
            drivers_si.append(f"HbA1c අගය දියවැඩියා අවදානම් මට්ටමේ ({hba1c}%) පවතී.")
        elif hba1c >= 5.7:
            score = max(score, 0.45)
            drivers_en.append(f"HbA1c is in the pre-diabetic watch range at {hba1c}% (5.7–6.4%).")
            drivers_si.append(f"HbA1c අගය පූර්ව දියවැඩියා අවධානම් මට්ටමේ ({hba1c}%) පවතී.")

    if fbs is not None:
        if fbs >= 250 or fbs <= 55:
            score = max(score, 0.96)
            critical = True
            drivers_en.append(f"Fasting glucose is at a critical level ({fbs} mg/dL).")
            drivers_si.append(f"නිරාහාර රුධිර සීනි (FBS) හදිසි අවධානම් මට්ටමක ({fbs} mg/dL) පවතී.")
        elif fbs >= 126:
            score = max(score, 0.76)
            drivers_en.append(f"Fasting glucose is elevated at {fbs} mg/dL (>= 126 mg/dL).")
            drivers_si.append(f"නිරාහාර රුධිර සීනි (FBS) ඉහළ ගොස් ඇත ({fbs} mg/dL).")
        elif fbs >= 100:
            score = max(score, 0.44)
            drivers_en.append(f"Fasting glucose is borderline at {fbs} mg/dL (100–125 mg/dL).")
            drivers_si.append(f"නිරාහාර රුධිර සීනි (FBS) සීමා මට්ටමේ ({fbs} mg/dL) පවතී.")

    if rbs is not None:
        if rbs >= 300 or rbs <= 55:
            score = max(score, 0.95)
            critical = True
            drivers_en.append(f"Random/PP blood glucose is critical ({rbs} mg/dL).")
            drivers_si.append(f"රුධිර සීනි (RBS/PPBS) අගය හදිසි මට්ටමක ({rbs} mg/dL) පවතී.")
        elif rbs >= 200:
            score = max(score, 0.74)
            drivers_en.append(f"Random/PP blood glucose is elevated at {rbs} mg/dL (>= 200 mg/dL).")
            drivers_si.append(f"රුධිර සීනි (RBS/PPBS) ඉහළ මට්ටමක ({rbs} mg/dL) පවතී.")
        elif rbs >= 140:
            score = max(score, 0.40)
            drivers_en.append(f"Random/PP blood glucose is slightly elevated ({rbs} mg/dL).")
            drivers_si.append(f"රුධිර සීනි (RBS/PPBS) සුළු වශයෙන් ඉහළ ගොස් ඇත ({rbs} mg/dL).")

    if not drivers_en:
        drivers_en.append("Blood sugar markers are within healthy clinical limits.")
        drivers_si.append("රුධිර සීනි අගයන් සාමාන්‍ය සෞඛ්‍ය සම්පන්න මට්ටමේ පවතී.")

    return True, score, critical, drivers_en, drivers_si


def _evaluate_cardiovascular(vals: Dict[str, float], sex_female: bool) -> Tuple[bool, float, bool, List[str], List[str]]:
    tc = vals.get("total_cholesterol")
    hdl = vals.get("hdl")
    ldl = vals.get("ldl")
    tg = vals.get("triglycerides")
    if tc is None and hdl is None and ldl is None and tg is None:
        return False, 0.0, False, [], []

    score = 0.10
    critical = False
    drivers_en: List[str] = []
    drivers_si: List[str] = []

    if ldl is not None:
        if ldl >= 190:
            score = max(score, 0.92)
            critical = True
            drivers_en.append(f"LDL cholesterol is very high at {ldl} mg/dL (>= 190 mg/dL).")
            drivers_si.append(f"නරක කොලෙස්ටරෝල් (LDL) ඉතා ඉහළ මට්ටමක ({ldl} mg/dL) පවතී.")
        elif ldl >= 160:
            score = max(score, 0.78)
            drivers_en.append(f"LDL cholesterol is high at {ldl} mg/dL (target < 100 mg/dL).")
            drivers_si.append(f"LDL කොලෙස්ටරෝල් ඉහළ මට්ටමක ({ldl} mg/dL) පවතී.")
        elif ldl >= 130:
            score = max(score, 0.52)
            drivers_en.append(f"LDL cholesterol is borderline high at {ldl} mg/dL.")
            drivers_si.append(f"LDL කොලෙස්ටරෝල් සීමා මට්ටමේ ({ldl} mg/dL) පවතී.")
        elif ldl >= 100:
            score = max(score, 0.34)
            drivers_en.append(f"LDL cholesterol is above optimal ({ldl} mg/dL).")
            drivers_si.append(f"LDL කොලෙස්ටරෝල් ප්‍රශස්ත මට්ටමට වඩා තරමක් ඉහළයි ({ldl} mg/dL).")

    if tg is not None:
        if tg >= 500:
            score = max(score, 0.94)
            critical = True
            drivers_en.append(f"Triglycerides are severely elevated ({tg} mg/dL; pancreatitis & CVD risk).")
            drivers_si.append(f"ට්‍රයිග්ලිසරයිඩ් (TG) අගය ඉතා ඉහළ මට්ටමක ({tg} mg/dL) පවතී.")
        elif tg >= 200:
            score = max(score, 0.72)
            drivers_en.append(f"Triglycerides are high at {tg} mg/dL (target < 150 mg/dL).")
            drivers_si.append(f"ට්‍රයිග්ලිසරයිඩ් (TG) ඉහළ මට්ටමක ({tg} mg/dL) පවතී.")
        elif tg >= 150:
            score = max(score, 0.44)
            drivers_en.append(f"Triglycerides are borderline elevated ({tg} mg/dL).")
            drivers_si.append(f"ට්‍රයිග්ලිසරයිඩ් (TG) සීමා මට්ටමේ ({tg} mg/dL) පවතී.")

    hdl_min = 50.0 if sex_female else 40.0
    if hdl is not None:
        if hdl < 25:
            score = max(score, 0.86)
            drivers_en.append(f"Protective HDL cholesterol is very low ({hdl} mg/dL).")
            drivers_si.append(f"හොඳ කොලෙස්ටරෝල් (HDL) ඉතා අඩු මට්ටමක ({hdl} mg/dL) පවතී.")
        elif hdl < hdl_min:
            score = max(score, 0.48)
            drivers_en.append(f"HDL cholesterol is below protective target ({hdl} mg/dL; target >= {int(hdl_min)}).")
            drivers_si.append(f"හොඳ කොලෙස්ටරෝල් (HDL) අඩු මට්ටමක ({hdl} mg/dL) පවතී.")

    if tc is not None and tc >= 240:
        score = max(score, 0.68)
        drivers_en.append(f"Total cholesterol is elevated at {tc} mg/dL (>= 240 mg/dL).")
        drivers_si.append(f"සම්පූර්ණ කොලෙස්ටරෝල් අගය ඉහළයි ({tc} mg/dL).")
    elif tc is not None and tc >= 200:
        score = max(score, 0.38)
        drivers_en.append(f"Total cholesterol is borderline ({tc} mg/dL).")
        drivers_si.append(f"සම්පූර්ණ කොලෙස්ටරෝල් සීමා මට්ටමේ ({tc} mg/dL) පවතී.")

    if not drivers_en:
        drivers_en.append("Lipid profile markers are within heart-healthy targets.")
        drivers_si.append("කොලෙස්ටරෝල් සහ ලිපිඩ අගයන් හෘද සෞඛ්‍යයට හිතකර මට්ටමේ පවතී.")

    return True, score, critical, drivers_en, drivers_si


def _evaluate_liver(vals: Dict[str, float]) -> Tuple[bool, float, bool, List[str], List[str]]:
    alt = vals.get("alt")
    ast = vals.get("ast")
    ggt = vals.get("ggt")
    if alt is None and ast is None and ggt is None:
        return False, 0.0, False, [], []

    score = 0.08
    critical = False
    drivers_en: List[str] = []
    drivers_si: List[str] = []

    if alt is not None:
        if alt >= 150:
            score = max(score, 0.94)
            critical = True
            drivers_en.append(f"ALT (SGPT) is markedly elevated at {alt} U/L (> 3x upper normal).")
            drivers_si.append(f"අක්මා එන්සයිම ALT (SGPT) ඉතා ඉහළ මට්ටමක ({alt} U/L) පවතී.")
        elif alt >= 80:
            score = max(score, 0.76)
            drivers_en.append(f"ALT (SGPT) is elevated at {alt} U/L (normal <= 45 U/L).")
            drivers_si.append(f"ALT (SGPT) අගය ඉහළ ගොස් ඇත ({alt} U/L).")
        elif alt > 45:
            score = max(score, 0.44)
            drivers_en.append(f"ALT (SGPT) is mildly elevated at {alt} U/L.")
            drivers_si.append(f"ALT (SGPT) අගය සුළු වශයෙන් ඉහළ ගොස් ඇත ({alt} U/L).")

    if ast is not None:
        if ast >= 150:
            score = max(score, 0.94)
            critical = True
            drivers_en.append(f"AST (SGOT) is markedly elevated at {ast} U/L.")
            drivers_si.append(f"AST (SGOT) අගය ඉතා ඉහළ මට්ටමක ({ast} U/L) පවතී.")
        elif ast >= 75:
            score = max(score, 0.74)
            drivers_en.append(f"AST (SGOT) is elevated at {ast} U/L (normal <= 40 U/L).")
            drivers_si.append(f"AST (SGOT) අගය ඉහළ ගොස් ඇත ({ast} U/L).")
        elif ast > 40:
            score = max(score, 0.42)
            drivers_en.append(f"AST (SGOT) is mildly elevated at {ast} U/L.")
            drivers_si.append(f"AST (SGOT) සුළු වශයෙන් ඉහළයි ({ast} U/L).")

    if ggt is not None:
        if ggt >= 180:
            score = max(score, 0.90)
            critical = True
            drivers_en.append(f"GGT is markedly elevated at {ggt} U/L.")
            drivers_si.append(f"GGT අගය ඉතා ඉහළ මට්ටමක ({ggt} U/L) පවතී.")
        elif ggt >= 95:
            score = max(score, 0.72)
            drivers_en.append(f"GGT is elevated at {ggt} U/L (normal <= 55 U/L).")
            drivers_si.append(f"GGT අගය ඉහළ ගොස් ඇත ({ggt} U/L).")
        elif ggt > 55:
            score = max(score, 0.42)
            drivers_en.append(f"GGT is mildly elevated ({ggt} U/L).")
            drivers_si.append(f"GGT සුළු වශයෙන් ඉහළයි ({ggt} U/L).")

    if not drivers_en:
        drivers_en.append("Liver enzymes (ALT/AST/GGT) are within normal clinical limits.")
        drivers_si.append("අක්මා එන්සයිම අගයන් සාමාන්‍ය මට්ටමේ පවතී.")

    return True, score, critical, drivers_en, drivers_si


def _evaluate_kidney(vals: Dict[str, float], egfr: Optional[float]) -> Tuple[bool, float, bool, List[str], List[str], Optional[str]]:
    creat = vals.get("creatinine")
    urea = vals.get("urea")
    if creat is None and urea is None:
        return False, 0.0, False, [], [], None

    score = 0.08
    critical = False
    drivers_en: List[str] = []
    drivers_si: List[str] = []
    ckd_stage: Optional[str] = None

    if egfr is not None:
        if egfr >= 90:
            ckd_stage = "G1 (Normal >= 90)"
        elif egfr >= 60:
            ckd_stage = "G2 (Mildly decreased 60–89)"
        elif egfr >= 45:
            ckd_stage = "G3a (Mild-moderate decrease 45–59)"
            score = max(score, 0.50)
            drivers_en.append(f"Calculated eGFR is reduced at {egfr} mL/min/1.73m² (KDIGO Stage G3a).")
            drivers_si.append(f"වකුගඩු පෙරීමේ වේගය (eGFR) අඩු වී ඇත ({egfr} — අදියර G3a).")
        elif egfr >= 30:
            ckd_stage = "G3b (Moderate-severe decrease 30–44)"
            score = max(score, 0.78)
            drivers_en.append(f"Calculated eGFR is moderately-severely reduced at {egfr} mL/min/1.73m² (Stage G3b).")
            drivers_si.append(f"වකුගඩු පෙරීමේ වේගය (eGFR) සැලකිය යුතු ලෙස අඩුයි ({egfr} — අදියර G3b).")
        else:
            ckd_stage = "G4/G5 (Severely reduced < 30)"
            score = max(score, 0.96)
            critical = True
            drivers_en.append(f"Calculated eGFR is critically low at {egfr} mL/min/1.73m² (urgent renal review).")
            drivers_si.append(f"වකුගඩු ක්‍රියාකාරිත්වය (eGFR) හදිසි අවධානම් මට්ටමක ({egfr}) පවතී.")

    if creat is not None:
        if creat >= 3.0:
            score = max(score, 0.95)
            critical = True
            drivers_en.append(f"Serum creatinine is critically elevated ({creat} mg/dL).")
            drivers_si.append(f"ක්‍රියැටිනින් අගය හදිසි මට්ටමක ({creat} mg/dL) පවතී.")
        elif creat > 1.5:
            score = max(score, 0.74)
            drivers_en.append(f"Serum creatinine is elevated at {creat} mg/dL (normal 0.6–1.2).")
            drivers_si.append(f"සීරම් ක්‍රියැටිනින් අගය ඉහළ ගොස් ඇත ({creat} mg/dL).")
        elif creat > 1.2:
            score = max(score, 0.42)
            drivers_en.append(f"Serum creatinine is slightly above reference ({creat} mg/dL).")
            drivers_si.append(f"සීරම් ක්‍රියැටිනින් අගය සුළු වශයෙන් ඉහළයි ({creat} mg/dL).")

    if urea is not None:
        if urea >= 100:
            score = max(score, 0.92)
            critical = True
            drivers_en.append(f"Blood urea is critically high ({urea} mg/dL).")
            drivers_si.append(f"රුධිර යූරියා අගය ඉතා ඉහළ මට්ටමක ({urea} mg/dL) පවතී.")
        elif urea > 60:
            score = max(score, 0.68)
            drivers_en.append(f"Blood urea is elevated ({urea} mg/dL).")
            drivers_si.append(f"රුධිර යූරියා අගය ඉහළයි ({urea} mg/dL).")
        elif urea > 45:
            score = max(score, 0.38)
            drivers_en.append(f"Blood urea is mildly above reference ({urea} mg/dL).")
            drivers_si.append(f"රුධිර යූරියා සුළු වශයෙන් ඉහළයි ({urea} mg/dL).")

    if not drivers_en:
        drivers_en.append(
            f"Kidney function markers are healthy"
            + (f" (eGFR {egfr} mL/min/1.73m²)." if egfr is not None else ".")
        )
        drivers_si.append(
            "වකුගඩු ක්‍රියාකාරිත්වය සාමාන්‍ය මට්ටමේ පවතී"
            + (f" (eGFR {egfr})." if egfr is not None else ".")
        )

    return True, score, critical, drivers_en, drivers_si, ckd_stage


def _build_recommendations(
    domains: Dict[str, Dict[str, Any]],
    vals: Dict[str, float],
    egfr: Optional[float],
) -> List[Dict[str, str]]:
    """
    Generate personalized, biomarker-driven bilingual (EN + SI) recommendations across:
      - medical_followup
      - diet_plan (Sri Lankan elder-friendly)
      - lifestyle_care
    """
    recs: List[Dict[str, str]] = []

    def add(category: str, priority: str, title_en: str, title_si: str, desc_en: str, desc_si: str, domain_key: str):
        recs.append({
            "category": category,
            "priority": priority,  # "URGENT" | "HIGH" | "MEDIUM" | "LOW"
            "domain": domain_key,
            "title": title_en,
            "title_si": title_si,
            "description": desc_en,
            "description_si": desc_si,
        })

    g_tier = domains["glycemic"]["risk_tier"]
    c_tier = domains["cardiovascular"]["risk_tier"]
    l_tier = domains["liver"]["risk_tier"]
    k_tier = domains["kidney"]["risk_tier"]

    # --- Glycemic ---
    if g_tier in ("CRITICAL", "HIGH"):
        add(
            "medical_followup",
            "URGENT" if g_tier == "CRITICAL" else "HIGH",
            "Physician review for elevated blood glucose",
            "ඉහළ රුධිර සීනි සඳහා වෛද්‍ය උපදෙස් ලබා ගන්න",
            "Share these FBS/HbA1c readings with the attending doctor to review diabetes medication or dosage and schedule a 3-month repeat HbA1c.",
            "මෙම FBS/HbA1c වාර්තාව වෛද්‍යවරයාට පෙන්වා දියවැඩියා ඖෂධ පරීක්ෂා කරවා ගන්න. මාස 3කින් නැවත HbA1c පරීක්ෂණය සිදු කරන්න.",
            "glycemic",
        )
        add(
            "diet_plan",
            "HIGH",
            "Low-GI Sri Lankan meal portions",
            "අඩු ග්ලයිසමික් (Low-GI) ශ්‍රී ලාංකික ආහාර රටාව",
            "Switch white rice/bread to controlled portions of red rice (රතු කැකුළු), kurakkan, or oats paired with leafy mallum, dhal, and unsweetened plain tea.",
            "සුදු බත් සහ පාන් වෙනුවට පාලිත ප්‍රමාණයෙන් රතු කැකුළු බත්, කුරක්කන් හෝ ඕට්ස් සමඟ මැල්ලුම්, පරිප්පු සහ සීනි රහිත තේ ලබා දෙන්න.",
            "glycemic",
        )
        add(
            "lifestyle_care",
            "MEDIUM",
            "Post-meal gentle walk & glucometer log",
            "ආහාරයෙන් පසු සැහැල්ලු ඇවිදීම සහ සීනි සටහන් තබා ගැනීම",
            "Encourage a supervised 10–15 minute slow walk after main meals and log fasting/pre-meal glucometer readings 3 times weekly.",
            "ප්‍රධාන ආහාර වේල්වලින් පසු මිනිත්තු 10–15ක් සැහැල්ලුවෙන් ඇවිදීමට උපකාර කර සතියට 3 වතාවක් සීනි අගයන් සටහන් කරන්න.",
            "glycemic",
        )
    elif g_tier == "WATCH":
        add(
            "diet_plan",
            "MEDIUM",
            "Reduce added sugar & refined carbohydrates",
            "සීනි සහ පිටි සහිත ආහාර අඩු කරන්න",
            "Limit sweet biscuits, sweetened tea, and large evening rice portions; increase fiber from vegetables and legumes to prevent progression.",
            "පැණි රස බිස්කට්, සීනි දැමූ තේ සහ රාත්‍රී බත් ප්‍රමාණය අඩු කර එළවළු සහ පලා වර්ග වැඩි කරන්න.",
            "glycemic",
        )
        add(
            "medical_followup",
            "MEDIUM",
            "Repeat fasting glucose & HbA1c in 3–6 months",
            "මාස 3–6කින් රුධිර සීනි නැවත පරීක්ෂා කරන්න",
            "Monitor borderline glycemic markers every 3–6 months and track weight and waist circumference.",
            "සීමා මට්ටමේ පවතින රුධිර සීනි අගයන් මාස 3–6කට වරක් නැවත පරීක්ෂා කරන්න.",
            "glycemic",
        )

    # --- Cardiovascular / Lipid ---
    if c_tier in ("CRITICAL", "HIGH"):
        add(
            "medical_followup",
            "URGENT" if c_tier == "CRITICAL" else "HIGH",
            "Cardiovascular lipid review with physician",
            "කොලෙස්ටරෝල් සඳහා වෛද්‍ය සමාලෝචනය",
            "Discuss elevated LDL/triglycerides with the resident's doctor to evaluate statin therapy, blood pressure control, and repeat fasting lipid profile in 8–12 weeks.",
            "ඉහළ LDL/ට්‍රයිග්ලිසරයිඩ් අගයන් වෛද්‍යවරයාට පෙන්වා ඖෂධ (statin) සහ රුධිර පීඩනය පරීක්ෂා කරවා ගන්න. සති 8–12කින් නැවත Lipid Profile පරීක්ෂා කරන්න.",
            "cardiovascular",
        )
        add(
            "diet_plan",
            "HIGH",
            "Heart-healthy fat swaps for senior meals",
            "හෘද සෞඛ්‍යයට හිතකර ආහාර වෙනස්කම්",
            "Reduce deep-fried snacks, thick coconut milk (මිටි කිරි), and processed meats; prefer steamed/grilled fish (kelawalla/salaya/mackerel), garlic, curry leaves, and oats.",
            "ගැඹුරු තෙලේ බැදපු කෑම සහ ඝන මිටි කිරි අඩු කර, තම්බපු හෝ පිළිස්සූ මාළු, සුදුළූණු, කරපිංචා සහ ඕට්ස් ආහාරයට එක් කරන්න.",
            "cardiovascular",
        )
        add(
            "lifestyle_care",
            "MEDIUM",
            "Daily moderate movement & BP tracking",
            "දිනපතා සැහැල්ලු ව්‍යායාම සහ රුධිර පීඩන පරීක්ෂාව",
            "Aim for 20–30 minutes of safe walking or chair exercises 5 days/week to boost protective HDL and lower triglycerides.",
            "හොඳ කොලෙස්ටරෝල් (HDL) වැඩි කිරීමට සතියට දින 5ක් මිනිත්තු 20–30 බැගින් ආරක්ෂිතව ඇවිදීම හෝ පුටු ව්‍යායාම කරවන්න.",
            "cardiovascular",
        )
    elif c_tier == "WATCH":
        add(
            "diet_plan",
            "MEDIUM",
            "Improve HDL & trim saturated fats",
            "හොඳ කොලෙස්ටරෝල් වැඩි කර මේදය පාලනය කරන්න",
            "Use lighter coconut milk curries, add soluble fiber (oats, legumes, guava), and include omega-3 rich fish twice a week.",
            "දිය කිරි භාවිතය වැඩි කර, සතියට දෙවරක් මාළු සහ තන්තු බහුල ආහාර (ඕට්ස්, පරිප්පු, පේර) ලබා දෙන්න.",
            "cardiovascular",
        )

    # --- Liver ---
    if l_tier in ("CRITICAL", "HIGH"):
        add(
            "medical_followup",
            "URGENT" if l_tier == "CRITICAL" else "HIGH",
            "Medication & hepatic enzyme review",
            "අක්මා එන්සයිම සහ ඖෂධ පිළිබඳ වෛද්‍ය පරීක්ෂාව",
            "Have a doctor review current medications/supplements for liver load and consider an abdominal ultrasound if ALT/AST/GGT remain elevated.",
            "දැනට භාවිතා කරන ඖෂධ අක්මාවට බලපාන්නේදැයි වෛද්‍යවරයා ලවා පරීක්ෂා කරවා අවශ්‍ය නම් Ultrasound පරීක්ෂණයක් සිදු කරන්න.",
            "liver",
        )
        add(
            "diet_plan",
            "HIGH",
            "Liver-gentle low-oil & zero-alcohol nutrition",
            "අක්මාවට සුදුසු තෙල් අඩු ආහාර රටාව",
            "Avoid alcohol, oily/greasy curries, and unverified herbal remedies; prioritize fresh greens, papaya, lean protein, and adequate hydration.",
            "මත්පැන්, අධික තෙල් සහිත කෑම සහ වෛද්‍ය අනුමැතිය නැති බෙහෙත් වර්ග වළක්වා පිරිසිදු එළවළු, ගස්ලබු සහ ප්‍රමාණවත් ජලය ලබා දෙන්න.",
            "liver",
        )
    elif l_tier == "WATCH":
        add(
            "lifestyle_care",
            "MEDIUM",
            "Support liver recovery & retest in 6–8 weeks",
            "අක්මා සෞඛ්‍යය රැකගෙන සති 6–8කින් නැවත පරීක්ෂා කරන්න",
            "Reduce sugary drinks and fried foods, avoid unnecessary over-the-counter painkillers (like high-dose paracetamol), and recheck liver enzymes.",
            "පැණි බීම සහ බැදපු කෑම අඩු කර අනවශ්‍ය වේදනා නාශක භාවිතයෙන් වළකින්න. සති 6–8කින් නැවත පරීක්ෂා කරන්න.",
            "liver",
        )

    # --- Kidney ---
    if k_tier in ("CRITICAL", "HIGH"):
        add(
            "medical_followup",
            "URGENT" if k_tier == "CRITICAL" else "HIGH",
            "Prompt renal consultation & NSAID avoidance",
            "වකුගඩු වෛද්‍ය උපදෙස් සහ NSAIDs වළක්වා ගැනීම",
            f"Consult a physician promptly regarding reduced kidney filtration"
            + (f" (eGFR {egfr} mL/min/1.73m²)" if egfr is not None else "")
            + ". Avoid nephrotoxic painkillers (NSAIDs like ibuprofen/diclofenac) unless prescribed.",
            "වකුගඩු ක්‍රියාකාරිත්වය අඩු වී ඇති බැවින් ඉක්මනින් වෛද්‍ය උපදෙස් ලබා ගන්න. වෛද්‍ය උපදෙස් නොමැතිව වේදනා නාශක (NSAIDs) ලබා දීමෙන් වළකින්න.",
            "kidney",
        )
        add(
            "diet_plan",
            "HIGH",
            "Low-sodium, kidney-conscious meal plan",
            "ලුණු අඩු වකුගඩු හිතකර ආහාර සැලසුම",
            "Restrict added salt, pickles, salted dry fish (කරවල), and processed sauces; follow physician guidance on daily fluid and protein targets.",
            "ලුණු, අච්චාරු, කරවල සහ සැකසූ සෝස් වර්ග සීමා කරන්න. දෛනික ජලය සහ ප්‍රෝටීන් ප්‍රමාණය වෛද්‍ය උපදෙස් මත පාලනය කරන්න.",
            "kidney",
        )
    elif k_tier == "WATCH":
        add(
            "lifestyle_care",
            "MEDIUM",
            "Protect kidney function & hydration check",
            "වකුගඩු ආරක්ෂාව සහ නිසි ජල පානය",
            "Keep blood pressure and blood sugar tightly controlled, limit excess salt, maintain steady hydration, and recheck serum creatinine & eGFR in 3 months.",
            "රුධිර පීඩනය සහ සීනි පාලනය කර, අධික ලුණු අඩු කර නිසි පරිදි ජලය පානය කරවන්න. මාස 3කින් නැවත ක්‍රියැටිනින් පරීක්ෂා කරන්න.",
            "kidney",
        )

    # Fallback preventive guidance when all assessed panels are LOW
    if not recs:
        add(
            "lifestyle_care",
            "LOW",
            "Maintain healthy elder routine",
            "සෞඛ්‍ය සම්පන්න දිනචර්යාව පවත්වාගෙන යන්න",
            "All detected lab biomarkers are currently within healthy ranges. Continue balanced meals, daily light walks, and routine 6-month preventive checkups.",
            "පරීක්ෂා කළ සියලුම රසායනාගාර අගයන් සාමාන්‍ය මට්ටමේ පවතී. සමබර ආහාර, දිනපතා සැහැල්ලු ඇවිදීම සහ මාස 6කට වරක් සෞඛ්‍ය පරීක්ෂාව දිගටම කරන්න.",
            "overall",
        )
        add(
            "diet_plan",
            "LOW",
            "Balanced Sri Lankan senior nutrition",
            "සමබර ශ්‍රී ලාංකික වැඩිහිටි ආහාර වේලක්",
            "Keep meals rich in fresh vegetables, leafy greens, moderate whole grains, adequate protein, and clean hydration.",
            "නැවුම් එළවළු, පලා වර්ග, ප්‍රමාණවත් ප්‍රෝටීන් සහ පිරිසිදු ජලය දිනපතා ලබා දෙන්න.",
            "overall",
        )

    # Sort by priority severity
    priority_rank = {"URGENT": 0, "HIGH": 1, "MEDIUM": 2, "LOW": 3}
    recs.sort(key=lambda r: priority_rank.get(r["priority"], 4))
    return recs


def analyze_lab_biomarkers(
    biomarkers: Dict[str, Optional[float]],
    age: Optional[float] = None,
    sex: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Run the Hybrid Clinical Guidelines + Trained ML Ensemble analysis on verified biomarkers.
    """
    clean_vals: Dict[str, float] = {}
    biomarker_statuses: List[Dict[str, Any]] = []
    abnormal_biomarkers: List[Dict[str, Any]] = []

    for spec in BIOMARKER_SPECS:
        raw_v = biomarkers.get(spec.key)
        if raw_v is None:
            continue
        try:
            val = float(raw_v)
        except (TypeError, ValueError):
            continue
        if not (spec.plausible_min <= val <= spec.plausible_max):
            continue
        val = round(val, 2 if spec.key == "creatinine" else 1)
        clean_vals[spec.key] = val
        status = classify_biomarker_status(spec, val)
        entry = {
            "key": spec.key,
            "label": spec.label,
            "panel": spec.panel,
            "value": val,
            "unit": spec.standard_unit,
            "status": status,
            "reference_range": spec.reference_range_text,
        }
        biomarker_statuses.append(entry)
        if status != "normal":
            abnormal_biomarkers.append(entry)

    if not clean_vals:
        raise ValueError("Please provide at least one valid clinical lab biomarker value to analyze.")

    age_val = float(age) if age is not None and 18 <= float(age) <= 120 else 70.0
    sex_norm = (sex or "female").strip().lower()
    sex_female = sex_norm.startswith("f")

    # Derived clinical indices
    egfr: Optional[float] = None
    if "creatinine" in clean_vals:
        egfr = compute_egfr_ckd_epi_2021(clean_vals["creatinine"], age_val, 1.0 if sex_female else 0.0)

    tg_hdl_ratio: Optional[float] = None
    if "triglycerides" in clean_vals and "hdl" in clean_vals and clean_vals["hdl"] > 0:
        tg_hdl_ratio = round(clean_vals["triglycerides"] / clean_vals["hdl"], 2)

    non_hdl: Optional[float] = None
    if "total_cholesterol" in clean_vals and "hdl" in clean_vals:
        non_hdl = round(max(0.0, clean_vals["total_cholesterol"] - clean_vals["hdl"]), 1)

    ast_alt_ratio: Optional[float] = None
    if "ast" in clean_vals and "alt" in clean_vals and clean_vals["alt"] > 0:
        ast_alt_ratio = round(clean_vals["ast"] / clean_vals["alt"], 2)

    feature_row: Dict[str, Optional[float]] = {
        "age": age_val,
        "sex_female": 1.0 if sex_female else 0.0,
        "fasting_glucose": clean_vals.get("fasting_glucose"),
        "hba1c": clean_vals.get("hba1c"),
        "random_glucose": clean_vals.get("random_glucose"),
        "total_cholesterol": clean_vals.get("total_cholesterol"),
        "hdl": clean_vals.get("hdl"),
        "ldl": clean_vals.get("ldl"),
        "triglycerides": clean_vals.get("triglycerides"),
        "alt": clean_vals.get("alt"),
        "ast": clean_vals.get("ast"),
        "ggt": clean_vals.get("ggt"),
        "creatinine": clean_vals.get("creatinine"),
        "urea": clean_vals.get("urea"),
        "egfr": egfr,
        "tg_hdl_ratio": tg_hdl_ratio,
        "non_hdl": non_hdl,
        "ast_alt_ratio": ast_alt_ratio,
    }

    # Evaluate each domain with Hybrid Fusion (60% Clinical Guidelines + 40% ML Ensemble)
    domain_defs = {
        "glycemic": ("Glycemic & Blood Sugar", "රුධිර සීනි පාලනය", _evaluate_glycemic(clean_vals)),
        "cardiovascular": ("Cardiovascular & Lipids", "හෘද හා කොලෙස්ටරෝල්", _evaluate_cardiovascular(clean_vals, sex_female)),
        "liver": ("Liver / Hepatic Health", "අක්මා සෞඛ්‍යය", _evaluate_liver(clean_vals)),
    }

    domains: Dict[str, Dict[str, Any]] = {}
    for key, (title_en, title_si, res) in domain_defs.items():
        assessed, guide_score, critical, drv_en, drv_si = res
        domains[key] = _fuse_domain(key, title_en, title_si, assessed, guide_score, critical, drv_en, drv_si, feature_row)

    k_assessed, k_guide, k_crit, k_en, k_si, ckd_stage = _evaluate_kidney(clean_vals, egfr)
    kidney_dom = _fuse_domain(
        "kidney",
        "Kidney & Renal Function",
        "වකුගඩු ක්‍රියාකාරිත්වය",
        k_assessed,
        k_guide,
        k_crit,
        k_en,
        k_si,
        feature_row,
    )
    kidney_dom["egfr"] = egfr
    kidney_dom["ckd_stage"] = ckd_stage
    domains["kidney"] = kidney_dom

    # Aggregate Overall Lab Wellness Score (0..100) and Overall Risk Tier
    assessed_domains = [d for d in domains.values() if d["assessed"]]
    avg_risk = float(np.mean([d["hybrid_risk_score"] for d in assessed_domains]))
    max_risk = float(np.max([d["hybrid_risk_score"] for d in assessed_domains]))
    # Weighted towards worst organ risk so a severe issue in one organ isn't hidden by three normal ones
    composite_risk = 0.55 * max_risk + 0.45 * avg_risk
    overall_wellness_score = round(max(5.0, min(99.0, (1.0 - composite_risk) * 100.0)), 1)

    worst_tier = max(
        (d["risk_tier"] for d in assessed_domains),
        key=_tier_severity,
        default="LOW",
    )
    critical_alert = worst_tier == "CRITICAL"

    recommendations = _build_recommendations(domains, clean_vals, egfr)

    return {
        "engine_version": "carevora_lab_hybrid_v1",
        "evaluation_mode": "hybrid_clinical_ml" if _load_model_bundle() is not None else "clinical_guidelines_only",
        "overall_wellness_score": overall_wellness_score,
        "overall_risk_tier": worst_tier,
        "critical_alert_triggered": critical_alert,
        "assessed_panels_count": len(assessed_domains),
        "biomarkers_count": len(clean_vals),
        "abnormal_count": len(abnormal_biomarkers),
        "derived_indices": {
            "egfr_ckd_epi_2021": egfr,
            "ckd_stage": ckd_stage,
            "tg_hdl_ratio": tg_hdl_ratio,
            "non_hdl_cholesterol": non_hdl,
            "ast_alt_ratio": ast_alt_ratio,
        },
        "domains": domains,
        "biomarker_statuses": biomarker_statuses,
        "abnormal_biomarkers": abnormal_biomarkers,
        "recommendations": recommendations,
        "disclaimer": (
            "Clinical decision-support screening only (non-diagnostic). All OCR-extracted values "
            "and AI-assisted risk summaries must be reviewed by a qualified healthcare professional."
        ),
        "disclaimer_si": (
            "මෙය වෛද්‍ය රෝග විනිශ්චයක් නොව සත්කාර සහායක පරීක්ෂාවකි. OCR මගින් ලබාගත් සියලුම අගයන් "
            "සහ අවදානම් සාරාංශ සුදුසුකම් ලත් වෛද්‍යවරයෙකු ලවා තහවුරු කර ගන්න."
        ),
    }


def _fuse_domain(
    key: str,
    title_en: str,
    title_si: str,
    assessed: bool,
    guide_score: float,
    critical: bool,
    drivers_en: List[str],
    drivers_si: List[str],
    feature_row: Dict[str, Optional[float]],
) -> Dict[str, Any]:
    if not assessed:
        return {
            "key": key,
            "title": title_en,
            "title_si": title_si,
            "assessed": False,
            "risk_tier": "NOT_ASSESSED",
            "hybrid_risk_score": 0.0,
            "guideline_score": 0.0,
            "ml_risk_score": None,
            "wellness_score": None,
            "drivers": ["No biomarkers from this panel were present in the lab report."],
            "drivers_si": ["මෙම කොටසට අදාළ රසායනාගාර අගයන් වාර්තාවේ නොමැත."],
        }

    ml_pred = _predict_ml_risk(key, feature_row)
    ml_score = ml_pred["risk_score"] if ml_pred is not None else None

    if ml_score is not None:
        hybrid_score = round(0.60 * guide_score + 0.40 * ml_score, 4)
        # Never let ML downplay a clinically critical or high-threshold guideline trigger
        if critical:
            hybrid_score = max(hybrid_score, 0.90)
        elif guide_score >= 0.72:
            hybrid_score = max(hybrid_score, 0.65)
    else:
        hybrid_score = round(guide_score, 4)

    tier = _tier_from_score(hybrid_score, critical)
    wellness = round(max(5.0, min(99.0, (1.0 - hybrid_score) * 100.0)), 1)

    return {
        "key": key,
        "title": title_en,
        "title_si": title_si,
        "assessed": True,
        "risk_tier": tier,
        "hybrid_risk_score": hybrid_score,
        "guideline_score": round(guide_score, 4),
        "ml_risk_score": ml_score,
        "ml_probabilities": ml_pred,
        "wellness_score": wellness,
        "drivers": drivers_en,
        "drivers_si": drivers_si,
    }


def get_sample_lab_reports() -> List[Dict[str, Any]]:
    """Built-in realistic Sri Lankan laboratory report samples for quick demo & testing."""
    return [
        {
            "id": "elevated_glycemic_lipid",
            "title": "Asiri Diagnostics — Combined Sugar & Lipid Panel (High Risk)",
            "title_si": "ආසිරි රසායනාගාරය — සීනි සහ කොලෙස්ටරෝල් වාර්තාව (ඉහළ අවදානම්)",
            "raw_text": (
                "ASIRI DIAGNOSTICS LABORATORIES - COLOMBO\n"
                "Patient Age / Sex: 72 Yrs / Male\n"
                "Fasting Blood Sugar (FBS)     148 mg/dL     70 - 99\n"
                "HbA1c (Glycated Haemoglobin)  7.4 %         < 5.7\n"
                "Total Cholesterol             246 mg/dL     < 200\n"
                "HDL Cholesterol               38 mg/dL      >= 40\n"
                "LDL Cholesterol               164 mg/dL     < 100\n"
                "Triglycerides                 220 mg/dL     < 150\n"
                "ALT (SGPT)                    54 U/L        7 - 45\n"
                "AST (SGOT)                    42 U/L        8 - 40\n"
                "Serum Creatinine              1.35 mg/dL    0.6 - 1.2\n"
            ),
        },
        {
            "id": "healthy_senior_panel",
            "title": "Nawaloka Hospital Lab — Routine Annual Panel (Healthy / Low Risk)",
            "title_si": "නවලෝක රෝහල — සාමාන්‍ය වාර්ෂික රුධිර වාර්තාව (අඩු අවදානම්)",
            "raw_text": (
                "NAWALOKA METROPOLIS LABORATORIES\n"
                "Age / Gender: 66 Years / Female\n"
                "Fasting Glucose               88 mg/dL      70 - 99\n"
                "HbA1c                         5.3 %         < 5.7\n"
                "Total Cholesterol             178 mg/dL     < 200\n"
                "HDL-C                         56 mg/dL      >= 45\n"
                "LDL-C                         92 mg/dL      < 100\n"
                "Triglycerides                 118 mg/dL     < 150\n"
                "ALT (SGPT)                    24 U/L        7 - 45\n"
                "AST (SGOT)                    22 U/L        8 - 40\n"
                "GGT                           28 U/L        8 - 55\n"
                "Serum Creatinine              0.82 mg/dL    0.6 - 1.2\n"
                "Blood Urea                    28 mg/dL      15 - 45\n"
            ),
        },
        {
            "id": "si_units_renal_watch",
            "title": "Durdans Laboratory — SI Units (mmol/L & µmol/L) Auto-Conversion Demo",
            "title_si": "ඩර්ඩන්ස් රසායනාගාරය — SI ඒකක ස්වයංක්‍රීය පරිවර්තන වාර්තාව",
            "raw_text": (
                "DURDANS LABORATORY SERVICES\n"
                "Age: 74 Yrs   Sex: Male\n"
                "Fasting Blood Sugar           6.4 mmol/L    3.9 - 5.5\n"
                "HbA1c                         45 mmol/mol   < 39\n"
                "LDL Cholesterol               3.6 mmol/L    < 2.6\n"
                "HDL Cholesterol               1.1 mmol/L    >= 1.0\n"
                "Triglycerides                 2.1 mmol/L    < 1.7\n"
                "ALT (SGPT)                    36 U/L        7 - 45\n"
                "Serum Creatinine              155 umol/L    53 - 106\n"
            ),
        },
    ]
