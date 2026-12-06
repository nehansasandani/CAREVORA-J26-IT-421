import base64
import io
import os
import sys
import unittest
import wave
import numpy as np
from fastapi.testclient import TestClient

CURRENT_DIR = os.path.dirname(os.path.abspath(__file__))
PARENT_DIR = os.path.dirname(CURRENT_DIR)
if PARENT_DIR not in sys.path:
    sys.path.insert(0, PARENT_DIR)

from main import app
from audio_analyzer import (
    analyze_vocal_affect,
    extract_acoustic_summary_from_waveform,
    classify_from_acoustic_features,
)


def _float_to_wav_bytes(samples: np.ndarray, sr: int = 16000) -> bytes:
    pcm = np.clip(samples * 32767.0, -32768, 32767).astype("<i2")
    buf = io.BytesIO()
    with wave.open(buf, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())
    return buf.getvalue()


def _synth_harmonic_voice(t: np.ndarray, f0_array: np.ndarray, amp_env: np.ndarray, bright: bool = False) -> np.ndarray:
    """Synthesizes natural multi-harmonic glottal waveform with instantaneous phase integral."""
    phase = 2.0 * np.pi * np.cumsum(f0_array) / 16000.0
    if bright:
        sig = (
            0.48 * np.sin(phase)
            + 0.30 * np.sin(2.0 * phase)
            + 0.22 * np.sin(3.0 * phase)
            + 0.14 * np.sin(5.0 * phase)
            + 0.10 * np.sin(7.0 * phase)
        )
    else:
        sig = (
            0.70 * np.sin(phase)
            + 0.28 * np.sin(2.0 * phase)
            + 0.12 * np.sin(3.0 * phase)
            + 0.04 * np.sin(4.0 * phase)
        )
    peak = np.max(np.abs(sig)) or 1.0
    return (sig / peak) * amp_env


class TestVocalEmotionAnalysis(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.client = TestClient(app)
        cls.sr = 16000

    def test_01_normal_relaxed_speech_detects_calm(self):
        # 2.4s relaxed speech: ~450ms voiced phrases separated by gentle pauses, steady 135 Hz ± 4 Hz
        t = np.linspace(0, 2.4, int(self.sr * 2.4), endpoint=False)
        env = np.zeros_like(t)
        for start, end in [(0.1, 0.7), (0.85, 1.55), (1.7, 2.3)]:
            m = (t >= start) & (t <= end)
            env[m] = 0.22 * np.sin(np.pi * (t[m] - start) / (end - start)) ** 0.35
        f0 = 135.0 + 4.0 * np.sin(2.0 * np.pi * 0.7 * t)
        wav = _float_to_wav_bytes(_synth_harmonic_voice(t, f0, env, bright=False), self.sr)

        res = analyze_vocal_affect(audio_bytes=wav)
        self.assertTrue(res["is_reliable"])
        self.assertEqual(res["acoustic_profile"], "NEU")
        self.assertEqual(res["profile_label"], "Calm")
        self.assertGreaterEqual(res["confidence"], 0.55)

    def test_02_genuine_laughter_detects_happy_and_not_confused_with_crying(self):
        # 2.2s staccato rhythmic laughter: 8 short bright voiced bursts (~3.6 bursts/sec, ~135ms each)
        t = np.linspace(0, 2.2, int(self.sr * 2.2), endpoint=False)
        env = np.zeros_like(t)
        for i in range(8):
            start = 0.12 + i * 0.25
            end = start + 0.135
            m = (t >= start) & (t < end)
            env[m] = 0.28 * np.sin(np.pi * (t[m] - start) / (end - start))
        f0 = 230.0 + 18.0 * np.sin(2.0 * np.pi * 4.0 * t) + 10.0 * (t / 2.2)
        wav = _float_to_wav_bytes(_synth_harmonic_voice(t, f0, env, bright=True), self.sr)

        res = analyze_vocal_affect(audio_bytes=wav)
        self.assertTrue(res["is_reliable"])
        self.assertEqual(res["acoustic_profile"], "HAP")
        self.assertIn("Happy", res["profile_label"])
        self.assertGreater(res["vocal_wellness_score"], 70.0)

    def test_03_loud_crying_sobbing_detects_sad_and_not_laughter(self):
        # 2.6s heavy sobbing: slow ~1.1 bursts/sec (~450ms holds), falling pitch droop over time
        t = np.linspace(0, 2.6, int(self.sr * 2.6), endpoint=False)
        env = np.zeros_like(t)
        f0 = np.full_like(t, 195.0)
        for start, end in [(0.15, 0.70), (1.00, 1.55), (1.85, 2.40)]:
            m = (t >= start) & (t <= end)
            rel = (t[m] - start) / (end - start)
            env[m] = 0.26 * np.sin(np.pi * rel) ** 0.5
        # Sustained downward global F0 slope across crying utterance (-28 Hz/s)
        f0 = 215.0 - 28.0 * t
        wav = _float_to_wav_bytes(_synth_harmonic_voice(t, f0, env, bright=False), self.sr)

        res = analyze_vocal_affect(audio_bytes=wav)
        self.assertTrue(res["is_reliable"])
        self.assertEqual(res["acoustic_profile"], "SAD")
        self.assertNotEqual(res["acoustic_profile"], "HAP")
        self.assertLess(res["vocal_wellness_score"], 50.0)

    def test_04_quiet_crying_must_not_become_calm(self):
        # 2.5s quiet crying: low amplitude (0.032 peak), falling pitch slope, long pauses
        t = np.linspace(0, 2.5, int(self.sr * 2.5), endpoint=False)
        env = np.zeros_like(t)
        for start, end in [(0.2, 0.65), (1.05, 1.50), (1.85, 2.25)]:
            m = (t >= start) & (t <= end)
            env[m] = 0.032 * np.sin(np.pi * (t[m] - start) / (end - start))
        f0 = 180.0 - 12.0 * t
        wav = _float_to_wav_bytes(_synth_harmonic_voice(t, f0, env, bright=False), self.sr)

        res = analyze_vocal_affect(audio_bytes=wav)
        self.assertTrue(res["is_reliable"])
        self.assertEqual(res["acoustic_profile"], "SAD")
        self.assertNotEqual(res["acoustic_profile"], "NEU")

    def test_05_happy_speech_detects_happy(self):
        # 2.4s animated bright happy speech: strong lively F0 contour (170 -> 240 Hz modulation), bright formants
        t = np.linspace(0, 2.4, int(self.sr * 2.4), endpoint=False)
        env = np.zeros_like(t)
        for start, end in [(0.1, 0.75), (0.9, 1.6), (1.7, 2.3)]:
            m = (t >= start) & (t <= end)
            env[m] = 0.25 * np.sin(np.pi * (t[m] - start) / (end - start)) ** 0.35
        f0 = 185.0 + 38.0 * np.sin(2.0 * np.pi * 1.4 * t) + 12.0 * (t / 2.4)
        wav = _float_to_wav_bytes(_synth_harmonic_voice(t, f0, env, bright=True), self.sr)

        res = analyze_vocal_affect(audio_bytes=wav)
        self.assertTrue(res["is_reliable"])
        self.assertEqual(res["acoustic_profile"], "HAP")

    def test_06_anxious_speech_with_vocal_instability_detects_anxious(self):
        # 2.2s anxious speech: pronounced rapid pitch tremor/jitter every ~50ms
        rng = np.random.default_rng(42)
        t = np.linspace(0, 2.2, int(self.sr * 2.2), endpoint=False)
        env = np.zeros_like(t)
        for start, end in [(0.1, 0.7), (0.85, 1.5), (1.65, 2.1)]:
            m = (t >= start) & (t <= end)
            env[m] = 0.18 * (0.7 + 0.3 * np.sin(2.0 * np.pi * 7.5 * t[m]))
        jitter_steps = np.repeat(rng.uniform(-34.0, 34.0, size=int(len(t) / 400) + 1), 400)[:len(t)]
        f0 = 210.0 + jitter_steps
        wav = _float_to_wav_bytes(_synth_harmonic_voice(t, f0, env, bright=True), self.sr)

        res = analyze_vocal_affect(audio_bytes=wav)
        self.assertTrue(res["is_reliable"])
        self.assertEqual(res["acoustic_profile"], "FEA")
        self.assertEqual(res["profile_label"], "Fear")

    def test_07_silence_returns_insufficient_not_calm(self):
        silence = np.zeros(self.sr * 2, dtype=np.float64)
        wav = _float_to_wav_bytes(silence, self.sr)

        res = analyze_vocal_affect(audio_bytes=wav)
        self.assertFalse(res["is_reliable"])
        self.assertEqual(res["acoustic_profile"], "INSUFFICIENT")
        self.assertEqual(res["status"], "insufficient_audio")
        self.assertEqual(res["confidence"], 0.0)

    def test_08_background_white_noise_must_not_confidently_classify_emotion(self):
        rng = np.random.default_rng(7)
        noise = rng.normal(0.0, 0.08, size=self.sr * 2)
        wav = _float_to_wav_bytes(noise, self.sr)

        res = analyze_vocal_affect(audio_bytes=wav)
        self.assertFalse(res["is_reliable"])
        self.assertEqual(res["acoustic_profile"], "INSUFFICIENT")
        self.assertLessEqual(res["confidence"], 0.35)

    def test_09_empty_spoken_text_json_endpoint_does_not_return_calm_75(self):
        resp = self.client.post("/api/ml/analyze-audio-json", json={"spoken_text": ""})
        self.assertEqual(resp.status_code, 200)
        analysis = resp.json()["analysis"]
        self.assertFalse(analysis["is_reliable"])
        self.assertEqual(analysis["acoustic_profile"], "INSUFFICIENT")
        self.assertEqual(analysis["confidence"], 0.0)

    def test_10_json_endpoint_base64_wav_and_acoustic_features(self):
        t = np.linspace(0, 2.2, int(self.sr * 2.2), endpoint=False)
        env = np.zeros_like(t)
        for i in range(8):
            s = 0.12 + i * 0.25
            e = s + 0.135
            m = (t >= s) & (t < e)
            env[m] = 0.28 * np.sin(np.pi * (t[m] - s) / (e - s))
        f0 = 235.0 + 15.0 * np.sin(2.0 * np.pi * 4.0 * t)
        wav = _float_to_wav_bytes(_synth_harmonic_voice(t, f0, env, bright=True), self.sr)
        b64 = base64.b64encode(wav).decode("ascii")

        resp = self.client.post("/api/ml/analyze-audio-json", json={"audio_wav_base64": b64})
        self.assertEqual(resp.status_code, 200)
        data = resp.json()
        self.assertTrue(data["success"])
        self.assertEqual(data["analysis"]["acoustic_profile"], "HAP")
        self.assertTrue(data["analysis"]["is_reliable"])

        feats = extract_acoustic_summary_from_waveform(
            _synth_harmonic_voice(t, f0, env, bright=True), self.sr
        )
        resp2 = self.client.post("/api/ml/analyze-audio-json", json={"acoustic_features": feats})
        self.assertEqual(resp2.status_code, 200)
        self.assertEqual(resp2.json()["analysis"]["acoustic_profile"], "HAP")

    def test_11_ravdess_real_audio_model_unseen_actors_and_legacy_isolation(self):
        ravdess_calm_wav = os.path.join(
            PARENT_DIR, "data", "ravdess", "audio_speech", "Actor_21", "03-01-02-01-01-01-21.wav"
        )
        ravdess_happy_wav = os.path.join(
            PARENT_DIR, "data", "ravdess", "audio_speech", "Actor_21", "03-01-03-01-01-02-21.wav"
        )
        self.assertTrue(os.path.exists(ravdess_calm_wav))
        self.assertTrue(os.path.exists(ravdess_happy_wav))

        with open(ravdess_calm_wav, "rb") as f:
            calm_bytes = f.read()
        resp_calm = self.client.post(
            "/api/ml/analyze-audio",
            files={"file": ("actor21_calm.wav", calm_bytes, "audio/wav")},
        )
        self.assertEqual(resp_calm.status_code, 200)
        ana_calm = resp_calm.json()["analysis"]
        self.assertTrue(ana_calm["is_reliable"])
        self.assertTrue(ana_calm["model_evaluation"]["used_ravdess_model"])
        self.assertFalse(ana_calm["model_evaluation"]["used_synthetic_pca_model"])
        self.assertEqual(ana_calm["acoustic_profile"], "NEU")

        with open(ravdess_happy_wav, "rb") as f:
            happy_bytes = f.read()
        resp_happy = self.client.post(
            "/api/ml/analyze-audio",
            files={"file": ("actor21_happy.wav", happy_bytes, "audio/wav")},
        )
        self.assertEqual(resp_happy.status_code, 200)
        ana_happy = resp_happy.json()["analysis"]
        self.assertTrue(ana_happy["is_reliable"])
        self.assertTrue(ana_happy["model_evaluation"]["used_ravdess_model"])
        self.assertEqual(ana_happy["acoustic_profile"], "HAP")

        # Verify legacy synthetic 30-dim PCA model remains intact and strictly separated
        legacy_vec = [
            12.93, 6.52, -1.72, -3.14, -0.48, -0.58, 1.69, -0.62, 0.62, -0.20,
            -0.70, 0.61, 0.07, -0.06, 0.90, -0.56, -0.19, -0.43, -0.18, -0.13,
            -0.52, 0.31, 0.62, 0.25, 0.25, -0.80, -0.37, 0.10, 0.12, -0.15,
        ]
        res_legacy = analyze_vocal_affect(features=legacy_vec)
        self.assertTrue(res_legacy["model_evaluation"]["used_synthetic_pca_model"])
        self.assertFalse(res_legacy["model_evaluation"]["used_ravdess_model"])
        self.assertEqual(res_legacy["acoustic_profile"], "HAP")

    def test_12_sinhala_hybrid_5class_held_out_evaluation(self):
        import csv
        manifest = os.path.join(PARENT_DIR, "data", "sinhala_emotional", "sinhala_manifest.csv")
        self.assertTrue(os.path.exists(manifest))

        picked = {}
        with open(manifest, "r", encoding="utf-8") as f:
            for row in csv.DictReader(f):
                if row["split"] == "test" and row["label"] not in picked:
                    picked[row["label"]] = os.path.join(PARENT_DIR, row["rel_path"])

        self.assertEqual(set(picked.keys()), {"ANG", "FEA", "HAP", "NEU", "SAD"})
        for expected_code, wav_path in picked.items():
            with open(wav_path, "rb") as wf:
                wav_bytes = wf.read()
            resp = self.client.post(
                "/api/ml/analyze-audio",
                files={"file": (os.path.basename(wav_path), wav_bytes, "audio/wav")},
            )
            self.assertEqual(resp.status_code, 200)
            ana = resp.json()["analysis"]
            self.assertTrue(ana["is_reliable"])
            self.assertTrue(ana["model_evaluation"]["used_sinhala_hybrid_model"])
            self.assertFalse(ana["model_evaluation"]["used_synthetic_pca_model"])
            self.assertEqual(ana["acoustic_profile"], expected_code)

    def test_13_speaker_enrollment_isolates_elder_and_ignores_background_speaker(self):
        import csv
        import json as _json

        manifest = os.path.join(PARENT_DIR, "data", "sinhala_emotional", "sinhala_manifest.csv")
        self.assertTrue(os.path.exists(manifest))

        sinhala_neu = None
        sinhala_hap = None
        with open(manifest, "r", encoding="utf-8") as f:
            for row in csv.DictReader(f):
                if row["split"] == "test" and row["label"] == "NEU" and sinhala_neu is None:
                    sinhala_neu = os.path.join(PARENT_DIR, row["rel_path"])
                elif row["split"] == "test" and row["label"] == "HAP" and sinhala_hap is None:
                    sinhala_hap = os.path.join(PARENT_DIR, row["rel_path"])

        self.assertIsNotNone(sinhala_neu)
        self.assertIsNotNone(sinhala_hap)

        # 1. Silence must not enroll
        silence_wav = _float_to_wav_bytes(np.zeros(self.sr * 2, dtype=np.float64), self.sr)
        resp_silent = self.client.post(
            "/api/ml/enroll-voice",
            files={"file": ("silence.wav", silence_wav, "audio/wav")},
        )
        self.assertEqual(resp_silent.status_code, 200)
        self.assertFalse(resp_silent.json()["enrolled"])

        # 2. Enroll using real Sinhala neutral elder speech
        with open(sinhala_neu, "rb") as f:
            neu_bytes = f.read()
        resp_enroll = self.client.post(
            "/api/ml/enroll-voice",
            files={"file": ("elder_baseline.wav", neu_bytes, "audio/wav")},
        )
        self.assertEqual(resp_enroll.status_code, 200)
        enroll_data = resp_enroll.json()
        self.assertTrue(enroll_data["enrolled"])
        profile = enroll_data["speaker_profile"]
        self.assertEqual(len(profile["embedding"]), 14)

        # 3. Same elder expressing Happy emotion passes verification and predicts HAP
        with open(sinhala_hap, "rb") as f:
            hap_bytes = f.read()
        resp_same = self.client.post(
            "/api/ml/analyze-audio",
            files={"file": ("elder_happy.wav", hap_bytes, "audio/wav")},
            data={"speaker_profile": _json.dumps(profile)},
        )
        self.assertEqual(resp_same.status_code, 200)
        ana_same = resp_same.json()["analysis"]
        self.assertTrue(ana_same["is_reliable"])
        self.assertTrue(ana_same["speaker_verification"]["verified"])
        self.assertEqual(ana_same["acoustic_profile"], "HAP")

        # 4. Different speaker (RAVDESS male Actor_01) must be rejected as background voice
        rav_actor1 = os.path.join(
            PARENT_DIR, "data", "ravdess", "audio_speech", "Actor_01", "03-01-03-01-01-01-01.wav"
        )
        self.assertTrue(os.path.exists(rav_actor1))
        with open(rav_actor1, "rb") as f:
            other_bytes = f.read()
        resp_other = self.client.post(
            "/api/ml/analyze-audio",
            files={"file": ("other_person.wav", other_bytes, "audio/wav")},
            data={"speaker_profile": _json.dumps(profile)},
        )
        self.assertEqual(resp_other.status_code, 200)
        ana_other = resp_other.json()["analysis"]
        self.assertFalse(ana_other["is_reliable"])
        self.assertEqual(ana_other["status"], "background_voice_ignored")
        self.assertEqual(ana_other["acoustic_profile"], "BACKGROUND_VOICE")
        self.assertEqual(ana_other["profile_label"], "Background voice detected / Ignored")
        self.assertFalse(ana_other["speaker_verification"]["verified"])

    def test_14_enrolled_voice_cannot_use_unverified_acoustic_features(self):
        response = self.client.post(
            "/api/ml/analyze-audio-json",
            json={
                "speaker_profile": {"embedding": [1.0] * 14},
                "acoustic_features": {
                    "usable_audio": True,
                    "voiced_duration_sec": 2.0,
                    "rms_mean": 0.08,
                    "f0_jitter": 0.01,
                    "f0_cv": 0.12,
                },
            },
        )

        self.assertEqual(response.status_code, 200)
        analysis = response.json()["analysis"]
        self.assertFalse(analysis["is_reliable"])
        self.assertEqual(analysis["status"], "speaker_verification_unavailable")
        self.assertEqual(analysis["acoustic_profile"], "INSUFFICIENT")

    def test_15_invalid_enrolled_voice_profile_is_not_silently_disabled(self):
        response = self.client.post(
            "/api/ml/analyze-audio",
            files={"file": ("sample.wav", b"sample audio", "audio/wav")},
            data={"speaker_profile": "{invalid"},
        )

        self.assertEqual(response.status_code, 422)

    def test_16_enrolled_voice_cannot_use_text_cue_fallback(self):
        response = self.client.post(
            "/api/ml/analyze-audio-json",
            json={
                "speaker_profile": {"embedding": [1.0] * 14},
                "spoken_text": "I am very happy",
            },
        )

        self.assertEqual(response.status_code, 422)

    def test_17_sinhala_multispeaker_5class_and_transcript_fusion(self):
        import csv

        manifest = os.path.join(
            PARENT_DIR, "data", "sinhala_multispeaker", "sinhala_multispeaker_manifest.csv"
        )
        self.assertTrue(os.path.exists(manifest))

        picked = {}
        with open(manifest, "r", encoding="utf-8") as f:
            for row in csv.DictReader(f):
                if row["split"] == "test" and row["label"] not in picked:
                    picked[row["label"]] = os.path.join(PARENT_DIR, row["rel_path"])

        self.assertEqual(set(picked.keys()), {"ANG", "FEA", "HAP", "NEU", "SAD"})
        correct = 0
        for expected_code, wav_path in picked.items():
            with open(wav_path, "rb") as wf:
                wav_bytes = wf.read()
            resp = self.client.post(
                "/api/ml/analyze-audio",
                files={"file": (os.path.basename(wav_path), wav_bytes, "audio/wav")},
            )
            self.assertEqual(resp.status_code, 200)
            ana = resp.json()["analysis"]
            self.assertTrue(ana["is_reliable"])
            if ana["acoustic_profile"] == expected_code:
                correct += 1
        self.assertGreaterEqual(correct, 4)

        # Verify happy Sinhala spoken_text fuses cleanly on real WAV audio
        t = np.linspace(0, 2.2, int(self.sr * 2.2), endpoint=False)
        env = np.zeros_like(t)
        for start, end in [(0.1, 0.7), (0.85, 1.55), (1.7, 2.1)]:
            m = (t >= start) & (t <= end)
            env[m] = 0.22 * np.sin(np.pi * (t[m] - start) / (end - start)) ** 0.35
        f0 = 145.0 + 6.0 * np.sin(2.0 * np.pi * 0.8 * t)
        wav = _float_to_wav_bytes(_synth_harmonic_voice(t, f0, env, bright=False), self.sr)
        resp_fused = self.client.post(
            "/api/ml/analyze-audio",
            files={"file": ("happy_sinhala.wav", wav, "audio/wav")},
            data={"spoken_text": "මට නම් හරිම සතුටුයි, සැප සනීපෙන් ඉන්නවා"},
        )
        self.assertEqual(resp_fused.status_code, 200)
        ana_fused = resp_fused.json()["analysis"]
        self.assertTrue(ana_fused["is_reliable"])
        self.assertEqual(ana_fused["acoustic_profile"], "HAP")

    def test_18_real_mic_laughter_and_crying_speech_4s_window(self):
        rng = np.random.default_rng(1)
        t = np.linspace(0, 4.0, self.sr * 4, endpoint=False)

        # Noisy realistic male staccato laughter inside a 4s rolling window
        env_laugh = np.zeros_like(t)
        for i in range(7):
            s = 1.0 + i * 0.26
            e = s + 0.14
            m = (t >= s) & (t < e)
            env_laugh[m] = 0.14 * np.sin(np.pi * (t[m] - s) / (e - s))
        f0_laugh = 145.0 + 18.0 * np.sin(2.0 * np.pi * 3.5 * t)
        sig_laugh = _synth_harmonic_voice(t, f0_laugh, env_laugh, bright=True)
        sig_laugh += rng.normal(0.0, 0.002, len(t)) + (env_laugh > 0.02) * rng.normal(0.0, 0.015, len(t))

        res_laugh = analyze_vocal_affect(audio_bytes=_float_to_wav_bytes(sig_laugh, self.sr))
        self.assertTrue(res_laugh["is_reliable"])
        self.assertEqual(res_laugh["acoustic_profile"], "HAP")
        self.assertIn("Laughter", res_laugh["profile_label"])

        # Noisy tearful / drooping crying speech in a 4s window
        env_cry = np.zeros_like(t)
        for s, e in [(0.3, 0.95), (1.35, 2.05), (2.55, 3.25)]:
            m = (t >= s) & (t <= e)
            env_cry[m] = 0.045 * np.sin(np.pi * (t[m] - s) / (e - s)) ** 0.5
        f0_cry = 185.0 - 16.0 * (t / 4.0) + 5.0 * np.sin(2.0 * np.pi * 5.5 * t)
        sig_cry = _synth_harmonic_voice(t, f0_cry, env_cry, bright=False)
        sig_cry += rng.normal(0.0, 0.0015, len(t)) + (env_cry > 0.01) * rng.normal(0.0, 0.008, len(t))

        res_cry = analyze_vocal_affect(audio_bytes=_float_to_wav_bytes(sig_cry, self.sr))
        self.assertTrue(res_cry["is_reliable"])
        self.assertEqual(res_cry["acoustic_profile"], "SAD")


if __name__ == "__main__":
    unittest.main()
