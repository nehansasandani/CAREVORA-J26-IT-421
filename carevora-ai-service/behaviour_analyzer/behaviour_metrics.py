"""Contextual quality estimation and confidence scoring from extracted metrics."""

from typing import Dict
from .behaviour_models import ContextualQualityMetadata
from .config import MIN_AVG_VISIBILITY, MIN_VALID_LANDMARK_RATIO


def build_quality_metadata(
    metrics: Dict[str, float],
    sampling_fps: float,
) -> ContextualQualityMetadata:
    frames_processed = int(metrics.get("frames_processed", 0))
    frames_with_pose = int(metrics.get("frames_with_pose", 0))
    frames_with_hands = int(metrics.get("frames_with_hands", 0))
    duration_sec = float(metrics.get("duration_sec", 0.0))
    pose_vis = float(metrics.get("pose_visibility_avg", 0.0))
    avg_sw = float(metrics.get("avg_shoulder_width", 0.0))

    pose_ratio = (frames_with_pose / frames_processed) if frames_processed > 0 else 0.0
    quality_adequate = (
        frames_processed >= 2
        and pose_ratio >= MIN_VALID_LANDMARK_RATIO
        and pose_vis >= MIN_AVG_VISIBILITY
    )

    if frames_with_pose == 0:
        angle_note = "No clear upper-body pose landmarks detected (check framing/lighting)."
    elif avg_sw >= 0.22:
        angle_note = f"Frontal/near-frontal upper-body framing (normalized shoulder span {avg_sw:.2f})."
    elif avg_sw >= 0.12:
        angle_note = f"Moderate oblique angle or distant seating (shoulder span {avg_sw:.2f})."
    else:
        angle_note = f"Side profile or distant camera framing (shoulder span {avg_sw:.2f}; pitch/symmetry accuracy reduced)."

    if duration_sec < 5.0:
        quality_note = (
            f"Short {duration_sec:.1f}s clip ({frames_processed} frames); temporary stillness "
            "cannot be interpreted as persistent behavioural change."
        )
    elif not quality_adequate:
        quality_note = (
            f"Limited landmark visibility ({pose_ratio * 100:.0f}% valid pose frames, "
            f"avg visibility {pose_vis:.2f}); interpret indicators cautiously."
        )
    else:
        quality_note = (
            f"Adequate tracking ({frames_with_pose}/{frames_processed} pose frames, "
            f"{frames_with_hands} hand-visible frames, avg visibility {pose_vis:.2f})."
        )

    return ContextualQualityMetadata(
        frames_processed=frames_processed,
        frames_with_pose=frames_with_pose,
        frames_with_hands=frames_with_hands,
        sampling_fps=round(sampling_fps, 2),
        recording_duration_sec=round(duration_sec, 2),
        camera_angle_note=angle_note,
        quality_adequate=quality_adequate,
        quality_note=quality_note,
        raw_media_retained=False,
    )


def compute_indicator_confidence(
    quality: ContextualQualityMetadata,
    requires_hands: bool = False,
) -> float:
    """Grounded confidence score computed purely from tracking coverage & landmark visibility."""
    if quality.frames_processed <= 0 or quality.frames_with_pose <= 0:
        return 0.0

    pose_cov = quality.frames_with_pose / quality.frames_processed
    duration_factor = min(1.0, max(0.35, quality.recording_duration_sec / 10.0))

    if requires_hands:
        hand_cov = quality.frames_with_hands / quality.frames_processed
        base = 0.50 * pose_cov + 0.35 * max(hand_cov, 0.25 * pose_cov) + 0.15 * duration_factor
    else:
        base = 0.65 * pose_cov + 0.20 * (1.0 if quality.quality_adequate else 0.45) + 0.15 * duration_factor

    return round(max(0.05, min(0.96, base)), 2)
