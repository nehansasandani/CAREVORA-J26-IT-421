"""Orchestrator for live camera and uploaded video behavioural indicator analysis."""

import logging
import threading
import time
from collections import deque
from pathlib import Path
from typing import Deque, Dict, List, Optional, Tuple
from uuid import uuid4

from .behaviour_classifier import (
    BehaviourHistoryRepository,
    build_behaviour_indicators_and_report,
)
from .behaviour_metrics import build_quality_metadata
from .behaviour_models import BehaviourAnalysisReport, LandmarkOverlaySummary
from .config import (
    DEFAULT_SAMPLE_FPS,
    LIVE_BUFFER_MAX_FRAMES,
    LIVE_MIN_FRAMES_FOR_TEMPORAL,
)
from .hand_analyzer import extract_hand_landmarks
from .movement_analyzer import FrameLandmarkSample, analyze_temporal_sequence
from .pose_analyzer import extract_pose_landmarks
from .video_processor import decode_image_bytes_to_rgb, sample_video_frames_rgb

logger = logging.getLogger("carevora.behaviour_analyzer")


def _to_overlay_summary(
    pose: Optional[Dict[int, Tuple[float, float, float, float]]],
    left_hand: Optional[List[Tuple[float, float, float]]],
    right_hand: Optional[List[Tuple[float, float, float]]],
    pose_vis: float,
) -> LandmarkOverlaySummary:
    pose_points: List[List[float]] = []
    if pose:
        for idx in sorted(pose.keys()):
            x, y, _z, vis = pose[idx]
            pose_points.append([float(idx), round(x, 4), round(y, 4), round(vis, 3)])

    l_pts = (
        [[round(x, 4), round(y, 4), round(z, 4)] for x, y, z in left_hand]
        if left_hand
        else []
    )
    r_pts = (
        [[round(x, 4), round(y, 4), round(z, 4)] for x, y, z in right_hand]
        if right_hand
        else []
    )

    return LandmarkOverlaySummary(
        pose_detected=bool(pose_points),
        pose_landmark_count=len(pose_points),
        left_hand_detected=bool(l_pts),
        right_hand_detected=bool(r_pts),
        pose_visibility_avg=round(pose_vis, 3),
        normalized_pose_points=pose_points,
        normalized_left_hand_points=l_pts,
        normalized_right_hand_points=r_pts,
    )


class BehaviourAnalyzer:
    """
    Coordinates landmark extraction, temporal kinematic analysis, baseline comparison,
    and JSON summary persistence without retaining raw frames or PII.
    """

    def __init__(self, store_path: Optional[Path] = None):
        self.repository = BehaviourHistoryRepository(store_path=store_path)
        self._live_lock = threading.Lock()
        self._live_sessions: Dict[str, Deque[FrameLandmarkSample]] = {}
        self._session_last_touched: Dict[str, float] = {}

    def _get_or_create_buffer(self, session_key: str) -> Deque[FrameLandmarkSample]:
        now = time.monotonic()
        # Evict stale idle buffers (> 20 min) to keep memory bounded
        stale = [k for k, ts in self._session_last_touched.items() if now - ts > 1200.0]
        for k in stale:
            self._live_sessions.pop(k, None)
            self._session_last_touched.pop(k, None)
        if session_key not in self._live_sessions:
            self._live_sessions[session_key] = deque(maxlen=LIVE_BUFFER_MAX_FRAMES)
        self._session_last_touched[session_key] = now
        return self._live_sessions[session_key]

    def analyze_live_frame(
        self,
        resident_id: int,
        session_id: str,
        image_bytes: bytes,
        frame_timestamp_sec: float,
        finalize: bool = False,
    ) -> BehaviourAnalysisReport:
        # Decode image to RGB array and release raw bytes reference immediately
        rgb = decode_image_bytes_to_rgb(image_bytes)
        pose_lm, pose_vis, pose_err = extract_pose_landmarks(rgb)
        left_hand, right_hand, hand_err = extract_hand_landmarks(rgb)
        del rgb

        sample = FrameLandmarkSample(
            timestamp_sec=float(frame_timestamp_sec),
            pose=pose_lm,
            left_hand=left_hand,
            right_hand=right_hand,
            pose_visibility_avg=pose_vis,
        )
        overlay = _to_overlay_summary(pose_lm, left_hand, right_hand, pose_vis)

        session_key = f"{resident_id}:{session_id}"
        with self._live_lock:
            buf = self._get_or_create_buffer(session_key)
            buf.append(sample)
            samples_snapshot = list(buf)
            if finalize:
                self._live_sessions.pop(session_key, None)
                self._session_last_touched.pop(session_key, None)

        metrics = analyze_temporal_sequence(samples_snapshot)
        dur = float(metrics.get("duration_sec", 0.0))
        eff_fps = (
            len(samples_snapshot) / max(0.5, dur)
            if len(samples_snapshot) >= 2 and dur > 0.1
            else 2.0
        )
        quality = build_quality_metadata(metrics, sampling_fps=eff_fps)
        quality.raw_media_retained = False

        if pose_err or hand_err:
            err_note = "; ".join(e for e in (pose_err, hand_err) if e)
            quality.quality_note = f"{quality.quality_note} Landmark runtime note: {err_note}."

        if len(samples_snapshot) < LIVE_MIN_FRAMES_FOR_TEMPORAL:
            quality.quality_note = (
                f"Collecting temporal window ({len(samples_snapshot)}/{LIVE_MIN_FRAMES_FOR_TEMPORAL} frames). "
                "Keep camera active for multi-frame posture/motion metrics."
            )

        b_count, b_series = self.repository.get_resident_baseline(resident_id)
        analysis_id = f"beh_live_{uuid4().hex[:12]}" if finalize else f"beh_stream_{session_id[:16]}"

        report = build_behaviour_indicators_and_report(
            analysis_id=analysis_id,
            resident_id=resident_id,
            source_type="live_camera",
            metrics=metrics,
            quality=quality,
            baseline_count=b_count,
            baseline_series=b_series,
            latest_landmarks=overlay,
        )

        if finalize:
            # Update resident baseline only when multi-frame tracking quality was adequate
            can_update_baseline = (
                quality.quality_adequate
                and len(samples_snapshot) >= LIVE_MIN_FRAMES_FOR_TEMPORAL
                and dur >= 2.0
            )
            self.repository.append_report_and_update_baseline(
                report=report,
                numeric_metrics=metrics,
                update_baseline=can_update_baseline,
            )
            logger.info(
                "Finalized live behaviour analysis id=%s resident_id=%d frames=%d status=%s",
                analysis_id,
                resident_id,
                quality.frames_processed,
                report.status,
            )

        return report

    def analyze_video_file(
        self,
        resident_id: int,
        video_path: Path,
        sample_fps: float = DEFAULT_SAMPLE_FPS,
        retain_raw_video: bool = False,
    ) -> BehaviourAnalysisReport:
        frame_pairs, effective_fps = sample_video_frames_rgb(
            video_path=video_path,
            sample_fps=sample_fps,
        )

        landmark_samples: List[FrameLandmarkSample] = []
        best_overlay: Optional[LandmarkOverlaySummary] = None
        last_overlay: Optional[LandmarkOverlaySummary] = None

        for ts_sec, rgb in frame_pairs:
            pose_lm, pose_vis, _ = extract_pose_landmarks(rgb)
            left_hand, right_hand, _ = extract_hand_landmarks(rgb)
            landmark_samples.append(
                FrameLandmarkSample(
                    timestamp_sec=ts_sec,
                    pose=pose_lm,
                    left_hand=left_hand,
                    right_hand=right_hand,
                    pose_visibility_avg=pose_vis,
                )
            )
            cur_overlay = _to_overlay_summary(pose_lm, left_hand, right_hand, pose_vis)
            last_overlay = cur_overlay
            if cur_overlay.pose_detected:
                best_overlay = cur_overlay

        metrics = analyze_temporal_sequence(landmark_samples)
        quality = build_quality_metadata(metrics, sampling_fps=effective_fps)
        quality.raw_media_retained = bool(retain_raw_video)

        b_count, b_series = self.repository.get_resident_baseline(resident_id)
        analysis_id = f"beh_vid_{uuid4().hex[:12]}"

        report = build_behaviour_indicators_and_report(
            analysis_id=analysis_id,
            resident_id=resident_id,
            source_type="uploaded_video",
            metrics=metrics,
            quality=quality,
            baseline_count=b_count,
            baseline_series=b_series,
            latest_landmarks=best_overlay or last_overlay,
        )

        self.repository.append_report_and_update_baseline(
            report=report,
            numeric_metrics=metrics,
            update_baseline=quality.quality_adequate,
        )

        logger.info(
            "Completed video behaviour analysis id=%s resident_id=%d frames=%d status=%s raw_retained=%s",
            analysis_id,
            resident_id,
            quality.frames_processed,
            report.status,
            quality.raw_media_retained,
        )
        return report


_DEFAULT_ANALYZER: Optional[BehaviourAnalyzer] = None
_ANALYZER_LOCK = threading.Lock()


def get_behaviour_analyzer() -> BehaviourAnalyzer:
    global _DEFAULT_ANALYZER
    with _ANALYZER_LOCK:
        if _DEFAULT_ANALYZER is None:
            _DEFAULT_ANALYZER = BehaviourAnalyzer()
        return _DEFAULT_ANALYZER
