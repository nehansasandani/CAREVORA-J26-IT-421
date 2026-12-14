"""
Clinical Lab Report Biomarker Parser.
Recognizes Sri Lankan (Asiri, Nawaloka, Durdans, Lanka Hospitals, Government hospital slips)
and international laboratory report layouts, handles synonym matching, reference-range filtering,
automatic SI-to-conventional unit conversion, and plausible range validation.
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from typing import Any, Dict, List, Optional, Tuple

from .ocr_engine import OcrLine


@dataclass(frozen=True)
class BiomarkerSpec:
    key: str
    label: str
    panel: str  # "glycemic" | "lipid" | "liver" | "kidney"
    standard_unit: str
    reference_range_text: str
    plausible_min: float
    plausible_max: float
    normal_low: Optional[float]
    normal_high: Optional[float]
    borderline_high: Optional[float]
    critical_high: Optional[float]
    critical_low: Optional[float]
    patterns: Tuple[str, ...]
    # Unit conversion: (unit regex, multiplier or custom fn name, source label)
    alt_units: Tuple[Tuple[str, str, str], ...] = ()


BIOMARKER_SPECS: Tuple[BiomarkerSpec, ...] = (
    BiomarkerSpec(
        key="fasting_glucose",
        label="Fasting Blood Glucose (FBS)",
        panel="glycemic",
        standard_unit="mg/dL",
        reference_range_text="70 – 99 mg/dL",
        plausible_min=35.0,
        plausible_max=600.0,
        normal_low=70.0,
        normal_high=99.9,
        borderline_high=125.9,
        critical_high=250.0,
        critical_low=55.0,
        patterns=(
            r"\bfasting\s+blood\s+sugar\b",
            r"\bfasting\s+plasma\s+glucose\b",
            r"\bfasting\s+glucose\b",
            r"\bglucose\s*[\(\-\s]*fasting[\)\s]*",
            r"\bblood\s+glucose\s*\(?\s*fasting\s*\)?",
            r"\bf\.?\s*b\.?\s*s\.?\b",
        ),
        alt_units=((r"mmol\s*/\s*l", "mul:18.0182", "mmol/L"),),
    ),
    BiomarkerSpec(
        key="hba1c",
        label="HbA1c (Glycated Haemoglobin)",
        panel="glycemic",
        standard_unit="%",
        reference_range_text="< 5.7 %",
        plausible_min=3.2,
        plausible_max=19.5,
        normal_low=None,
        normal_high=5.69,
        borderline_high=6.49,
        critical_high=9.5,
        critical_low=None,
        patterns=(
            r"\bhb\s*a\s*1\s*c\b",
            r"\bglycated\s+h(?:a)?emoglobin\b",
            r"\bglycosylated\s+h(?:a)?emoglobin\b",
            r"\bhemoglobin\s+a1c\b",
            r"\ba1c\b",
        ),
        alt_units=((r"mmol\s*/\s*mol", "ifcc_hba1c", "mmol/mol"),),
    ),
    BiomarkerSpec(
        key="random_glucose",
        label="Random / Post-Prandial Glucose",
        panel="glycemic",
        standard_unit="mg/dL",
        reference_range_text="< 140 mg/dL",
        plausible_min=40.0,
        plausible_max=650.0,
        normal_low=70.0,
        normal_high=139.9,
        borderline_high=199.9,
        critical_high=300.0,
        critical_low=55.0,
        patterns=(
            r"\brandom\s+blood\s+sugar\b",
            r"\brandom\s+glucose\b",
            r"\bpost[\s\-]*prandial\s+blood\s+sugar\b",
            r"\bp\.?\s*p\.?\s*b\.?\s*s\.?\b",
            r"\br\.?\s*b\.?\s*s\.?\b",
        ),
        alt_units=((r"mmol\s*/\s*l", "mul:18.0182", "mmol/L"),),
    ),
    BiomarkerSpec(
        key="total_cholesterol",
        label="Total Cholesterol",
        panel="lipid",
        standard_unit="mg/dL",
        reference_range_text="< 200 mg/dL",
        plausible_min=70.0,
        plausible_max=550.0,
        normal_low=None,
        normal_high=199.9,
        borderline_high=239.9,
        critical_high=320.0,
        critical_low=None,
        patterns=(
            r"\btotal\s+cholesterol\b",
            r"\bcholesterol[\s,\-\(]*total\)?",
            r"\bserum\s+cholesterol\b",
            r"\bchol[\s\-]*total\b",
        ),
        alt_units=((r"mmol\s*/\s*l", "mul:38.67", "mmol/L"),),
    ),
    BiomarkerSpec(
        key="hdl",
        label="HDL Cholesterol",
        panel="lipid",
        standard_unit="mg/dL",
        reference_range_text=">= 40 mg/dL (M) / >= 50 (F)",
        plausible_min=10.0,
        plausible_max=160.0,
        normal_low=45.0,
        normal_high=None,
        borderline_high=None,
        critical_high=None,
        critical_low=25.0,
        patterns=(
            r"\bhdl\s*[\-\s]*cholesterol\b",
            r"\bcholesterol[\s,\-\(]*hdl\)?",
            r"\bhdl\s*[\-\s]*c\b",
            r"\bhigh\s+density\s+lipoprotein\b",
            r"\bhdl\b(?!\s*/|\s*ratio|\s*to)",
        ),
        alt_units=((r"mmol\s*/\s*l", "mul:38.67", "mmol/L"),),
    ),
    BiomarkerSpec(
        key="ldl",
        label="LDL Cholesterol",
        panel="lipid",
        standard_unit="mg/dL",
        reference_range_text="< 100 mg/dL",
        plausible_min=15.0,
        plausible_max=400.0,
        normal_low=None,
        normal_high=99.9,
        borderline_high=159.9,
        critical_high=190.0,
        critical_low=None,
        patterns=(
            r"\bldl\s*[\-\s]*cholesterol\b",
            r"\bcholesterol[\s,\-\(]*ldl\)?",
            r"\bldl\s*[\-\s]*c\b",
            r"\blow\s+density\s+lipoprotein\b",
            r"\bldl\b(?!\s*/|\s*ratio)",
        ),
        alt_units=((r"mmol\s*/\s*l", "mul:38.67", "mmol/L"),),
    ),
    BiomarkerSpec(
        key="triglycerides",
        label="Triglycerides (TG)",
        panel="lipid",
        standard_unit="mg/dL",
        reference_range_text="< 150 mg/dL",
        plausible_min=20.0,
        plausible_max=1800.0,
        normal_low=None,
        normal_high=149.9,
        borderline_high=199.9,
        critical_high=500.0,
        critical_low=None,
        patterns=(
            r"\btriglycerides?\b",
            r"\bserum\s+triglycerides?\b",
            r"\btrig\b",
            r"\bt\.?g\.?\b(?=\s*[:\d])",
        ),
        alt_units=((r"mmol\s*/\s*l", "mul:88.57", "mmol/L"),),
    ),
    BiomarkerSpec(
        key="alt",
        label="ALT (SGPT)",
        panel="liver",
        standard_unit="U/L",
        reference_range_text="7 – 45 U/L",
        plausible_min=3.0,
        plausible_max=1800.0,
        normal_low=None,
        normal_high=45.0,
        borderline_high=80.0,
        critical_high=150.0,
        critical_low=None,
        patterns=(
            r"\balt\s*\(\s*sgpt\s*\)",
            r"\bsgpt\s*\(\s*alt\s*\)",
            r"\balanine\s+(?:amino)?transferase\b",
            r"\bs\.?g\.?p\.?t\.?\b",
            r"\balt\b(?!\s*/)",
        ),
    ),
    BiomarkerSpec(
        key="ast",
        label="AST (SGOT)",
        panel="liver",
        standard_unit="U/L",
        reference_range_text="8 – 40 U/L",
        plausible_min=3.0,
        plausible_max=1800.0,
        normal_low=None,
        normal_high=40.0,
        borderline_high=75.0,
        critical_high=150.0,
        critical_low=None,
        patterns=(
            r"\bast\s*\(\s*sgot\s*\)",
            r"\bsgot\s*\(\s*ast\s*\)",
            r"\baspartate\s+(?:amino)?transferase\b",
            r"\bs\.?g\.?o\.?t\.?\b",
            r"\bast\b(?!\s*/)",
        ),
    ),
    BiomarkerSpec(
        key="ggt",
        label="Gamma GT (GGT)",
        panel="liver",
        standard_unit="U/L",
        reference_range_text="8 – 55 U/L",
        plausible_min=2.0,
        plausible_max=2000.0,
        normal_low=None,
        normal_high=55.0,
        borderline_high=95.0,
        critical_high=180.0,
        critical_low=None,
        patterns=(
            r"\bgamma[\s\-]*glutamyl[\s\-]*(?:transferase|transpeptidase)?\b",
            r"\bgamma[\s\-]*g\.?t\.?\b",
            r"\bg\.?g\.?t\.?p?\.?\b",
        ),
    ),
    BiomarkerSpec(
        key="creatinine",
        label="Serum Creatinine",
        panel="kidney",
        standard_unit="mg/dL",
        reference_range_text="0.6 – 1.2 mg/dL",
        plausible_min=0.2,
        plausible_max=15.0,
        normal_low=0.5,
        normal_high=1.2,
        borderline_high=1.5,
        critical_high=3.0,
        critical_low=None,
        patterns=(
            r"\bserum\s+creatinine\b",
            r"\bs\.?\s*creatinine\b",
            r"\bcreatinine\b(?!\s+clearance|\s+ratio|\s+urine)",
        ),
        alt_units=((r"(?:umol|µmol|μmol)\s*/\s*l", "div:88.4", "µmol/L"),),
    ),
    BiomarkerSpec(
        key="urea",
        label="Blood Urea",
        panel="kidney",
        standard_unit="mg/dL",
        reference_range_text="15 – 45 mg/dL",
        plausible_min=5.0,
        plausible_max=280.0,
        normal_low=10.0,
        normal_high=45.0,
        borderline_high=60.0,
        critical_high=100.0,
        critical_low=None,
        patterns=(
            r"\bblood\s+urea\b(?!\s+nitrogen)",
            r"\bserum\s+urea\b",
            r"\burea\b(?!\s+nitrogen)",
        ),
        alt_units=((r"mmol\s*/\s*l", "mul:6.006", "mmol/L"),),
    ),
)

SPEC_BY_KEY: Dict[str, BiomarkerSpec] = {spec.key: spec for spec in BIOMARKER_SPECS}

# Matches numeric results while ignoring trailing range dashes when extracting first value
_NUMBER_RE = re.compile(r"(?<![A-Za-z0-9\.])(\d{1,4}(?:[\.,]\d{1,2})?)(?![A-Za-z0-9\.])")
_RANGE_PAIR_RE = re.compile(r"\b\d+(?:\.\d+)?\s*(?:-|–|to)\s*\d+(?:\.\d+)?\b", re.IGNORECASE)


def classify_biomarker_status(spec: BiomarkerSpec, value: float) -> str:
    """Return 'normal' | 'borderline' | 'high' | 'low' | 'critical'."""
    if spec.critical_high is not None and value >= spec.critical_high:
        return "critical"
    if spec.critical_low is not None and value <= spec.critical_low:
        return "critical"
    if spec.key == "hdl":
        if value < 40.0:
            return "low"
        if value < 50.0:
            return "borderline"
        return "normal"
    if spec.normal_low is not None and value < spec.normal_low:
        return "low"
    if spec.borderline_high is not None and value > spec.borderline_high:
        return "high"
    if spec.normal_high is not None and value > spec.normal_high:
        return "borderline"
    return "normal"


def _apply_unit_conversion(value: float, tail_text: str, spec: BiomarkerSpec) -> Tuple[float, Optional[str]]:
    """Convert SI units to standard clinical units when detected in the text tail."""
    lower_tail = tail_text.lower()
    for unit_pattern, conv_rule, src_label in spec.alt_units:
        if re.search(unit_pattern, lower_tail):
            if conv_rule.startswith("mul:"):
                factor = float(conv_rule.split(":")[1])
                converted = round(value * factor, 1)
                return converted, src_label
            if conv_rule.startswith("div:"):
                divisor = float(conv_rule.split(":")[1])
                converted = round(value / divisor, 2)
                return converted, src_label
            if conv_rule == "ifcc_hba1c":
                converted = round((value / 10.929) + 2.15, 1)
                return converted, src_label

    # Heuristic fallback for clearly SI creatinine (e.g., 105 µmol/L without legible µ symbol)
    if spec.key == "creatinine" and 35.0 <= value <= 1200.0 and "mg" not in lower_tail:
        if re.search(r"(mol|umol|μmol|µmol)", lower_tail):
            return round(value / 88.4, 2), "µmol/L"

    return value, None


def _extract_value_from_tail(tail: str, spec: BiomarkerSpec) -> Optional[Tuple[float, float, Optional[str]]]:
    """
    Given text appearing AFTER a matched biomarker label on the same line,
    find the patient result number (skipping reference ranges when possible),
    apply unit conversion if needed, and verify plausible bounds.
    Returns (standard_value, original_value, converted_from_unit).
    """
    # Strip comparator hints like "(Ref: 70-100)" or "Normal < 100" from the right if a value precedes them
    cleaned_tail = tail.strip()
    if not cleaned_tail:
        return None

    # Find spans of reference range pairs (e.g., "70 - 110" or "0.6-1.2") so we prefer standalone numbers
    range_spans = [m.span() for m in _RANGE_PAIR_RE.finditer(cleaned_tail)]

    def _in_range_span(start: int, end: int) -> bool:
        return any(r_start <= start and end <= r_end for r_start, r_end in range_spans)

    candidates = list(_NUMBER_RE.finditer(cleaned_tail))
    if not candidates:
        return None

    # Prioritize standalone numbers outside reference-range intervals
    ordered = [m for m in candidates if not _in_range_span(m.start(), m.end())]
    if not ordered:
        ordered = candidates

    for m in ordered:
        raw_str = m.group(1).replace(",", ".")
        try:
            orig_val = float(raw_str)
        except ValueError:
            continue

        # Examine a short window after the number for unit hints
        unit_window = cleaned_tail[m.end() : m.end() + 26]
        std_val, converted_from = _apply_unit_conversion(orig_val, unit_window, spec)

        # Also check full tail if unit was printed before the number or further right
        if converted_from is None:
            std_val, converted_from = _apply_unit_conversion(orig_val, cleaned_tail, spec)

        if spec.plausible_min <= std_val <= spec.plausible_max:
            rounded_std = round(std_val, 2 if spec.key == "creatinine" else 1)
            return rounded_std, orig_val, converted_from

    return None


def extract_demographics_from_lines(lines: List[OcrLine]) -> Dict[str, Any]:
    """
    Extract patient Age and Sex from Sri Lankan & international lab report headers,
    e.g. 'Age / Sex: 72 Yrs / Male', 'Age: 66Y  Gender: Female', 'Sex: F', 'Age/Gender: 68/M'.
    """
    extracted_age: Optional[int] = None
    extracted_sex: Optional[str] = None

    combined_patterns_age_sex = (
        re.compile(
            r"\bage\s*[/&,\-\s]*\s*(?:sex|gender)\s*[:=\-]?\s*(\d{2,3})\s*(?:yrs?|years?|y)?\s*[/,\-\s]+\s*(male|female|m|f)\b",
            re.IGNORECASE,
        ),
        re.compile(
            r"\b(?:sex|gender)\s*[/&,\-\s]*\s*age\s*[:=\-]?\s*(male|female|m|f)\s*[/,\-\s]+\s*(\d{2,3})\s*(?:yrs?|years?|y)?\b",
            re.IGNORECASE,
        ),
    )
    age_only_re = re.compile(
        r"\bage\s*[:=\-]?\s*(\d{2,3})\s*(?:yrs?|years?|y\b)?",
        re.IGNORECASE,
    )
    sex_only_re = re.compile(
        r"\b(?:sex|gender)\s*[:=\-]?\s*(male|female|m|f)\b",
        re.IGNORECASE,
    )
    slash_sex_re = re.compile(r"/\s*(male|female)\b", re.IGNORECASE)

    def _norm_sex(raw: str) -> Optional[str]:
        s = raw.strip().lower()
        if s in ("m", "male"):
            return "male"
        if s in ("f", "female"):
            return "female"
        return None

    for line in lines[:20]:
        text = line.text.strip()
        if not text:
            continue

        # 1. Combined Age / Sex patterns first
        m1 = combined_patterns_age_sex[0].search(text)
        if m1:
            age_cand = int(m1.group(1))
            if 18 <= age_cand <= 120 and extracted_age is None:
                extracted_age = age_cand
            sex_cand = _norm_sex(m1.group(2))
            if sex_cand and extracted_sex is None:
                extracted_sex = sex_cand

        m2 = combined_patterns_age_sex[1].search(text)
        if m2:
            sex_cand = _norm_sex(m2.group(1))
            if sex_cand and extracted_sex is None:
                extracted_sex = sex_cand
            age_cand = int(m2.group(2))
            if 18 <= age_cand <= 120 and extracted_age is None:
                extracted_age = age_cand

        # 2. Separate Age or Sex fields
        if extracted_age is None:
            ma = age_only_re.search(text)
            if ma:
                age_cand = int(ma.group(1))
                if 18 <= age_cand <= 120:
                    extracted_age = age_cand

        if extracted_sex is None:
            ms = sex_only_re.search(text) or slash_sex_re.search(text)
            if ms:
                extracted_sex = _norm_sex(ms.group(1))

        if extracted_age is not None and extracted_sex is not None:
            break

    return {
        "extracted_age": extracted_age,
        "extracted_sex": extracted_sex,
    }


def parse_biomarkers_from_lines(lines: List[OcrLine]) -> Dict[str, Any]:
    """
    Parse structured clinical biomarkers from OCR lines.
    Supports same-line tabular values as well as value-on-next-line mobile scan layouts.
    """
    extracted: Dict[str, Dict[str, Any]] = {}
    warnings: List[str] = []

    for idx, line in enumerate(lines):
        text = line.text.strip()
        if not text:
            continue

        for spec in BIOMARKER_SPECS:
            if spec.key in extracted:
                continue

            matched_pattern = None
            match_obj = None
            for pat in spec.patterns:
                m = re.search(pat, text, flags=re.IGNORECASE)
                if m:
                    matched_pattern = pat
                    match_obj = m
                    break

            if not match_obj or not matched_pattern:
                continue

            # Guard: skip "Total / HDL Ratio" or "LDL / HDL Ratio" lines from polluting HDL/LDL/Total
            if spec.key in ("total_cholesterol", "hdl", "ldl") and re.search(
                r"\bratio\b|\bnon[\-\s]*hdl\b|\bvldl\b", text, flags=re.IGNORECASE
            ):
                # Allow non-HDL only if explicitly matching nothing else; never confuse VLDL with LDL
                if spec.key == "ldl" and re.search(r"\bvldl\b", text, flags=re.IGNORECASE):
                    continue
                if re.search(r"\bratio\b|\bnon[\-\s]*hdl\b", text, flags=re.IGNORECASE):
                    continue

            tail = text[match_obj.end() :]
            parsed = _extract_value_from_tail(tail, spec)
            matched_line_text = text

            # Fallback: if label is on this line and numeric value dropped to the immediately following line
            if parsed is None and idx + 1 < len(lines):
                next_text = lines[idx + 1].text.strip()
                # Only peek next line if it starts with a number or short numeric result
                if re.match(r"^[=:\s]*\d", next_text):
                    parsed = _extract_value_from_tail(next_text, spec)
                    if parsed is not None:
                        matched_line_text = f"{text} | {next_text}"

            if parsed is None:
                continue

            std_val, orig_val, converted_from = parsed
            status = classify_biomarker_status(spec, std_val)

            if converted_from:
                warnings.append(
                    f"{spec.label} converted from {orig_val} {converted_from} to {std_val} {spec.standard_unit}."
                )

            extracted[spec.key] = {
                "key": spec.key,
                "label": spec.label,
                "panel": spec.panel,
                "value": std_val,
                "unit": spec.standard_unit,
                "original_value": orig_val,
                "original_unit": converted_from or spec.standard_unit,
                "converted": converted_from is not None,
                "confidence": round(float(line.confidence), 3),
                "matched_line": matched_line_text,
                "status": status,
                "reference_range": spec.reference_range_text,
            }

    if not extracted:
        warnings.append(
            "No standard lab biomarkers (Glucose, HbA1c, Lipid, Liver, or Kidney values) "
            "could be matched automatically. You can enter or adjust values manually below."
        )

    # Order results cleanly according to BIOMARKER_SPECS order
    ordered_items = [extracted[s.key] for s in BIOMARKER_SPECS if s.key in extracted]
    flat_values = {item["key"]: item["value"] for item in ordered_items}
    demographics = extract_demographics_from_lines(lines)

    return {
        "biomarkers": flat_values,
        "items": ordered_items,
        "detected_count": len(ordered_items),
        "panels_detected": sorted({item["panel"] for item in ordered_items}),
        "extracted_age": demographics["extracted_age"],
        "extracted_sex": demographics["extracted_sex"],
        "warnings": warnings,
    }


def parse_biomarkers_from_raw_text(raw_text: str) -> Dict[str, Any]:
    """Convenience helper for parsing plain text or sample reports."""
    lines = [
        OcrLine(text=ln.strip(), confidence=0.98)
        for ln in (raw_text or "").splitlines()
        if ln.strip()
    ]
    return parse_biomarkers_from_lines(lines)
