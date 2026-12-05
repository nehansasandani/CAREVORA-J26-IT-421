"""Independent MediaPipe Hand Landmarker wrapper for Carevora Behaviour Analyzer."""

import os
import threading
from pathlib import Path
from typing import List, Optional, Tuple

import numpy as np

from .config import MODEL_ASSET_DIR, MODULE_DIR

os.environ.setdefault("KERAS_HOME", str(MODULE_DIR / ".keras_cache"))

_HAND_LOCK = threading.Lock()
_hand_landmarker = None
_hand_load_error: Optional[str] = None


def _get_hand_landmarker():
    global _hand_landmarker, _hand_load_error
    if _hand_landmarker is not None:
        return _hand_landmarker, None

    with _HAND_LOCK:
        if _hand_landmarker is not None:
            return _hand_landmarker, None
        try:
            import mediapipe as mp
            from mediapipe.tasks import python as mp_python
            from mediapipe.tasks.python import vision as mp_vision

            model_path = Path(
                os.environ.get(
                    "CAREVORA_HAND_TASK_PATH",
                    str(MODEL_ASSET_DIR / "hand_landmarker.task"),
                )
            )
            if not model_path.exists():
                _hand_load_error = f"Hand model bundle missing at {model_path}"
                return None, _hand_load_error

            options = mp_vision.HandLandmarkerOptions(
                base_options=mp_python.BaseOptions(model_asset_path=str(model_path)),
                running_mode=mp_vision.RunningMode.IMAGE,
                num_hands=2,
                min_hand_detection_confidence=0.40,
                min_hand_presence_confidence=0.40,
                min_tracking_confidence=0.40,
            )
            _hand_landmarker = mp_vision.HandLandmarker.create_from_options(options)
            _hand_load_error = None
            return _hand_landmarker, None
        except Exception as exc:
            _hand_load_error = f"Unable to initialize MediaPipe HandLandmarker: {exc}"
            return None, _hand_load_error


def extract_hand_landmarks(
    rgb_frame: np.ndarray,
) -> Tuple[
    Optional[List[Tuple[float, float, float]]],
    Optional[List[Tuple[float, float, float]]],
    Optional[str],
]:
    """
    Runs MediaPipe HandLandmarker on an RGB uint8 numpy image.
    Returns (left_hand_points, right_hand_points, error_message).
    """
    detector, err = _get_hand_landmarker()
    if detector is None:
        return None, None, err

    try:
        import mediapipe as mp

        mp_image = mp.Image(image_format=mp.ImageFormat.SRGB, data=np.ascontiguousarray(rgb_frame))
        with _HAND_LOCK:
            result = detector.detect(mp_image)

        if not result.hand_landmarks:
            return None, None, None

        left_pts = None
        right_pts = None
        handedness_list = getattr(result, "handedness", []) or []

        for idx, hand_lms in enumerate(result.hand_landmarks):
            pts = [(float(p.x), float(p.y), float(p.z)) for p in hand_lms]
            label = "Left"
            if idx < len(handedness_list) and handedness_list[idx]:
                cat_name = getattr(handedness_list[idx][0], "category_name", None)
                if cat_name:
                    label = cat_name
            if label.lower() == "left" and left_pts is None:
                left_pts = pts
            elif right_pts is None:
                right_pts = pts
            elif left_pts is None:
                left_pts = pts

        return left_pts, right_pts, None
    except Exception as exc:
        return None, None, f"Hand landmark extraction error: {exc}"
