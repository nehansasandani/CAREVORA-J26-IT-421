"""FastAPI router exposing isolated `/api/ml/behaviour/*` endpoints."""

import logging
import os
import shutil
import tempfile
from pathlib import Path
from typing import Optional

from fastapi import APIRouter, File, Form, Header, HTTPException, UploadFile

from .behaviour_analyzer import get_behaviour_analyzer
from .behaviour_models import BehaviourHistoryResponse
from .config import (
    DEFAULT_SAMPLE_FPS,
    MAX_FRAME_BYTES,
    MAX_VIDEO_BYTES,
    MODULE_DIR,
)
from .video_processor import VideoValidationError, validate_video_metadata

logger = logging.getLogger("carevora.behaviour_router")

router = APIRouter(prefix="/api/ml/behaviour", tags=["AI Behaviour Analysis"])

ALLOWED_ROLES = {"caregiver", "doctor"}


def _require_authorized_role(
    x_user_role: Optional[str],
) -> str:
    role = (x_user_role or "").strip().lower()
    if role not in ALLOWED_ROLES:
        raise HTTPException(
            status_code=403,
            detail=(
                "Access restricted: only authenticated Caregiver and Doctor accounts "
                "may run or view resident AI Behaviour Analysis."
            ),
        )
    return role


def _parse_bool(raw: str) -> bool:
    return raw.strip().lower() in {"1", "true", "yes", "y"}


def _require_consent(consent_granted: str) -> None:
    if not _parse_bool(consent_granted):
        raise HTTPException(
            status_code=400,
            detail="Informed consent confirmation is required before camera or video behaviour analysis.",
        )


@router.post("/analyze-frame")
async def analyze_live_behaviour_frame(
    resident_id: int = Form(...),
    session_id: str = Form(...),
    frame_timestamp: float = Form(0.0),
    finalize: str = Form("false"),
    consent_granted: str = Form("false"),
    file: UploadFile = File(...),
    x_user_role: Optional[str] = Header(default=None, alias="X-User-Role"),
):
    _require_authorized_role(x_user_role)
    _require_consent(consent_granted)

    if resident_id <= 0:
        raise HTTPException(status_code=400, detail="Valid resident_id is required.")

    raw_bytes = await file.read()
    if len(raw_bytes) > MAX_FRAME_BYTES:
        raise HTTPException(status_code=413, detail="Live frame payload exceeds 10 MB limit.")

    analyzer = get_behaviour_analyzer()
    try:
        report = analyzer.analyze_live_frame(
            resident_id=resident_id,
            session_id=session_id.strip() or "default_session",
            image_bytes=raw_bytes,
            frame_timestamp_sec=float(frame_timestamp),
            finalize=_parse_bool(finalize),
        )
    except VideoValidationError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    finally:
        del raw_bytes

    return {"success": True, "report": report.model_dump()}


@router.post("/analyze-video")
async def analyze_uploaded_behaviour_video(
    resident_id: int = Form(...),
    sample_fps: float = Form(DEFAULT_SAMPLE_FPS),
    consent_granted: str = Form("false"),
    retain_raw_video: str = Form("false"),
    file: UploadFile = File(...),
    x_user_role: Optional[str] = Header(default=None, alias="X-User-Role"),
):
    _require_authorized_role(x_user_role)
    _require_consent(consent_granted)

    if resident_id <= 0:
        raise HTTPException(status_code=400, detail="Valid resident_id is required.")

    filename = file.filename or "upload.mp4"
    ext = Path(filename).suffix.lower() or ".mp4"
    keep_raw = _parse_bool(retain_raw_video)

    # Stream upload to temp file while enforcing exact byte cap before running OpenCV
    tmp_fd, tmp_path_str = tempfile.mkstemp(prefix="carevora_vid_", suffix=ext)
    tmp_path = Path(tmp_path_str)
    total_bytes = 0

    try:
        with os.fdopen(tmp_fd, "wb") as out_f:
            while True:
                chunk = await file.read(1024 * 1024)
                if not chunk:
                    break
                total_bytes += len(chunk)
                if total_bytes > MAX_VIDEO_BYTES:
                    raise VideoValidationError(
                        f"Uploaded video exceeds maximum limit of {MAX_VIDEO_BYTES // (1024 * 1024)} MB."
                    )
                out_f.write(chunk)

        validate_video_metadata(filename=filename, byte_size=total_bytes)

        analyzer = get_behaviour_analyzer()
        report = analyzer.analyze_video_file(
            resident_id=resident_id,
            video_path=tmp_path,
            sample_fps=float(sample_fps),
            retain_raw_video=keep_raw,
        )

        if keep_raw:
            retained_dir = MODULE_DIR / "retained_clips"
            retained_dir.mkdir(parents=True, exist_ok=True)
            target = retained_dir / f"{report.analysis_id}{ext}"
            shutil.move(str(tmp_path), str(target))

        return {"success": True, "report": report.model_dump()}

    except VideoValidationError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    finally:
        # Guarantee raw temporary video is deleted unless retention was explicitly requested & moved
        if tmp_path.exists():
            try:
                tmp_path.unlink()
            except OSError as exc:
                logger.warning("Failed to clean up temporary video file %s: %s", tmp_path.name, exc)


@router.get("/analysis/{analysis_id}")
def get_behaviour_analysis(
    analysis_id: str,
    x_user_role: Optional[str] = Header(default=None, alias="X-User-Role"),
):
    _require_authorized_role(x_user_role)
    report = get_behaviour_analyzer().repository.get_analysis_by_id(analysis_id)
    if report is None:
        raise HTTPException(status_code=404, detail="Behaviour analysis report not found.")
    return {"success": True, "report": report.model_dump()}


@router.get("/resident/{resident_id}/history", response_model=BehaviourHistoryResponse)
def get_resident_behaviour_history(
    resident_id: int,
    x_user_role: Optional[str] = Header(default=None, alias="X-User-Role"),
):
    _require_authorized_role(x_user_role)
    state, b_count, reports = get_behaviour_analyzer().repository.get_resident_history(resident_id)
    return BehaviourHistoryResponse(
        success=True,
        resident_id=resident_id,
        baseline_status=state,
        baseline_observations_count=b_count,
        analyses=reports,
    )


@router.delete("/analysis/{analysis_id}")
def delete_behaviour_analysis(
    analysis_id: str,
    x_user_role: Optional[str] = Header(default=None, alias="X-User-Role"),
):
    _require_authorized_role(x_user_role)
    deleted = get_behaviour_analyzer().repository.delete_analysis(analysis_id)
    if not deleted:
        raise HTTPException(status_code=404, detail="Behaviour analysis report not found.")
    return {"success": True, "deleted": True, "analysis_id": analysis_id}
