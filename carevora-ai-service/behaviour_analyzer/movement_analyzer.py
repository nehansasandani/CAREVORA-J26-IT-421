"""Temporal geometric analysis across ordered pose & hand landmark sequences."""

import math
from dataclasses import dataclass
from typing import Dict, List, Optional, Tuple


@dataclass
class FrameLandmarkSample:
    """Extracted normalized MediaPipe pose + hand snapshot at a single timestamp."""
    timestamp_sec: float
    # Dict mapping MediaPipe PoseLandmark index -> (x, y, z, visibility)
    pose: Optional[Dict[int, Tuple[float, float, float, float]]] = None
    # List of 21 normalized (x, y, z) points per detected hand
    left_hand: Optional[List[Tuple[float, float, float]]] = None
    right_hand: Optional[List[Tuple[float, float, float]]] = None
    pose_visibility_avg: float = 0.0


def _dist2d(a: Tuple[float, float], b: Tuple[float, float]) -> float:
    return math.hypot(a[0] - b[0], a[1] - b[1])


def _safe_mean(vals: List[float]) -> float:
    return sum(vals) / len(vals) if vals else 0.0


def _safe_std(vals: List[float]) -> float:
    if len(vals) < 2:
        return 0.0
    m = _safe_mean(vals)
    var = sum((v - m) ** 2 for v in vals) / len(vals)
    return math.sqrt(var)


def compute_pose_frame_geometry(
    pose: Dict[int, Tuple[float, float, float, float]]
) -> Dict[str, float]:
    """
    Computes normalized frame-level posture geometry from MediaPipe Pose landmarks:
    - 0: nose, 2: left_eye, 5: right_eye, 7: left_ear, 8: right_ear
    - 11: left_shoulder, 12: right_shoulder, 23: left_hip, 24: right_hip
    """
    nose = pose.get(0)
    l_eye = pose.get(2)
    r_eye = pose.get(5)
    l_ear = pose.get(7)
    r_ear = pose.get(8)
    l_sh = pose.get(11)
    r_sh = pose.get(12)
    l_hip = pose.get(23)
    r_hip = pose.get(24)

    if not (l_sh and r_sh and nose):
        return {}

    shoulder_width = max(0.06, _dist2d((l_sh[0], l_sh[1]), (r_sh[0], r_sh[1])))
    mid_sh_x = 0.5 * (l_sh[0] + r_sh[0])
    mid_sh_y = 0.5 * (l_sh[1] + r_sh[1])

    # Eye / ear baseline Y to measure head pitch drop (higher y = lower on screen)
    if l_eye and r_eye:
        ref_y = 0.5 * (l_eye[1] + r_eye[1])
    elif l_ear and r_ear:
        ref_y = 0.5 * (l_ear[1] + r_ear[1])
    else:
        ref_y = mid_sh_y - 0.35 * shoulder_width

    # Nose-to-shoulder vertical clearance normalized by shoulder span:
    # Upright ~ 0.45..0.75; head dropped down toward chest shrinks this clearance
    nose_above_shoulders = (mid_sh_y - nose[1]) / shoulder_width
    head_pitch_drop = max(0.0, 0.55 - nose_above_shoulders)

    # Head yaw asymmetry: nose horizontal offset from shoulder midpoint
    head_yaw_offset = (nose[0] - mid_sh_x) / shoulder_width
    # Lateral head roll: difference in eye height normalized by shoulder span
    head_roll_tilt = (
        abs(l_eye[1] - r_eye[1]) / shoulder_width if (l_eye and r_eye) else 0.0
    )

    # Shoulder symmetry ratio (for camera angle assessment: frontal ~ 1.0, side < 0.4)
    vis_list = [v[3] for v in (l_sh, r_sh, nose) if v is not None]
    trunk_ratio = 0.85
    torso_cx, torso_cy = mid_sh_x, mid_sh_y
    if l_hip and r_hip and min(l_hip[3], r_hip[3]) >= 0.3:
        mid_hip_x = 0.5 * (l_hip[0] + r_hip[0])
        mid_hip_y = 0.5 * (l_hip[1] + r_hip[1])
        trunk_vertical = abs(mid_hip_y - mid_sh_y)
        trunk_ratio = trunk_vertical / shoulder_width
        torso_cx = 0.5 * (mid_sh_x + mid_hip_x)
        torso_cy = 0.5 * (mid_sh_y + mid_hip_y)
        vis_list.extend([l_hip[3], r_hip[3]])

    # Upper-body slouch indicator combining low trunk height & dropped head
    posture_upright_index = max(0.0, min(1.0, 0.55 * min(1.2, trunk_ratio) + 0.45 * max(0.0, 1.0 - head_pitch_drop * 1.4)))

    return {
        "shoulder_width": shoulder_width,
        "head_pitch_drop": head_pitch_drop,
        "head_yaw_offset": head_yaw_offset,
        "head_roll_tilt": head_roll_tilt,
        "trunk_ratio": trunk_ratio,
        "posture_upright_index": posture_upright_index,
        "torso_cx": torso_cx,
        "torso_cy": torso_cy,
        "head_ref_y": ref_y,
        "pose_vis": _safe_mean(vis_list),
    }


def _hand_centroid(hand: Optional[List[Tuple[float, float, float]]]) -> Optional[Tuple[float, float]]:
    if not hand or len(hand) < 10:
        return None
    xs = [p[0] for p in hand]
    ys = [p[1] for p in hand]
    return (_safe_mean(xs), _safe_mean(ys))


def analyze_temporal_sequence(samples: List[FrameLandmarkSample]) -> Dict[str, float]:
    """
    Aggregates temporal posture, body movement, and hand gesture signals
    across an ordered sequence of FrameLandmarkSample snapshots.
    """
    ordered = sorted(samples, key=lambda s: s.timestamp_sec)
    n_total = len(ordered)
    if n_total == 0:
        return {"frames_processed": 0, "duration_sec": 0.0}

    duration_sec = max(0.0, ordered[-1].timestamp_sec - ordered[0].timestamp_sec)
    head_drops: List[float] = []
    head_yaws: List[float] = []
    head_rolls: List[float] = []
    upright_scores: List[float] = []
    shoulder_widths: List[float] = []
    pose_vis_scores: List[float] = []

    body_velocities: List[float] = []
    still_duration_sec = 0.0
    max_still_streak_sec = 0.0
    current_still_streak_sec = 0.0

    hand_velocities: List[float] = []
    left_dx_series: List[float] = []
    right_dx_series: List[float] = []
    hand_active_frames = 0
    frames_with_pose = 0
    frames_with_hands = 0

    prev_torso: Optional[Tuple[float, float, float]] = None  # (x, y, t)
    prev_l_hand: Optional[Tuple[float, float, float]] = None
    prev_r_hand: Optional[Tuple[float, float, float]] = None

    for sample in ordered:
        t = sample.timestamp_sec
        geom = compute_pose_frame_geometry(sample.pose) if sample.pose else {}
        if geom:
            frames_with_pose += 1
            head_drops.append(geom["head_pitch_drop"])
            head_yaws.append(geom["head_yaw_offset"])
            head_rolls.append(geom["head_roll_tilt"])
            upright_scores.append(geom["posture_upright_index"])
            shoulder_widths.append(geom["shoulder_width"])
            pose_vis_scores.append(sample.pose_visibility_avg or geom["pose_vis"])

            tx, ty = geom["torso_cx"], geom["torso_cy"]
            if prev_torso is not None:
                dt = max(0.05, t - prev_torso[2])
                vel = _dist2d((tx, ty), (prev_torso[0], prev_torso[1])) / dt
                body_velocities.append(vel)
                if vel <= 0.010:
                    still_duration_sec += dt
                    current_still_streak_sec += dt
                    max_still_streak_sec = max(max_still_streak_sec, current_still_streak_sec)
                else:
                    current_still_streak_sec = 0.0
            prev_torso = (tx, ty, t)

        # Hand centroid (prefer HandLandmarker 21 points; fallback to pose wrists 15/16)
        lc = _hand_centroid(sample.left_hand)
        rc = _hand_centroid(sample.right_hand)
        if lc is None and sample.pose and 15 in sample.pose and sample.pose[15][3] >= 0.45:
            lc = (sample.pose[15][0], sample.pose[15][1])
        if rc is None and sample.pose and 16 in sample.pose and sample.pose[16][3] >= 0.45:
            rc = (sample.pose[16][0], sample.pose[16][1])

        if sample.left_hand is not None or sample.right_hand is not None:
            frames_with_hands += 1

        frame_hand_vels: List[float] = []
        if lc is not None:
            if prev_l_hand is not None:
                dt = max(0.05, t - prev_l_hand[2])
                dx = lc[0] - prev_l_hand[0]
                dy = lc[1] - prev_l_hand[1]
                vel_l = math.hypot(dx, dy) / dt
                frame_hand_vels.append(vel_l)
                left_dx_series.append(dx + dy)
            prev_l_hand = (lc[0], lc[1], t)

        if rc is not None:
            if prev_r_hand is not None:
                dt = max(0.05, t - prev_r_hand[2])
                dx = rc[0] - prev_r_hand[0]
                dy = rc[1] - prev_r_hand[1]
                vel_r = math.hypot(dx, dy) / dt
                frame_hand_vels.append(vel_r)
                right_dx_series.append(dx + dy)
            prev_r_hand = (rc[0], rc[1], t)

        if frame_hand_vels:
            max_hv = max(frame_hand_vels)
            hand_velocities.append(max_hv)
            if max_hv >= 0.035:
                hand_active_frames += 1

    # Count directional sign-reversals (oscillations) for repetitive hand motion cue
    def _count_oscillations(series: List[float]) -> int:
        filtered = [d for d in series if abs(d) >= 0.008]
        if len(filtered) < 3:
            return 0
        flips = 0
        for i in range(1, len(filtered)):
            if (filtered[i] > 0 and filtered[i - 1] < 0) or (filtered[i] < 0 and filtered[i - 1] > 0):
                flips += 1
        return flips // 2

    osc_cycles = max(_count_oscillations(left_dx_series), _count_oscillations(right_dx_series))
    osc_hz = (osc_cycles / duration_sec) if duration_sec > 0.5 else 0.0

    # Body movement peaks (frequency of distinct movement bursts / min)
    movement_bursts = sum(1 for v in body_velocities if v >= 0.032)
    movement_freq_per_min = (movement_bursts / max(1.0, duration_sec)) * 60.0 if duration_sec > 0 else 0.0
    hand_freq_per_min = (hand_active_frames / max(1.0, duration_sec)) * 60.0 if duration_sec > 0 else 0.0

    avg_sw = _safe_mean(shoulder_widths)
    stillness_ratio = (still_duration_sec / duration_sec) if duration_sec > 0.2 else 0.0

    return {
        "frames_processed": float(n_total),
        "frames_with_pose": float(frames_with_pose),
        "frames_with_hands": float(frames_with_hands),
        "duration_sec": round(duration_sec, 2),
        "pose_visibility_avg": round(_safe_mean(pose_vis_scores), 3),
        "avg_shoulder_width": round(avg_sw, 3),
        "head_down_pitch_avg": round(_safe_mean(head_drops), 3),
        "head_orientation_variability": round(_safe_std(head_yaws) + _safe_std(head_rolls), 3),
        "posture_upright_avg": round(_safe_mean(upright_scores), 3),
        "posture_variability": round(_safe_std(upright_scores), 3),
        "body_velocity_avg": round(_safe_mean(body_velocities), 4),
        "body_velocity_std": round(_safe_std(body_velocities), 4),
        "stillness_ratio": round(min(1.0, stillness_ratio), 3),
        "max_still_streak_sec": round(max_still_streak_sec, 2),
        "movement_freq_per_min": round(movement_freq_per_min, 2),
        "hand_velocity_avg": round(_safe_mean(hand_velocities), 4),
        "hand_gesture_freq_per_min": round(hand_freq_per_min, 2),
        "hand_oscillation_cycles": float(osc_cycles),
        "hand_oscillation_hz": round(osc_hz, 3),
    }
