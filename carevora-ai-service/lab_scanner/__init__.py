"""
Independent Lab Report Scanner AI module (OCR + Biomarker Parser + Hybrid Clinical/ML Risk Engine).
Completely decoupled from the existing metabolic risk module.
"""

from .router import lab_scanner_router

__all__ = ["lab_scanner_router"]
