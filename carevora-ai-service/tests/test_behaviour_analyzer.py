import os
import sys
import tempfile
import unittest
from pathlib import Path

import cv2
import numpy as np
from fastapi.testclient import TestClient

SERVICE_ROOT = Path(__file__).resolve().parent.parent
if str(SERVICE_ROOT) not in sys.path:
    sys.path.insert(0, str(SERVICE_ROOT))

from behaviour_analyzer.behaviour_analyzer import BehaviourAnalyzer, get_behaviour_analyzer  # noqa: E402
from behaviour_analyzer.behaviour_classifier import (  # noqa: E402
    BehaviourHistoryRepository,
    build_behaviour_indicators_and_report,
)
from behaviour_analyzer.behaviour_metrics import build_quality_metadata  # noqa: E402
from behaviour_analyzer.config import (  # noqa: E402
    HEAD_DOWN_PITCH_RATIO_THRESHOLD,
    MAX_VIDEO_BYTES,
    MIN_BASELINE_SESSIONS,
)
from behaviour_analyzer.hand_analyzer import extract_hand_landmarks  # noqa: E402
from behaviour_analyzer.movement_analyzer import (  # noqa: E402
    FrameLandmarkSample,
    analyze_temporal_sequence,
)
from behaviour_analyzer.pose_analyzer import extract_pose_landmarks  # noqa: E402
from behaviour_analyzer.video_processor import (  # noqa: E402
    VideoValidationError,
    decode_image_bytes_to_rgb,
    sample_video_frames_rgb,
    validate_video_metadata,
)
from main import app  # noqa: E402


def _make_pose(
    head_drop_y: float = 0.0,
    torso_dx: float = 0.0,
) -> dict:
    """Builds a synthetic normalized MediaPipe upper-body pose dict."""
    nose_y = 0.28 + head_drop_y
    return {
        0: (0.50 + torso_dx, nose_y, 0.0, 0.95),        # nose
        2: (0.48 + torso_dx, nose_y - 0.02, 0.0, 0.92),  # left_eye
        5: (0.52 + torso_dx, nose_y - 0.02, 0.0, 0.92),  # right_eye
        7: (0.46 + torso_dx, nose_y, 0.0, 0.90),         # left_ear
        8: (0.54 + torso_dx, nose_y, 0.0, 0.90),         # right_ear
        11: (0.40 + torso_dx, 0.42, 0.0, 0.95),          # left_shoulder
        12: (0.60 + torso_dx, 0.42, 0.0, 0.95),          # right_shoulder
        15: (0.36 + torso_dx, 0.65, 0.0, 0.85),          # left_wrist
        16: (0.64 + torso_dx, 0.65, 0.0, 0.85),          # right_wrist
        23: (0.43 + torso_dx, 0.68, 0.0, 0.90),          # left_hip
        24: (0.57 + torso_dx, 0.68, 0.0, 0.90),          # right_hip
    }


def _make_hand(cx: float, cy: float) -> list:
    return [(cx + (i % 4) * 0.005, cy + (i // 4) * 0.005, 0.0) for i in range(21)]


def _write_test_mp4(path: Path, duration_sec: float = 2.5, fps: float = 10.0) -> None:
    fourcc = cv2.VideoWriter_fourcc(*"mp4v")
    writer = cv2.VideoWriter(str(path), fourcc, fps, (320, 240))
    total_frames = max(1, int(round(duration_sec * fps)))
    for i in range(total_frames):
        frame = np.full((240, 320, 3), 220, dtype=np.uint8)
        cv2.circle(frame, (160 + (i % 10), 80), 25, (60, 40, 120), -1)
        writer.write(frame)
    writer.release()


class TestBehaviourAnalyzerModule(unittest.TestCase):
    def setUp(self):
        self._tmp_dir = tempfile.TemporaryDirectory()
        self._tmp_path = Path(self._tmp_dir.name)
        self._store_path = self._tmp_path / "test_behaviour_store.json"
        self._analyzer = get_behaviour_analyzer()
        self._orig_store = self._analyzer.repository.store_path
        self._analyzer.repository.store_path = self._store_path
        self.client = TestClient(app)

    def tearDown(self):
        self._analyzer.repository.store_path = self._orig_store
        self._tmp_dir.cleanup()

    def test_video_validation_rejects_invalid_empty_oversize_short_and_corrupt(self):
        with self.assertRaises(VideoValidationError):
            validate_video_metadata("notes.avi", 2048)
        with self.assertRaises(VideoValidationError):
            validate_video_metadata("clip.mp4", 0)
        with self.assertRaises(VideoValidationError):
            validate_video_metadata("huge.mp4", MAX_VIDEO_BYTES + 1)

        corrupt_path = self._tmp_path / "corrupt.mp4"
        corrupt_path.write_bytes(b"not-a-valid-video-stream")
        with self.assertRaises(VideoValidationError):
            sample_video_frames_rgb(corrupt_path)

        short_path = self._tmp_path / "short.mp4"
        _write_test_mp4(short_path, duration_sec=0.6, fps=10.0)
        with self.assertRaises(VideoValidationError):
            sample_video_frames_rgb(short_path)

        valid_path = self._tmp_path / "valid.mp4"
        _write_test_mp4(valid_path, duration_sec=2.5, fps=10.0)
        frames, eff_fps = sample_video_frames_rgb(valid_path, sample_fps=2.0)
        self.assertGreaterEqual(len(frames), 4)
        self.assertGreater(eff_fps, 0.5)
        self.assertEqual(frames[0][1].shape[2], 3)

    def test_mediapipe_extractors_initialize_and_decode_bytes(self):
        blank = np.zeros((240, 320, 3), dtype=np.uint8)
        ok, enc = cv2.imencode(".jpg", blank)
        self.assertTrue(ok)
        rgb = decode_image_bytes_to_rgb(enc.tobytes())
        self.assertEqual(rgb.shape, (240, 320, 3))

        pose_lm, avg_vis, p_err = extract_pose_landmarks(rgb)
        l_hand, r_hand, h_err = extract_hand_landmarks(rgb)
        self.assertIsNone(p_err)
        self.assertIsNone(h_err)
        self.assertIsNone(pose_lm)
        self.assertEqual(avg_vis, 0.0)
        self.assertIsNone(l_hand)
        self.assertIsNone(r_hand)

    def test_temporal_kinematics_distinguish_head_down_stillness_and_hand_oscillation(self):
        # Case A: Head-down + prolonged stillness across 12s
        still_samples = [
            FrameLandmarkSample(
                timestamp_sec=t * 1.0,
                pose=_make_pose(head_drop_y=0.12, torso_dx=0.0),
                left_hand=_make_hand(0.36, 0.66),
                right_hand=_make_hand(0.64, 0.66),
                pose_visibility_avg=0.92,
            )
            for t in range(13)
        ]
        still_metrics = analyze_temporal_sequence(still_samples)
        self.assertGreaterEqual(still_metrics["head_down_pitch_avg"], HEAD_DOWN_PITCH_RATIO_THRESHOLD)
        self.assertGreaterEqual(still_metrics["max_still_streak_sec"], 10.0)
        self.assertLess(still_metrics["body_velocity_avg"], 0.01)

        # Case B: Upright + repetitive hand oscillations (back and forth every 0.5s)
        osc_samples = [
            FrameLandmarkSample(
                timestamp_sec=t * 0.5,
                pose=_make_pose(head_drop_y=0.0, torso_dx=0.015 * (1 if t % 2 == 0 else -1)),
                left_hand=_make_hand(0.35 + (0.06 if t % 2 == 0 else -0.06), 0.55),
                right_hand=_make_hand(0.64, 0.64),
                pose_visibility_avg=0.94,
            )
            for t in range(14)
        ]
        osc_metrics = analyze_temporal_sequence(osc_samples)
        self.assertLess(osc_metrics["head_down_pitch_avg"], HEAD_DOWN_PITCH_RATIO_THRESHOLD)
        self.assertGreaterEqual(osc_metrics["hand_oscillation_cycles"], 3.0)
        self.assertGreater(osc_metrics["hand_velocity_avg"], 0.05)

    def test_baseline_lifecycle_establishing_within_and_deviation(self):
        repo = BehaviourHistoryRepository(store_path=self._tmp_path / "iso_store.json")
        normal_samples = [
            FrameLandmarkSample(
                timestamp_sec=t * 1.0,
                pose=_make_pose(head_drop_y=0.0, torso_dx=0.01 * (t % 3)),
                left_hand=_make_hand(0.35 + 0.02 * (t % 2), 0.58),
                right_hand=_make_hand(0.64, 0.60),
                pose_visibility_avg=0.92,
            )
            for t in range(8)
        ]
        normal_metrics = analyze_temporal_sequence(normal_samples)
        quality = build_quality_metadata(normal_metrics, sampling_fps=1.0)
        self.assertTrue(quality.quality_adequate)

        # Sessions 1..MIN_BASELINE_SESSIONS must report BASELINE_ESTABLISHING
        for i in range(MIN_BASELINE_SESSIONS):
            b_count, b_series = repo.get_resident_baseline(101)
            report = build_behaviour_indicators_and_report(
                analysis_id=f"rep_{i}",
                resident_id=101,
                source_type="uploaded_video",
                metrics=normal_metrics,
                quality=quality,
                baseline_count=b_count,
                baseline_series=b_series,
            )
            self.assertEqual(len(report.indicators), 12)
            self.assertEqual(report.baseline_status, "BASELINE_ESTABLISHING")
            self.assertIn("no custom deep learning", report.methodology_disclosure.lower())
            self.assertIn("do not diagnose", report.non_diagnostic_notice.lower())
            repo.append_report_and_update_baseline(report, normal_metrics, update_baseline=True)

        # Session 4 with matching pattern -> WITHIN_BASELINE
        b_count, b_series = repo.get_resident_baseline(101)
        self.assertEqual(b_count, MIN_BASELINE_SESSIONS)
        within_rep = build_behaviour_indicators_and_report(
            analysis_id="rep_within",
            resident_id=101,
            source_type="uploaded_video",
            metrics=normal_metrics,
            quality=quality,
            baseline_count=b_count,
            baseline_series=b_series,
        )
        self.assertEqual(within_rep.baseline_status, "WITHIN_BASELINE")

        # Session 5 with stark head-down + stillness -> DEVIATION_NOTED
        deviated_metrics = dict(normal_metrics)
        deviated_metrics["head_down_pitch_avg"] = 0.38
        deviated_metrics["body_velocity_avg"] = 0.001
        deviated_metrics["stillness_ratio"] = 0.98
        dev_rep = build_behaviour_indicators_and_report(
            analysis_id="rep_dev",
            resident_id=101,
            source_type="uploaded_video",
            metrics=deviated_metrics,
            quality=quality,
            baseline_count=b_count,
            baseline_series=b_series,
        )
        self.assertEqual(dev_rep.baseline_status, "DEVIATION_NOTED")

        # Resident 102 remains completely isolated
        b_count_other, _ = repo.get_resident_baseline(102)
        self.assertEqual(b_count_other, 0)

    def test_fastapi_endpoints_roles_consent_live_video_and_temp_cleanup(self):
        # Create valid sample JPEG and MP4 bytes
        img = np.full((240, 320, 3), 210, dtype=np.uint8)
        ok, jpg_buf = cv2.imencode(".jpg", img)
        self.assertTrue(ok)
        jpg_bytes = jpg_buf.tobytes()

        mp4_path = self._tmp_path / "sample_upload.mp4"
        _write_test_mp4(mp4_path, duration_sec=2.5, fps=10.0)
        mp4_bytes = mp4_path.read_bytes()

        # 1. Elder role and missing role rejected (403)
        res_elder = self.client.get(
            "/api/ml/behaviour/resident/1/history",
            headers={"X-User-Role": "elder"},
        )
        self.assertEqual(res_elder.status_code, 403)
        res_missing = self.client.get("/api/ml/behaviour/resident/1/history")
        self.assertEqual(res_missing.status_code, 403)

        # 2. Missing consent rejected (400)
        res_noconsent = self.client.post(
            "/api/ml/behaviour/analyze-frame",
            headers={"X-User-Role": "caregiver"},
            data={
                "resident_id": "1",
                "session_id": "s1",
                "frame_timestamp": "0.0",
                "finalize": "false",
                "consent_granted": "false",
            },
            files={"file": ("frame.jpg", jpg_bytes, "image/jpeg")},
        )
        self.assertEqual(res_noconsent.status_code, 400)

        # 3. Corrupted frame rejected (400)
        res_bad_img = self.client.post(
            "/api/ml/behaviour/analyze-frame",
            headers={"X-User-Role": "doctor"},
            data={
                "resident_id": "1",
                "session_id": "s1",
                "frame_timestamp": "0.0",
                "finalize": "false",
                "consent_granted": "true",
            },
            files={"file": ("frame.jpg", b"bad-jpeg", "image/jpeg")},
        )
        self.assertEqual(res_bad_img.status_code, 400)

        # 4. Stream live frames and finalize cleanly
        for idx, finalize_flag in enumerate(["false", "false", "true"]):
            r_live = self.client.post(
                "/api/ml/behaviour/analyze-frame",
                headers={"X-User-Role": "caregiver"},
                data={
                    "resident_id": "1",
                    "session_id": "live_sess_test",
                    "frame_timestamp": str(idx * 1.5),
                    "finalize": finalize_flag,
                    "consent_granted": "true",
                },
                files={"file": ("frame.jpg", jpg_bytes, "image/jpeg")},
            )
            self.assertEqual(r_live.status_code, 200)
            payload = r_live.json()
            self.assertTrue(payload["success"])
            self.assertEqual(payload["report"]["source_type"], "live_camera")
            self.assertFalse(payload["report"]["quality_context"]["raw_media_retained"])
            self.assertEqual(len(payload["report"]["indicators"]), 12)

        # 5. Uploaded video analysis + guarantee temp file deleted afterward
        before_tmp = set(Path(tempfile.gettempdir()).glob("carevora_vid_*"))
        r_vid = self.client.post(
            "/api/ml/behaviour/analyze-video",
            headers={"X-User-Role": "doctor"},
            data={
                "resident_id": "1",
                "sample_fps": "2.0",
                "consent_granted": "true",
                "retain_raw_video": "false",
            },
            files={"file": ("resident_walk.mp4", mp4_bytes, "video/mp4")},
        )
        after_tmp = set(Path(tempfile.gettempdir()).glob("carevora_vid_*"))
        self.assertEqual(before_tmp, after_tmp)
        self.assertEqual(r_vid.status_code, 200)
        vid_rep = r_vid.json()["report"]
        self.assertEqual(vid_rep["source_type"], "uploaded_video")
        self.assertFalse(vid_rep["quality_context"]["raw_media_retained"])
        self.assertEqual(len(vid_rep["indicators"]), 12)

        # 6. Resident history, fetch by id, delete & 404 verification
        r_hist = self.client.get(
            "/api/ml/behaviour/resident/1/history",
            headers={"X-User-Role": "caregiver"},
        )
        self.assertEqual(r_hist.status_code, 200)
        hist_data = r_hist.json()
        self.assertEqual(len(hist_data["analyses"]), 2)

        vid_id = vid_rep["analysis_id"]
        r_get = self.client.get(
            f"/api/ml/behaviour/analysis/{vid_id}",
            headers={"X-User-Role": "doctor"},
        )
        self.assertEqual(r_get.status_code, 200)

        r_del = self.client.delete(
            f"/api/ml/behaviour/analysis/{vid_id}",
            headers={"X-User-Role": "caregiver"},
        )
        self.assertEqual(r_del.status_code, 200)

        r_missing_after = self.client.get(
            f"/api/ml/behaviour/analysis/{vid_id}",
            headers={"X-User-Role": "caregiver"},
        )
        self.assertEqual(r_missing_after.status_code, 404)


if __name__ == "__main__":
    unittest.main()
