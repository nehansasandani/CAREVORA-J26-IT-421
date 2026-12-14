"""
Unit and end-to-end tests for the independent Carevora Lab Report Scanner module:
  - Biomarker regex & Sri Lankan lab format parsing
  - Automatic SI-to-conventional unit conversions
  - Real RapidOCR image extraction on a rendered lab report
  - Real PyMuPDF PDF extraction
  - Hybrid Clinical Guidelines + Trained ML Ensemble risk evaluation & bilingual recommendations
"""

from __future__ import annotations

import io
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw

AI_SERVICE_DIR = Path(__file__).resolve().parents[1]
if str(AI_SERVICE_DIR) not in sys.path:
    sys.path.insert(0, str(AI_SERVICE_DIR))

from lab_scanner.biomarker_parser import parse_biomarkers_from_raw_text
from lab_scanner.clinical_risk_engine import analyze_lab_biomarkers, get_model_info
from lab_scanner.ocr_engine import extract_text_from_document, get_ocr_engine_status
from lab_scanner.train_lab_risk_model import compute_egfr_ckd_epi_2021


def _render_synthetic_lab_image(lines: list[str]) -> bytes:
    img = Image.new("RGB", (1100, 120 + len(lines) * 48), color=(255, 255, 255))
    draw = ImageDraw.Draw(img)
    y = 35
    for line in lines:
        draw.text((40, y), line, fill=(15, 15, 15))
        y += 46
    # Scale up slightly for clear synthetic bitmap legibility
    img = img.resize((img.width * 2, img.height * 2), Image.Resampling.NEAREST)
    buf = io.BytesIO()
    img.save(buf, format="PNG")
    return buf.getvalue()


def test_sri_lankan_synonyms_and_si_conversions():
    text = """
    DURDANS DIAGNOSTICS LABORATORY
    Patient Age / Sex: 72 Yrs / Male
    Fasting Blood Sugar (FBS)   6.8 mmol/L   3.9 - 5.5
    HbA1c                       48 mmol/mol  < 39
    Total Cholesterol           5.8 mmol/L   < 5.2
    HDL Cholesterol             1.0 mmol/L   >= 1.0
    LDL Cholesterol             3.8 mmol/L   < 2.6
    Triglycerides               2.4 mmol/L   < 1.7
    ALT (SGPT)                  62 U/L       7 - 45
    AST (SGOT)                  48 U/L       8 - 40
    Gamma GT                    70 U/L       8 - 55
    Serum Creatinine            145 umol/L   53 - 106
    Blood Urea                  52 mg/dL     15 - 45
    """
    parsed = parse_biomarkers_from_raw_text(text)
    vals = parsed["biomarkers"]

    assert parsed["detected_count"] == 11
    assert parsed["extracted_age"] == 72
    assert parsed["extracted_sex"] == "male"
    assert 120.0 <= vals["fasting_glucose"] <= 125.0  # 6.8 * 18.0182 = 122.5
    assert 6.3 <= vals["hba1c"] <= 6.8  # (48 / 10.929) + 2.15 = 6.5
    assert 140.0 <= vals["ldl"] <= 152.0  # 3.8 * 38.67 = 146.9
    assert 1.55 <= vals["creatinine"] <= 1.72  # 145 / 88.4 = 1.64
    assert vals["alt"] == 62.0
    assert vals["ast"] == 48.0
    assert vals["ggt"] == 70.0
    assert len(parsed["warnings"]) >= 5


def test_real_ocr_on_rendered_lab_report_image():
    status = get_ocr_engine_status()
    assert status["rapidocr_available"], f"RapidOCR must be installed: {status}"

    img_bytes = _render_synthetic_lab_image([
        "ASIRI LABORATORY SERVICES",
        "Fasting Blood Sugar 138 mg/dL 70-99",
        "HbA1c 7.2 %",
        "LDL Cholesterol 158 mg/dL",
        "HDL Cholesterol 42 mg/dL",
        "Triglycerides 215 mg/dL",
        "ALT (SGPT) 58 U/L",
        "Serum Creatinine 1.3 mg/dL",
    ])
    ocr_out = extract_text_from_document(img_bytes, "asiri_report.png")
    from lab_scanner.biomarker_parser import parse_biomarkers_from_lines

    parsed = parse_biomarkers_from_lines(ocr_out.lines)
    vals = parsed["biomarkers"]
    assert parsed["detected_count"] >= 5, f"Too few detected from OCR: {parsed}"
    assert vals.get("fasting_glucose") == 138.0
    assert vals.get("ldl") == 158.0
    assert vals.get("triglycerides") == 215.0


def test_real_pdf_lab_report_extraction():
    import fitz  # type: ignore

    doc = fitz.open()
    page = doc.new_page()
    page.insert_text(
        (50, 60),
        "NAWALOKA LAB REPORT\n"
        "Fasting Glucose 94 mg/dL 70-99\n"
        "HbA1c 5.4 %\n"
        "Total Cholesterol 182 mg/dL\n"
        "HDL Cholesterol 54 mg/dL\n"
        "LDL Cholesterol 96 mg/dL\n"
        "Serum Creatinine 0.85 mg/dL\n",
        fontsize=12,
    )
    pdf_bytes = doc.tobytes()
    doc.close()

    ocr_out = extract_text_from_document(pdf_bytes, "nawaloka.pdf")
    from lab_scanner.biomarker_parser import parse_biomarkers_from_lines

    parsed = parse_biomarkers_from_lines(ocr_out.lines)
    assert ocr_out.source_type == "pdf_text"
    assert parsed["biomarkers"]["fasting_glucose"] == 94.0
    assert parsed["biomarkers"]["hba1c"] == 5.4
    assert parsed["biomarkers"]["creatinine"] == 0.85


def test_hybrid_risk_engine_healthy_vs_high_vs_critical():
    info = get_model_info()
    assert info["ml_loaded"] is True

    # 1. Healthy elder profile
    healthy = analyze_lab_biomarkers(
        {
            "fasting_glucose": 86,
            "hba1c": 5.2,
            "total_cholesterol": 175,
            "hdl": 58,
            "ldl": 88,
            "triglycerides": 110,
            "alt": 22,
            "ast": 21,
            "ggt": 25,
            "creatinine": 0.8,
        },
        age=68,
        sex="female",
    )
    assert healthy["evaluation_mode"] == "hybrid_clinical_ml"
    assert healthy["overall_risk_tier"] == "LOW"
    assert healthy["overall_wellness_score"] >= 75.0
    assert healthy["critical_alert_triggered"] is False
    assert healthy["derived_indices"]["egfr_ckd_epi_2021"] >= 65.0
    assert len(healthy["recommendations"]) >= 1
    assert all(r["title_si"] and r["description_si"] for r in healthy["recommendations"])

    # 2. High glycemic + lipid profile
    high_res = analyze_lab_biomarkers(
        {
            "fasting_glucose": 152,
            "hba1c": 7.6,
            "ldl": 168,
            "hdl": 36,
            "triglycerides": 240,
            "alt": 52,
            "creatinine": 1.35,
        },
        age=74,
        sex="male",
    )
    assert high_res["overall_risk_tier"] in ("HIGH", "CRITICAL")
    assert high_res["domains"]["glycemic"]["risk_tier"] == "HIGH"
    assert high_res["domains"]["cardiovascular"]["risk_tier"] == "HIGH"
    assert high_res["overall_wellness_score"] < 60.0
    assert any(r["category"] == "diet_plan" for r in high_res["recommendations"])
    assert any(r["category"] == "medical_followup" for r in high_res["recommendations"])

    # 3. Critical safety override (severe hyperglycemia + renal decline)
    crit = analyze_lab_biomarkers(
        {"fasting_glucose": 285, "creatinine": 3.2},
        age=78,
        sex="male",
    )
    assert crit["overall_risk_tier"] == "CRITICAL"
    assert crit["critical_alert_triggered"] is True
    assert crit["derived_indices"]["egfr_ckd_epi_2021"] < 30.0
    assert any(r["priority"] == "URGENT" for r in crit["recommendations"])


def test_ckd_epi_2021_sanity():
    egfr_normal = compute_egfr_ckd_epi_2021(0.8, 65, 1.0)
    egfr_reduced = compute_egfr_ckd_epi_2021(2.2, 75, 0.0)
    assert 70.0 <= egfr_normal <= 105.0
    assert 20.0 <= egfr_reduced <= 40.0


if __name__ == "__main__":
    test_ckd_epi_2021_sanity()
    test_sri_lankan_synonyms_and_si_conversions()
    test_real_ocr_on_rendered_lab_report_image()
    test_real_pdf_lab_report_extraction()
    test_hybrid_risk_engine_healthy_vs_high_vs_critical()
    print("ALL LAB SCANNER PYTHON TESTS PASSED!")
