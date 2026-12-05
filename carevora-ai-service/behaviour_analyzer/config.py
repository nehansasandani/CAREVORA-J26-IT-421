"""Configuration and thresholds for Carevora Behaviour Analyzer (geometric & temporal)."""

from pathlib import Path

MODULE_DIR = Path(__file__).resolve().parent
MODEL_ASSET_DIR = MODULE_DIR / "models"

# Allowed video formats & strict operational limits
ALLOWED_VIDEO_EXTENSIONS = {".mp4", ".mov", ".m4v", ".webm"}
ALLOWED_IMAGE_EXTENSIONS = {".jpg", ".jpeg", ".png", ".webp"}
MAX_VIDEO_BYTES = 80 * 1024 * 1024  # 80 MB upload limit
MAX_FRAME_BYTES = 10 * 1024 * 1024  # 10 MB per live frame
MIN_VIDEO_DURATION_SEC = 1.5
MAX_VIDEO_DURATION_SEC = 180.0
DEFAULT_SAMPLE_FPS = 2.0
MAX_EXTRACTED_FRAMES = 120

# Live camera temporal sliding window (raw frames discarded immediately after landmark extraction)
LIVE_BUFFER_MAX_FRAMES = 45
LIVE_MIN_FRAMES_FOR_TEMPORAL = 3
LIVE_MIN_DURATION_FOR_PERSISTENT_SEC = 8.0

# Baseline & reliability thresholds
MIN_BASELINE_SESSIONS = 3
MIN_VALID_LANDMARK_RATIO = 0.45
MIN_AVG_VISIBILITY = 0.45

# Geometric & temporal thresholds (honest heuristic thresholds, NOT ML diagnoses)
HEAD_DOWN_PITCH_RATIO_THRESHOLD = 0.24   # nose Y dropping below eye-midpoint relative to shoulder span
HEAD_DOWN_SEVERE_RATIO = 0.42
HEAD_ORIENTATION_DELTA_THRESHOLD = 0.12  # yaw/pitch shift std across frames
TRUNK_SLUMP_RATIO_THRESHOLD = 0.72       # shortened vertical shoulder-to-hip ratio vs upright norm
PROLONGED_SITTING_STILLNESS_SEC = 10.0   # continuous low-motion seated window in recording

# Normalized coordinate frame-to-frame motion thresholds (per second)
BODY_MOVEMENT_LOW_VELOCITY = 0.012
BODY_MOVEMENT_NORMAL_VELOCITY = 0.035
STILLNESS_FRAME_VELOCITY_MAX = 0.008

HAND_MOVEMENT_LOW_RATE = 0.018
HAND_MOVEMENT_ACTIVE_RATE = 0.045
REPETITIVE_HAND_OSC_HZ_MIN = 0.6
REPETITIVE_HAND_PEAK_MIN = 3
