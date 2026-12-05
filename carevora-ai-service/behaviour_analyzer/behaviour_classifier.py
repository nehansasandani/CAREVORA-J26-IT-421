"""Resident-specific baseline comparison & non-diagnostic indicator generator."""

import json
import math
import os
import tempfile
import threading
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

from .behaviour_metrics import compute_indicator_confidence
from .behaviour_models import (
    BaselineState,
    BehaviourAnalysisReport,
    BehaviourIndicatorDto,
    ContextualQualityMetadata,
    LandmarkOverlaySummary,
)
from .config import (
    BODY_MOVEMENT_LOW_VELOCITY,
    HAND_MOVEMENT_LOW_RATE,
    HEAD_DOWN_PITCH_RATIO_THRESHOLD,
    HEAD_ORIENTATION_DELTA_THRESHOLD,
    LIVE_MIN_DURATION_FOR_PERSISTENT_SEC,
    MIN_BASELINE_SESSIONS,
    MODULE_DIR,
    PROLONGED_SITTING_STILLNESS_SEC,
    REPETITIVE_HAND_OSC_HZ_MIN,
    REPETITIVE_HAND_PEAK_MIN,
    TRUNK_SLUMP_RATIO_THRESHOLD,
)

_STORE_LOCK = threading.Lock()
DEFAULT_HISTORY_STORE = MODULE_DIR / "behaviour_history_store.json"

COMMON_LIMITATION = (
    "Observational geometric signal from 2D webcam/video landmarks only—sensitive to camera angle, "
    "lighting, seating distance, and clothing occlusion. Not a medical diagnosis."
)


class BehaviourHistoryRepository:
    """Thread-safe JSON persistence isolated from existing Carevora databases & endpoints."""

    def __init__(self, store_path: Optional[Path] = None):
        self.store_path = store_path or Path(
            os.environ.get("CAREVORA_BEHAVIOUR_STORE", str(DEFAULT_HISTORY_STORE))
        )

    def _load_all(self) -> Dict[str, Any]:
        if not self.store_path.exists():
            return {"analyses": [], "baselines": {}}
        try:
            with open(self.store_path, "r", encoding="utf-8") as f:
                data = json.load(f)
                if isinstance(data, dict):
                    data.setdefault("analyses", [])
                    data.setdefault("baselines", {})
                    return data
        except (OSError, json.JSONDecodeError):
            pass
        return {"analyses": [], "baselines": {}}

    def _save_all(self, data: Dict[str, Any]) -> None:
        self.store_path.parent.mkdir(parents=True, exist_ok=True)
        fd, tmp_name = tempfile.mkstemp(
            dir=str(self.store_path.parent),
            prefix="beh_store_",
            suffix=".tmp",
        )
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as f:
                json.dump(data, f, ensure_ascii=False, indent=2)
            os.replace(tmp_name, self.store_path)
        finally:
            if os.path.exists(tmp_name):
                try:
                    os.remove(tmp_name)
                except OSError:
                    pass

    def get_resident_baseline(self, resident_id: int) -> Tuple[int, Dict[str, List[float]]]:
        with _STORE_LOCK:
            data = self._load_all()
            entry = data["baselines"].get(str(resident_id), {})
            return int(entry.get("count", 0)), dict(entry.get("metrics", {}))

    def append_report_and_update_baseline(
        self,
        report: BehaviourAnalysisReport,
        numeric_metrics: Dict[str, float],
        update_baseline: bool,
    ) -> None:
        with _STORE_LOCK:
            data = self._load_all()
            # Store summary report cleanly (never raw images/video)
            data["analyses"].insert(0, report.model_dump())
            # Keep bounded recent store to prevent unbounded disk growth
            data["analyses"] = data["analyses"][:200]

            if update_baseline:
                rkey = str(report.resident_id)
                b_entry = data["baselines"].setdefault(rkey, {"count": 0, "metrics": {}})
                b_entry["count"] = int(b_entry.get("count", 0)) + 1
                m_map = b_entry.setdefault("metrics", {})
                for k, v in numeric_metrics.items():
                    series = m_map.setdefault(k, [])
                    series.append(float(v))
                    m_map[k] = series[-30:]  # rolling personal baseline window of 30 sessions

            self._save_all(data)

    def get_analysis_by_id(self, analysis_id: str) -> Optional[BehaviourAnalysisReport]:
        with _STORE_LOCK:
            data = self._load_all()
            for item in data.get("analyses", []):
                if item.get("analysis_id") == analysis_id:
                    return BehaviourAnalysisReport(**item)
        return None

    def get_resident_history(self, resident_id: int) -> Tuple[BaselineState, int, List[BehaviourAnalysisReport]]:
        with _STORE_LOCK:
            data = self._load_all()
            b_entry = data["baselines"].get(str(resident_id), {})
            b_count = int(b_entry.get("count", 0))
            reports = [
                BehaviourAnalysisReport(**item)
                for item in data.get("analyses", [])
                if int(item.get("resident_id", -1)) == resident_id
            ]
        state: BaselineState = (
            "BASELINE_ESTABLISHING" if b_count < MIN_BASELINE_SESSIONS else "WITHIN_BASELINE"
        )
        return state, b_count, reports

    def delete_analysis(self, analysis_id: str) -> bool:
        with _STORE_LOCK:
            data = self._load_all()
            before = len(data.get("analyses", []))
            data["analyses"] = [
                item for item in data.get("analyses", [])
                if item.get("analysis_id") != analysis_id
            ]
            if len(data["analyses"]) < before:
                self._save_all(data)
                return True
            return False


def _baseline_compare(
    value: float,
    history_vals: List[float],
    rel_tol: float = 0.28,
) -> Tuple[BaselineState, Optional[float], Optional[float]]:
    """Returns (baseline_state, personal_mean, signed_relative_delta)."""
    if len(history_vals) < MIN_BASELINE_SESSIONS:
        mean_val = (sum(history_vals) / len(history_vals)) if history_vals else None
        return "BASELINE_ESTABLISHING", (round(mean_val, 3) if mean_val is not None else None), None

    mean_val = sum(history_vals) / len(history_vals)
    denom = max(0.05, abs(mean_val))
    rel_delta = (value - mean_val) / denom
    variance = sum((x - mean_val) ** 2 for x in history_vals) / max(1, len(history_vals))
    std_val = math.sqrt(variance)
    abs_delta = abs(value - mean_val)

    if abs(rel_delta) > rel_tol and abs_delta > max(0.015, 1.4 * std_val):
        return "DEVIATION_NOTED", round(mean_val, 3), round(rel_delta, 3)
    return "WITHIN_BASELINE", round(mean_val, 3), round(rel_delta, 3)


def build_behaviour_indicators_and_report(
    analysis_id: str,
    resident_id: int,
    source_type: str,
    metrics: Dict[str, float],
    quality: ContextualQualityMetadata,
    baseline_count: int,
    baseline_series: Dict[str, List[float]],
    latest_landmarks: Optional[LandmarkOverlaySummary] = None,
) -> BehaviourAnalysisReport:
    now_iso = datetime.now(timezone.utc).isoformat()
    dur = float(metrics.get("duration_sec", 0.0))
    posture_conf = compute_indicator_confidence(quality, requires_hands=False)
    hand_conf = compute_indicator_confidence(quality, requires_hands=True)
    overall_b_state: BaselineState = (
        "BASELINE_ESTABLISHING" if baseline_count < MIN_BASELINE_SESSIONS else "WITHIN_BASELINE"
    )
    any_deviation = False
    is_short_clip = dur < LIVE_MIN_DURATION_FOR_PERSISTENT_SEC

    def _make_indicator(
        ind_id: str,
        name: str,
        category: str,
        value: float,
        unit: str,
        metric_key: str,
        heuristic_flagged: bool,
        heuristic_status: str,
        normal_expl: str,
        flagged_expl: str,
        conf: float,
        low_high_direction: str = "changed",  # 'reduced', 'increased', 'changed'
    ) -> BehaviourIndicatorDto:
        nonlocal any_deviation
        b_state, b_mean, rel_delta = _baseline_compare(value, baseline_series.get(metric_key, []))

        if not quality.quality_adequate or quality.frames_with_pose == 0:
            status = "insufficient_quality"
            expl = f"Insufficient landmark quality for reliable measurement ({quality.quality_note})."
        elif b_state == "DEVIATION_NOTED" and rel_delta is not None:
            any_deviation = True
            if rel_delta < 0 and low_high_direction in ("reduced", "changed"):
                status = "reduced" if low_high_direction == "reduced" else "changed"
            elif rel_delta > 0 and low_high_direction in ("increased", "changed"):
                status = "increased" if low_high_direction == "increased" else "changed"
            else:
                status = "changed"
            expl = (
                f"{flagged_expl} Measured {value:.3f} {unit} vs resident's prior "
                f"personal baseline {b_mean:.3f} {unit}."
            )
        elif heuristic_flagged:
            status = heuristic_status
            if b_state == "BASELINE_ESTABLISHING":
                expl = (
                    f"{flagged_expl} Currently in BASELINE_ESTABLISHING phase "
                    f"({baseline_count}/{MIN_BASELINE_SESSIONS} baseline sessions collected)."
                )
            else:
                expl = f"{flagged_expl} Within resident's usual baseline range ({b_mean})."
        else:
            status = "baseline_establishing" if b_state == "BASELINE_ESTABLISHING" else "normal"
            expl = normal_expl

        if is_short_clip and status in ("reduced", "changed", "increased"):
            expl += f" Note: Short {dur:.1f}s clip—confirm over longer observation before treating as persistent."

        return BehaviourIndicatorDto(
            indicator_id=ind_id,
            indicator_name=name,
            category=category,  # type: ignore[arg-type]
            measured_metric=round(value, 3),
            metric_unit=unit,
            baseline_value=b_mean,
            observation_duration=round(dur, 2),
            detection_confidence=conf,
            status=status,  # type: ignore[arg-type]
            baseline_state=b_state,
            timestamp=now_iso,
            explanation=expl,
            limitations=COMMON_LIMITATION,
        )

    head_drop = metrics.get("head_down_pitch_avg", 0.0)
    head_var = metrics.get("head_orientation_variability", 0.0)
    upright_idx = metrics.get("posture_upright_avg", 0.0)
    still_streak = metrics.get("max_still_streak_sec", 0.0)
    posture_var = metrics.get("posture_variability", 0.0)

    body_vel = metrics.get("body_velocity_avg", 0.0)
    still_ratio = metrics.get("stillness_ratio", 0.0)
    move_freq = metrics.get("movement_freq_per_min", 0.0)
    vel_std = metrics.get("body_velocity_std", 0.0)

    hand_freq = metrics.get("hand_gesture_freq_per_min", 0.0)
    hand_vel = metrics.get("hand_velocity_avg", 0.0)
    hand_osc = metrics.get("hand_oscillation_cycles", 0.0)
    hand_hz = metrics.get("hand_oscillation_hz", 0.0)

    indicators = [
        # --- Body Posture (4) ---
        _make_indicator(
            "posture_head_down",
            "Head-down posture",
            "body_posture",
            head_drop,
            "norm_drop_ratio",
            "head_down_pitch_avg",
            head_drop >= HEAD_DOWN_PITCH_RATIO_THRESHOLD,
            "changed",
            f"Head remained level/upright relative to shoulders (drop index {head_drop:.2f}).",
            f"Forward/downward head tilt observed (drop index {head_drop:.2f} >= {HEAD_DOWN_PITCH_RATIO_THRESHOLD}).",
            posture_conf,
            "increased",
        ),
        _make_indicator(
            "posture_head_orientation_change",
            "Changes in head orientation",
            "body_posture",
            head_var,
            "std_norm_offset",
            "head_orientation_variability",
            head_var >= HEAD_ORIENTATION_DELTA_THRESHOLD,
            "changed",
            f"Head orientation variation across frames was steady (std {head_var:.2f}).",
            f"Frequent left/right or tilt shifts in head orientation (std {head_var:.2f}).",
            posture_conf,
            "changed",
        ),
        _make_indicator(
            "posture_prolonged_sitting",
            "Unusual prolonged sitting posture",
            "body_posture",
            still_streak,
            "sec_static",
            "max_still_streak_sec",
            still_streak >= PROLONGED_SITTING_STILLNESS_SEC and dur >= PROLONGED_SITTING_STILLNESS_SEC,
            "changed",
            f"Longest continuous static seated interval was {still_streak:.1f}s within {dur:.1f}s recording.",
            f"Continuous low-shift seated stretch lasted {still_streak:.1f}s.",
            posture_conf,
            "increased",
        ),
        _make_indicator(
            "posture_usual_change",
            "Changes in normal body posture",
            "body_posture",
            upright_idx,
            "upright_index",
            "posture_upright_avg",
            upright_idx > 0 and upright_idx < TRUNK_SLUMP_RATIO_THRESHOLD,
            "changed",
            f"Seated torso uprightness index averaged {upright_idx:.2f} (variability {posture_var:.2f}).",
            f"Noticeable forward/slumped torso ratio ({upright_idx:.2f} < {TRUNK_SLUMP_RATIO_THRESHOLD}).",
            posture_conf,
            "reduced",
        ),

        # --- Body Movement (4) ---
        _make_indicator(
            "movement_reduced_body",
            "Reduced body movement",
            "body_movement",
            body_vel,
            "norm_vel_per_sec",
            "body_velocity_avg",
            body_vel < BODY_MOVEMENT_LOW_VELOCITY and dur >= 5.0,
            "reduced",
            f"Normal upper-body shift velocity measured ({body_vel:.3f} norm units/s).",
            f"Low frame-to-frame upper-body movement velocity ({body_vel:.3f} norm units/s).",
            posture_conf,
            "reduced",
        ),
        _make_indicator(
            "movement_prolonged_stillness",
            "Prolonged stillness",
            "body_movement",
            still_ratio * 100.0,
            "%_static_frames",
            "stillness_ratio",
            still_ratio >= 0.80 and dur >= LIVE_MIN_DURATION_FOR_PERSISTENT_SEC,
            "increased",
            f"Static upper-body frames accounted for {still_ratio * 100:.0f}% of recording.",
            f"High proportion of low-motion frames ({still_ratio * 100:.0f}% over {dur:.1f}s).",
            posture_conf,
            "increased",
        ),
        _make_indicator(
            "movement_frequency",
            "Movement frequency",
            "body_movement",
            move_freq,
            "shifts_per_min",
            "movement_freq_per_min",
            False,
            "normal",
            f"Observed {move_freq:.1f} distinct body posture shift bursts per minute.",
            f"Movement shift rate differed at {move_freq:.1f} shifts/min.",
            posture_conf,
            "changed",
        ),
        _make_indicator(
            "movement_pattern_change",
            "Changes in movement patterns",
            "body_movement",
            vel_std,
            "vel_variability",
            "body_velocity_std",
            False,
            "normal",
            f"Movement rhythm variability was {vel_std:.3f} across observed frames.",
            f"Movement variability shifted to {vel_std:.3f}.",
            posture_conf,
            "changed",
        ),

        # --- Hand Gestures (4) ---
        _make_indicator(
            "hand_gesture_frequency",
            "Hand movement frequency",
            "hand_gestures",
            hand_freq,
            "active_events_per_min",
            "hand_gesture_freq_per_min",
            False,
            "normal",
            f"Observed {hand_freq:.1f} active hand-gesture bursts per minute.",
            f"Hand gesture burst frequency shifted to {hand_freq:.1f}/min.",
            hand_conf,
            "changed",
        ),
        _make_indicator(
            "hand_reduced_gestures",
            "Reduced hand gestures",
            "hand_gestures",
            hand_vel,
            "norm_hand_vel",
            "hand_velocity_avg",
            hand_vel < HAND_MOVEMENT_LOW_RATE and quality.frames_with_hands > 0 and dur >= 5.0,
            "reduced",
            f"Average hand displacement velocity was {hand_vel:.3f} norm units/s.",
            f"Minimal hand animation detected ({hand_vel:.3f} norm units/s over {dur:.1f}s).",
            hand_conf,
            "reduced",
        ),
        _make_indicator(
            "hand_repetitive_movements",
            "Repetitive hand movements",
            "hand_gestures",
            hand_osc,
            "osc_cycles",
            "hand_oscillation_cycles",
            hand_osc >= REPETITIVE_HAND_PEAK_MIN and hand_hz >= REPETITIVE_HAND_OSC_HZ_MIN,
            "increased",
            f"Measured {int(hand_osc)} directional hand oscillation cycles ({hand_hz:.2f} Hz).",
            f"Repeated rhythmic wrist/hand oscillations observed ({int(hand_osc)} cycles at {hand_hz:.2f} Hz).",
            hand_conf,
            "increased",
        ),
        _make_indicator(
            "hand_usual_pattern_change",
            "Changes in usual hand movement patterns",
            "hand_gestures",
            hand_vel,
            "norm_hand_vel",
            "hand_velocity_avg",
            False,
            "normal",
            f"Hand movement intensity ({hand_vel:.3f}) aligns with available tracking data.",
            f"Hand movement pattern shifted ({hand_vel:.3f} vs baseline).",
            hand_conf,
            "changed",
        ),
    ]

    if any_deviation and overall_b_state != "BASELINE_ESTABLISHING":
        overall_b_state = "DEVIATION_NOTED"

    report_status = (
        "insufficient_data"
        if quality.frames_with_pose == 0
        else ("completed" if quality.quality_adequate else "partial_quality")
    )

    return BehaviourAnalysisReport(
        analysis_id=analysis_id,
        resident_id=resident_id,
        source_type=source_type,  # type: ignore[arg-type]
        status=report_status,  # type: ignore[arg-type]
        timestamp=now_iso,
        baseline_status=overall_b_state,
        baseline_observations_count=baseline_count,
        methodology_disclosure=(
            "Computed using MediaPipe Pose & Hands landmark extraction plus deterministic "
            "geometric/temporal velocity rules across multiple frames (no custom deep learning "
            "behaviour classifier trained)."
        ),
        non_diagnostic_notice=(
            "Camera AI indicators are observational movement signals only and do not diagnose "
            "Parkinson's disease, depression, dementia, or any medical condition."
        ),
        quality_context=quality,
        latest_landmarks=latest_landmarks,
        indicators=indicators,
        data_provenance={
            "camera_ai": "MediaPipe Pose + Hands geometric & temporal metrics (this analysis)",
            "facial_emotion_ai": "Separate Facial Emotion AI module (read-only reference if queried independently)",
            "social_audit": "Separate Caregiver Social Audit records (human observation)",
            "caregiver_manual": "Separate Caregiver/Doctor Manual Checklist logs",
        },
    )
