"""Independent MediaPipe Pose Landmarker wrapper for Carevora Behaviour Analyzer."""

import os
import threading
from pathlib import Path
from typing import Dict, Optional, Tuple

import numpy as np

from .config import MODEL_ASSET_DIR, MODULE_DIR

# Avoid sandbox PermissionError if TensorFlow doc utilities read ~/.keras inside mediapipe import
os.environ.setdefault("KERAS_HOME", str(MODULE_DIR / ".keras_cache"))

_POSE_LOCK = threading.Lock()
_pose_landmarker = None
_pose_load_error: Optional[str] = None


def _get_pose_landmarker():
    global _pose_landmarker, _pose_load_error
    if _pose_landmarker is not None:
        return _pose_landmarker, None

    with _POSE_LOCK:
        if _pose_landmarker is not None:
            return _pose_landmarker, None
        try:
            import mediapipe as mp
            from mediapipe.tasks import python as mp_python
            from mediapipe.tasks.python import vision as mp_vision

            model_path = Path(
                os.environ.get(
                    "CAREVORA_POSE_TASK_PATH",
                    str(MODEL_ASSET_DIR / "pose_landmarker_lite.task"),
                )
            )
            if not model_path.exists():
                _pose_load_error = f"Pose model bundle missing at {model_path}"
                return None, _pose_load_error

            options = mp_vision.PoseLandmarkerOptions(
                base_options=mp_python.BaseOptions(model_asset_path=str(model_path)),
                running_mode=mp_vision.RunningMode.IMAGE,
                num_poses=1,
                min_pose_detection_confidence=0.45,
                min_pose_presence_confidence=0.45,
                min_tracking_confidence=0.45,
            )
            _pose_landmarker = mp_vision.PoseLandmarker.create_from_options(options)
            _pose_load_error = None
            return _pose_landmarker, None
        except Exception as exc:
            _pose_load_error = f"Unable to initialize MediaPipe PoseLandmarker: {exc}"
            return None, _pose_load_error


def extract_pose_landmarks(
    rgb_frame: np.ndarray,
) -> Tuple[Optional[Dict[int, Tuple[float, float, float, float]]], float, Optional[str]]:
    """
    Runs MediaPipe PoseLandmarker on an RGB uint8 numpy image.
    Returns (landmarks_dict, avg_visibility, error_message).
    """
    detector, err = _get_pose_landmarker()
    if detector is None:
        return None, 0.0, err

    try:
        import mediapipe as mp

        mp_image = mp.Image(image_format=mp.ImageFormat.SRGB, data=np.ascontiguousarray(rgb_frame))
        with _POSE_LOCK:
            result = detector.detect(mp_image)

        if not result.pose_landmarks:
            return None, 0.0, None

        person = result.pose_landmarks[0]
        lm_map: Dict[int, Tuple[float, float, float, float]] = {}
        vis_vals = []
        for idx, lm in enumerate(person):
            vis = float(getattr(lm, "visibility", 1.0) or 0.0)
            lm_map[idx] = (float(lm.x), float(lm.y), float(lm.z), vis)
            if idx in (0, 2, 5, 11, 12, 13, 14, 15, 16, 23, 24):
                vis_vals.append(vis)

        avg_vis = (sum(vis_vals) / len(vis_vals)) if vis_vals else 0.0
        return lm_map, round(avg_vis, 3), None
    except Exception as exc:
        return None, 0.0, f"Pose landmark extraction error: {exc}"
