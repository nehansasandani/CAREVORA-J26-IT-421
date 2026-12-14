"""
OCR & Document Extraction Engine for Clinical Lab Reports.
Supports JPG, PNG, WEBP, BMP images and multi-page PDF lab reports (both digital text PDFs
and scanned image PDFs) using OpenCV preprocessing, PyMuPDF, and RapidOCR.
"""

from __future__ import annotations

import logging
from dataclasses import dataclass, field
from typing import List, Optional, Tuple

import cv2
import numpy as np

logger = logging.getLogger(__name__)

_OCR_INSTANCE = None
_OCR_LOAD_ERROR: Optional[str] = None


@dataclass
class OcrLine:
    text: str
    confidence: float
    y_center: float = 0.0
    x_min: float = 0.0


@dataclass
class OcrExtractionOutput:
    lines: List[OcrLine] = field(default_factory=list)
    raw_text: str = ""
    source_type: str = "image"  # "image" | "pdf_text" | "pdf_ocr"
    pages_processed: int = 1
    engine: str = "rapidocr"
    warnings: List[str] = field(default_factory=list)


def _get_rapid_ocr():
    """Lazy-load RapidOCR once per process."""
    global _OCR_INSTANCE, _OCR_LOAD_ERROR
    if _OCR_INSTANCE is not None:
        return _OCR_INSTANCE
    try:
        from rapidocr_onnxruntime import RapidOCR  # type: ignore

        _OCR_INSTANCE = RapidOCR()
        _OCR_LOAD_ERROR = None
        return _OCR_INSTANCE
    except Exception as exc:
        _OCR_LOAD_ERROR = str(exc)
        logger.warning("RapidOCR unavailable: %s", exc)
        return None


def get_ocr_engine_status() -> dict:
    engine = _get_rapid_ocr()
    has_pdf = False
    try:
        import pymupdf as fitz  # noqa: F401  type: ignore

        has_pdf = True
    except Exception:
        has_pdf = False
    return {
        "rapidocr_available": engine is not None,
        "rapidocr_error": _OCR_LOAD_ERROR,
        "pdf_support": has_pdf,
    }


def _preprocess_image_for_ocr(image_bgr: np.ndarray) -> np.ndarray:
    """Enhance lab report photo legibility while preserving crisp printed text."""
    h, w = image_bgr.shape[:2]

    # Upscale low-resolution images so small tabular numbers read cleanly
    min_dim = min(h, w)
    if min_dim < 900:
        scale = min(2.2, 1100.0 / max(min_dim, 1))
        image_bgr = cv2.resize(
            image_bgr,
            (int(w * scale), int(h * scale)),
            interpolation=cv2.INTER_CUBIC,
        )
    elif max(h, w) > 2600:
        scale = 2400.0 / max(h, w)
        image_bgr = cv2.resize(
            image_bgr,
            (int(w * scale), int(h * scale)),
            interpolation=cv2.INTER_AREA,
        )

    gray = cv2.cvtColor(image_bgr, cv2.COLOR_BGR2GRAY)
    # Mild contrast enhancement (CLAHE) helps unevenly lit phone photos of paper reports
    clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8))
    enhanced = clahe.apply(gray)
    # Mild denoising without blurring thin decimal points
    denoised = cv2.bilateralFilter(enhanced, d=5, sigmaColor=35, sigmaSpace=35)
    return cv2.cvtColor(denoised, cv2.COLOR_GRAY2BGR)


def _group_boxes_into_rows(raw_results: list) -> List[OcrLine]:
    """
    RapidOCR returns items of [box_points, text, score].
    Group bounding boxes that lie on the same horizontal row so tabular
    'Test Name | Result | Unit | Ref Range' stay on a single parseable line.
    """
    if not raw_results:
        return []

    tokens: List[Tuple[float, float, float, str, float]] = []
    heights: List[float] = []

    for item in raw_results:
        if not item or len(item) < 2:
            continue
        box = item[0]
        text = str(item[1]).strip()
        score = float(item[2]) if len(item) > 2 and item[2] is not None else 0.85
        if not text:
            continue
        try:
            ys = [float(pt[1]) for pt in box]
            xs = [float(pt[0]) for pt in box]
            y_center = (min(ys) + max(ys)) / 2.0
            x_min = min(xs)
            box_h = max(ys) - min(ys)
            if box_h > 0:
                heights.append(box_h)
            tokens.append((y_center, x_min, box_h, text, score))
        except Exception:
            tokens.append((0.0, 0.0, 14.0, text, score))

    if not tokens:
        return []

    median_h = float(np.median(heights)) if heights else 18.0
    row_tolerance = max(10.0, median_h * 0.65)

    # Sort top-to-bottom first
    tokens.sort(key=lambda t: t[0])

    rows: List[List[Tuple[float, float, float, str, float]]] = []
    for tok in tokens:
        placed = False
        for row in reversed(rows[-4:]):
            row_y = float(np.mean([r[0] for r in row]))
            if abs(tok[0] - row_y) <= row_tolerance:
                row.append(tok)
                placed = True
                break
        if not placed:
            rows.append([tok])

    # Sort rows top-to-bottom and tokens within each row left-to-right
    rows.sort(key=lambda r: float(np.mean([t[0] for t in r])))
    grouped: List[OcrLine] = []
    for row in rows:
        row.sort(key=lambda t: t[1])
        joined_text = "   ".join(t[3] for t in row)
        avg_conf = float(np.mean([t[4] for t in row]))
        y_avg = float(np.mean([t[0] for t in row]))
        x_left = min(t[1] for t in row)
        grouped.append(
            OcrLine(
                text=joined_text,
                confidence=round(avg_conf, 3),
                y_center=y_avg,
                x_min=x_left,
            )
        )
    return grouped


def _run_ocr_on_bgr(image_bgr: np.ndarray) -> Tuple[List[OcrLine], List[str]]:
    ocr = _get_rapid_ocr()
    if ocr is None:
        raise RuntimeError(
            "OCR engine (rapidocr-onnxruntime) is not installed on the AI service. "
            f"Detail: {_OCR_LOAD_ERROR or 'missing dependency'}"
        )

    warnings: List[str] = []
    processed = _preprocess_image_for_ocr(image_bgr)
    res_proc, _ = ocr(processed)
    lines_proc = _group_boxes_into_rows(res_proc or [])

    # If preprocessed image produced very few lines, also try the original image and pick richer output
    if len(lines_proc) < 4:
        res_orig, _ = ocr(image_bgr)
        lines_orig = _group_boxes_into_rows(res_orig or [])
        if len(lines_orig) > len(lines_proc):
            lines_proc = lines_orig

    if not lines_proc:
        warnings.append("No readable text was detected in the uploaded image. Try a clearer, well-lit photo.")

    return lines_proc, warnings


def extract_text_from_document(file_bytes: bytes, filename: str = "report.png") -> OcrExtractionOutput:
    """
    Extract structured text lines from an image (JPG/PNG/WEBP/BMP) or PDF lab report.
    """
    if not file_bytes:
        raise ValueError("Uploaded file is empty.")

    lower_name = (filename or "").lower()
    is_pdf = lower_name.endswith(".pdf") or file_bytes[:5] == b"%PDF-"

    if is_pdf:
        return _extract_from_pdf(file_bytes)

    # Decode image bytes using OpenCV
    np_buf = np.frombuffer(file_bytes, dtype=np.uint8)
    image_bgr = cv2.imdecode(np_buf, cv2.IMREAD_COLOR)
    if image_bgr is None:
        raise ValueError("Unable to decode image. Please upload a valid JPG, PNG, WEBP, or PDF lab report.")

    lines, warnings = _run_ocr_on_bgr(image_bgr)
    raw_text = "\n".join(line.text for line in lines)
    return OcrExtractionOutput(
        lines=lines,
        raw_text=raw_text,
        source_type="image",
        pages_processed=1,
        engine="rapidocr",
        warnings=warnings,
    )


def _extract_from_pdf(pdf_bytes: bytes) -> OcrExtractionOutput:
    try:
        import pymupdf as fitz  # PyMuPDF  type: ignore
    except ImportError as exc:
        raise RuntimeError(
            "PDF lab report support requires PyMuPDF (pymupdf). Please install pymupdf or upload a JPG/PNG image."
        ) from exc

    doc = fitz.open(stream=pdf_bytes, filetype="pdf")
    max_pages = min(len(doc), 5)
    all_lines: List[OcrLine] = []
    warnings: List[str] = []
    used_ocr = False

    if len(doc) > max_pages:
        warnings.append(f"PDF has {len(doc)} pages; scanned the first {max_pages} pages.")

    try:
        for page_idx in range(max_pages):
            page = doc[page_idx]
            text = (page.get_text("text") or "").strip()
            non_empty = [ln.strip() for ln in text.splitlines() if ln.strip()]

            if len(non_empty) >= 4:
                # Digital text PDF — extract cleanly with high confidence
                for ln in non_empty:
                    all_lines.append(OcrLine(text=ln, confidence=0.98))
            else:
                # Scanned PDF page — render at 220 DPI and run RapidOCR
                used_ocr = True
                pix = page.get_pixmap(dpi=220)
                img_array = np.frombuffer(pix.samples, dtype=np.uint8).reshape(pix.height, pix.width, pix.n)
                if pix.n == 4:
                    bgr = cv2.cvtColor(img_array, cv2.COLOR_RGBA2BGR)
                elif pix.n == 3:
                    bgr = cv2.cvtColor(img_array, cv2.COLOR_RGB2BGR)
                else:
                    bgr = cv2.cvtColor(img_array, cv2.COLOR_GRAY2BGR)
                page_lines, page_warnings = _run_ocr_on_bgr(bgr)
                all_lines.extend(page_lines)
                warnings.extend(page_warnings)
    finally:
        doc.close()

    return OcrExtractionOutput(
        lines=all_lines,
        raw_text="\n".join(ln.text for ln in all_lines),
        source_type="pdf_ocr" if used_ocr else "pdf_text",
        pages_processed=max_pages,
        engine="pymupdf+rapidocr" if used_ocr else "pymupdf",
        warnings=warnings,
    )
