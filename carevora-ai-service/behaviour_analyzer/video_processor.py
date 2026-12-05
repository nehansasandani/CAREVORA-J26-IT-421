"""OpenCV video & image decoding + temporary file lifecycle utilities."""

from pathlib import Path
from typing import List, Tuple

import cv2
import numpy as np

from .config import (
    ALLOWED_VIDEO_EXTENSIONS,
    DEFAULT_SAMPLE_FPS,
    MAX_EXTRACTED_FRAMES,
    MAX_VIDEO_BYTES,
    MAX_VIDEO_DURATION_SEC,
    MIN_VIDEO_DURATION_SEC,
)


class VideoValidationError(ValueError):
    """Raised when uploaded video fails format, size, duration, or decoding checks."""


def decode_image_bytes_to_rgb(image_bytes: bytes) -> np.ndarray:
    if not image_bytes:
        raise VideoValidationError("Empty image frame received.")
    arr = np.frombuffer(image_bytes, dtype=np.uint8)
    bgr = cv2.imdecode(arr, cv2.IMREAD_COLOR)
    if bgr is None or bgr.size == 0:
        raise VideoValidationError("Unable to decode image bytes (unsupported or corrupted frame).")
    return cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB)


def validate_video_metadata(filename: str, byte_size: int) -> None:
    ext = Path(filename or "").suffix.lower()
    if ext not in ALLOWED_VIDEO_EXTENSIONS:
        raise VideoValidationError(
            f"Unsupported video extension '{ext or 'none'}'. Allowed: {sorted(ALLOWED_VIDEO_EXTENSIONS)}."
        )
    if byte_size <= 0:
        raise VideoValidationError("Uploaded video file is empty.")
    if byte_size > MAX_VIDEO_BYTES:
        raise VideoValidationError(
            f"Video size ({byte_size / (1024 * 1024):.1f} MB) exceeds maximum limit "
            f"of {MAX_VIDEO_BYTES / (1024 * 1024):.0f} MB."
        )


def sample_video_frames_rgb(
    video_path: Path,
    sample_fps: float = DEFAULT_SAMPLE_FPS,
    max_frames: int = MAX_EXTRACTED_FRAMES,
) -> Tuple[List[Tuple[float, np.ndarray]], float]:
    """
    Opens a video file using OpenCV, validates frame count/duration, and extracts
    time-stamped RGB frames at `sample_fps`.
    Returns (list of (timestamp_sec, rgb_frame), effective_sample_fps).
    """
    cap = cv2.VideoCapture(str(video_path))
    if not cap.isOpened():
        cap.release()
        raise VideoValidationError("Corrupted or unreadable video stream.")

    try:
        native_fps = float(cap.get(cv2.CAP_PROP_FPS) or 0.0)
        if native_fps <= 0.1 or native_fps > 240.0:
            native_fps = 24.0
        total_frames = int(cap.get(cv2.CAP_PROP_FRAME_COUNT) or 0)
        est_duration = (total_frames / native_fps) if total_frames > 0 else 0.0

        if total_frames > 0 and est_duration > MAX_VIDEO_DURATION_SEC:
            raise VideoValidationError(
                f"Video duration (~{est_duration:.1f}s) exceeds maximum allowed limit of "
                f"{MAX_VIDEO_DURATION_SEC:.0f}s."
            )

        clamped_fps = max(0.5, min(6.0, float(sample_fps)))
        step = max(1, int(round(native_fps / clamped_fps)))
        effective_fps = native_fps / step

        samples: List[Tuple[float, np.ndarray]] = []
        frame_idx = 0
        last_read_ts = 0.0

        while len(samples) < max_frames:
            ok, bgr = cap.read()
            if not ok:
                break
            ts_sec = frame_idx / native_fps
            last_read_ts = ts_sec
            if ts_sec > MAX_VIDEO_DURATION_SEC:
                raise VideoValidationError(
                    f"Video exceeds maximum allowed duration of {MAX_VIDEO_DURATION_SEC:.0f}s."
                )
            if frame_idx % step == 0 and bgr is not None and bgr.size > 0:
                # Downscale very large frames to cap memory/CPU safely
                h, w = bgr.shape[:2]
                if max(h, w) > 960:
                    scale = 960.0 / max(h, w)
                    bgr = cv2.resize(bgr, (int(w * scale), int(h * scale)))
                rgb = cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB)
                samples.append((round(ts_sec, 3), rgb))
            frame_idx += 1

        if frame_idx == 0 or len(samples) < 2:
            raise VideoValidationError(
                "Video contains insufficient readable frames for temporal behaviour analysis."
            )
        actual_duration = max(last_read_ts, samples[-1][0] - samples[0][0])
        if actual_duration < MIN_VIDEO_DURATION_SEC:
            raise VideoValidationError(
                f"Video duration ({actual_duration:.1f}s) is below minimum required duration "
                f"of {MIN_VIDEO_DURATION_SEC:.1f}s."
            )
        return samples, round(effective_fps, 2)
    finally:
        cap.release()
