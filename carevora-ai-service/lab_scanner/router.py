"""
FastAPI Router for the independent Lab Report Scanner module.
Mounted onto the Carevora AI Microservice without modifying any existing metabolic routes.
"""

from __future__ import annotations

from typing import Dict, Optional

from fastapi import APIRouter, File, HTTPException, UploadFile
from fastapi.concurrency import run_in_threadpool
from pydantic import BaseModel, Field

from .biomarker_parser import parse_biomarkers_from_lines, parse_biomarkers_from_raw_text
from .clinical_risk_engine import (
    analyze_lab_biomarkers,
    get_model_info,
    get_sample_lab_reports,
)
from .ocr_engine import extract_text_from_document, get_ocr_engine_status

lab_scanner_router = APIRouter(prefix="/api/ml/lab-scanner", tags=["Lab Report Scanner"])

MAX_UPLOAD_BYTES = 10 * 1024 * 1024  # 10 MB


class LabTextParseRequest(BaseModel):
    raw_text: str = Field(..., min_length=3, description="Raw lab report text to parse into structured biomarkers")


class LabAnalyzeRequest(BaseModel):
    resident_id: Optional[int] = None
    age: Optional[float] = Field(default=None, ge=18, le=120)
    sex: Optional[str] = Field(default=None, description="'male' or 'female'")
    biomarkers: Dict[str, Optional[float]] = Field(
        ...,
        description="Verified clinical biomarker values keyed by standard name (e.g. fasting_glucose, hba1c, ldl, creatinine)",
    )


@lab_scanner_router.post(
    "/ocr-extract",
    summary="Extract structured clinical biomarkers from an uploaded lab report image or PDF via OCR",
)
async def ocr_extract_lab_report(file: UploadFile = File(...)):
    file_bytes = await file.read()
    if not file_bytes:
        raise HTTPException(status_code=400, detail="Uploaded lab report file is empty.")
    if len(file_bytes) > MAX_UPLOAD_BYTES:
        raise HTTPException(status_code=413, detail="Uploaded file exceeds the 10 MB maximum size limit.")

    filename = file.filename or "lab_report.png"

    try:
        ocr_output = await run_in_threadpool(extract_text_from_document, file_bytes, filename)
        parsed = await run_in_threadpool(parse_biomarkers_from_lines, ocr_output.lines)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"Lab OCR extraction failed: {exc}") from exc

    all_warnings = list(ocr_output.warnings) + list(parsed["warnings"])
    return {
        "success": True,
        "filename": filename,
        "source_type": ocr_output.source_type,
        "engine": ocr_output.engine,
        "pages_processed": ocr_output.pages_processed,
        "detected_count": parsed["detected_count"],
        "panels_detected": parsed["panels_detected"],
        "extracted_age": parsed.get("extracted_age"),
        "extracted_sex": parsed.get("extracted_sex"),
        "biomarkers": parsed["biomarkers"],
        "items": parsed["items"],
        "warnings": all_warnings,
        "raw_text": ocr_output.raw_text,
    }


@lab_scanner_router.post(
    "/parse-text",
    summary="Parse pasted or sample lab report text into structured clinical biomarkers",
)
def parse_lab_report_text(req: LabTextParseRequest):
    parsed = parse_biomarkers_from_raw_text(req.raw_text)
    return {
        "success": True,
        "source_type": "text",
        "engine": "biomarker_parser",
        "pages_processed": 1,
        "detected_count": parsed["detected_count"],
        "panels_detected": parsed["panels_detected"],
        "extracted_age": parsed.get("extracted_age"),
        "extracted_sex": parsed.get("extracted_sex"),
        "biomarkers": parsed["biomarkers"],
        "items": parsed["items"],
        "warnings": parsed["warnings"],
        "raw_text": req.raw_text,
    }


@lab_scanner_router.post(
    "/analyze",
    summary="Run Hybrid Clinical Guidelines + ML Ensemble risk assessment and bilingual recommendations",
)
def analyze_lab_report(req: LabAnalyzeRequest):
    try:
        result = analyze_lab_biomarkers(
            biomarkers=req.biomarkers,
            age=req.age,
            sex=req.sex,
        )
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"Lab risk analysis failed: {exc}") from exc

    return {
        "success": True,
        "resident_id": req.resident_id,
        **result,
    }


@lab_scanner_router.get(
    "/model-info",
    summary="Hybrid Lab Risk ML ensemble metrics, OCR engine status, and supported biomarkers",
)
def lab_scanner_model_info():
    return {
        "success": True,
        "ocr": get_ocr_engine_status(),
        "risk_engine": get_model_info(),
    }


@lab_scanner_router.get(
    "/samples",
    summary="Built-in sample Sri Lankan lab reports for quick testing and demonstrations",
)
def lab_scanner_samples():
    samples = get_sample_lab_reports()
    enriched = []
    for s in samples:
        parsed = parse_biomarkers_from_raw_text(s["raw_text"])
        enriched.append({
            **s,
            "detected_count": parsed["detected_count"],
            "extracted_age": parsed.get("extracted_age"),
            "extracted_sex": parsed.get("extracted_sex"),
            "biomarkers": parsed["biomarkers"],
            "items": parsed["items"],
            "warnings": parsed["warnings"],
        })
    return {
        "success": True,
        "samples": enriched,
    }
