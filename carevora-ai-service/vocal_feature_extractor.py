"""
CAREVORA Shared Real-Audio Acoustic Feature Extractor
====================================================
Deterministic NumPy + SciPy + stdlib WAV preprocessing & acoustic feature extraction
used identically during offline RAVDESS training and live microphone inference.

Preserves complete independence from the legacy 30-dim synthetic PCA pipeline
(`data/vocal/` and `carevora_vocal_model.joblib`).
"""

import io
import math
import wave
from math import gcd
from typing import Any, Dict, List, Optional, Tuple

import numpy as np
from scipy.fft import dct
from scipy.signal import resample_poly

TARGET_SAMPLE_RATE = 16000
N_MELS = 40
N_MFCC = 20
N_MEL_BANDS = 10
N_CONTRAST_BANDS = 6

FEATURE_NAMES: List[str] = (
    [f"mfcc_mean_{i}" for i in range(N_MFCC)]
    + [f"mfcc_std_{i}" for i in range(N_MFCC)]
    + [f"mfcc_p25_{i}" for i in range(N_MFCC)]
    + [f"mfcc_p75_{i}" for i in range(N_MFCC)]
    + [f"dmfcc_std_{i}" for i in range(N_MFCC)]
    + [f"d2mfcc_std_{i}" for i in range(N_MFCC)]
    + [f"mel_band_mean_{i}" for i in range(N_MEL_BANDS)]
    + [f"mel_band_std_{i}" for i in range(N_MEL_BANDS)]
    + [f"contrast_mean_{i}" for i in range(N_CONTRAST_BANDS)]
    + [f"contrast_std_{i}" for i in range(N_CONTRAST_BANDS)]
    + [
        "f0_mean_hz",
        "f0_median_hz",
        "f0_iqr_semitones",
        "f0_range_semitones",
        "f0_cv",
        "f0_jitter",
        "f0_slope_hz_per_sec",
        "harmonicity_mean",
        "harmonicity_std",
        "spectral_centroid_mean_hz",
        "spectral_centroid_std_hz",
        "spectral_bandwidth_mean_hz",
        "spectral_rolloff85_mean_hz",
        "spectral_flatness_mean",
        "spectral_flux_mean",
        "high_freq_ratio_mean",
        "zcr_mean",
        "zcr_std",
        "rms_log10_mean",
        "rms_cv",
        "rms_db_range",
        "crest_factor",
        "burst_rate_hz",
        "mean_burst_duration_ms",
        "voiced_ratio",
    ]
)


def decode_wav_or_pcm(audio_bytes: bytes) -> Tuple[np.ndarray, int, str]:
    """Decodes RIFF WAV (8/16/32-bit PCM, mono/multi-channel) or raw int8 PCM into [-1, 1] mono float64."""
    if len(audio_bytes) >= 12 and audio_bytes[:4] == b"RIFF" and audio_bytes[8:12] == b"WAVE":
        with wave.open(io.BytesIO(audio_bytes), "rb") as wf:
            n_channels = wf.getnchannels()
            sampwidth = wf.getsampwidth()
            sample_rate = wf.getframerate() or TARGET_SAMPLE_RATE
            n_frames = wf.getnframes()
            raw = wf.readframes(n_frames)

        if sampwidth == 1:
            arr = (np.frombuffer(raw, dtype=np.uint8).astype(np.float64) - 128.0) / 128.0
        elif sampwidth == 2:
            arr = np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768.0
        elif sampwidth == 4:
            arr = np.frombuffer(raw, dtype="<i4").astype(np.float64) / 2147483648.0
        else:
            raise ValueError(f"Unsupported WAV sample width: {sampwidth} bytes")

        if n_channels > 1:
            usable = (len(arr) // n_channels) * n_channels
            arr = arr[:usable].reshape(-1, n_channels).mean(axis=1)
        return np.clip(arr, -1.0, 1.0), int(sample_rate), "wav_pcm"

    samples = np.frombuffer(
        audio_bytes[: min(len(audio_bytes), TARGET_SAMPLE_RATE * 30)],
        dtype=np.int8,
    ).astype(np.float64) / 128.0
    return np.clip(samples, -1.0, 1.0), TARGET_SAMPLE_RATE, "raw_pcm"


def preprocess_waveform(samples: np.ndarray, sample_rate: int) -> Tuple[np.ndarray, int]:
    """Resamples to 16 kHz mono and removes DC offset."""
    if samples is None or len(samples) == 0 or sample_rate <= 0:
        return np.zeros(0, dtype=np.float64), TARGET_SAMPLE_RATE

    y = np.asarray(samples, dtype=np.float64)
    y = np.nan_to_num(y, nan=0.0, posinf=1.0, neginf=-1.0)
    y = y - float(np.mean(y))

    if sample_rate != TARGET_SAMPLE_RATE:
        g = gcd(int(TARGET_SAMPLE_RATE), int(sample_rate))
        up = int(TARGET_SAMPLE_RATE) // g
        down = int(sample_rate) // g
        y = resample_poly(y, up, down).astype(np.float64)

    return np.clip(y, -1.0, 1.0), TARGET_SAMPLE_RATE


def _hz_to_mel(hz: np.ndarray) -> np.ndarray:
    return 2595.0 * np.log10(1.0 + hz / 700.0)


def _mel_to_hz(mel: np.ndarray) -> np.ndarray:
    return 700.0 * (10.0 ** (mel / 2595.0) - 1.0)


_MEL_FB_CACHE: Dict[Tuple[int, int, int], np.ndarray] = {}


def _get_mel_filterbank(sr: int = TARGET_SAMPLE_RATE, n_fft: int = 512, n_mels: int = N_MELS) -> np.ndarray:
    key = (sr, n_fft, n_mels)
    if key in _MEL_FB_CACHE:
        return _MEL_FB_CACHE[key]

    f_min = 60.0
    f_max = min(7600.0, sr * 0.48)
    mel_points = np.linspace(
        _hz_to_mel(np.array([f_min]))[0],
        _hz_to_mel(np.array([f_max]))[0],
        n_mels + 2,
    )
    hz_points = _mel_to_hz(mel_points)
    bins = np.floor((n_fft + 1) * hz_points / sr).astype(int)

    fb = np.zeros((n_mels, n_fft // 2 + 1), dtype=np.float64)
    for m in range(1, n_mels + 1):
        f_left, f_center, f_right = bins[m - 1], bins[m], bins[m + 1]
        if f_center > f_left:
            for k in range(f_left, f_center):
                fb[m - 1, k] = (k - f_left) / float(f_center - f_left)
        if f_right > f_center:
            for k in range(f_center, f_right):
                fb[m - 1, k] = (f_right - k) / float(f_right - f_center)

    enorm = 2.0 / np.maximum(hz_points[2 : n_mels + 2] - hz_points[:n_mels], 1.0)
    fb *= enorm[:, np.newaxis]
    _MEL_FB_CACHE[key] = fb
    return fb


def _estimate_f0_autocorr(frame: np.ndarray, sr: int) -> Tuple[float, float]:
    n = len(frame)
    if n < 64:
        return 0.0, 0.0
    centered = frame - float(np.mean(frame))
    rms = float(np.sqrt(np.mean(centered * centered)))
    if rms <= 0.0015:
        return 0.0, 0.0

    min_lag = max(2, int(math.floor(sr / 420.0)))
    max_lag = min(n // 2, int(math.ceil(sr / 75.0)))
    if max_lag <= min_lag:
        return 0.0, 0.0

    fft_size = 1 << (2 * n - 1).bit_length()
    spec = np.fft.rfft(centered, n=fft_size)
    acf = np.fft.irfft(spec * np.conj(spec), n=fft_size)[:n]

    sq = centered * centered
    csum = np.concatenate(([0.0], np.cumsum(sq)))
    lags = np.arange(min_lag, max_lag + 1)
    e1 = csum[n - lags]
    e2 = csum[n] - csum[lags]
    denom = np.sqrt(np.maximum(e1 * e2, 1e-18))
    corr = acf[lags] / denom

    global_max = float(np.max(corr))
    if global_max <= 0.20:
        return 0.0, float(np.clip(global_max, 0.0, 1.0))

    thresh = global_max * 0.85
    best_idx = int(np.argmax(corr))
    for k in range(1, len(corr) - 1):
        if corr[k] >= thresh and corr[k] >= corr[k - 1] and corr[k] >= corr[k + 1]:
            best_idx = k
            break

    best_lag = int(lags[best_idx])
    return float(sr) / float(best_lag), float(np.clip(global_max, 0.0, 1.0))


def _compute_spectral_contrast(mag_spec: np.ndarray, freqs: np.ndarray) -> Tuple[np.ndarray, np.ndarray]:
    """Computes peak-to-valley log energy ratio across 6 sub-bands (75 Hz to 6400 Hz)."""
    edges = [75.0, 150.0, 300.0, 600.0, 1200.0, 2400.0, 6400.0]
    means = np.zeros(N_CONTRAST_BANDS, dtype=np.float64)
    stds = np.zeros(N_CONTRAST_BANDS, dtype=np.float64)
    for b in range(N_CONTRAST_BANDS):
        mask = (freqs >= edges[b]) & (freqs < edges[b + 1])
        sub = mag_spec[:, mask]
        if sub.shape[1] >= 2:
            peaks = np.percentile(sub, 90, axis=1)
            valleys = np.percentile(sub, 10, axis=1)
            diff = np.log1p(peaks) - np.log1p(valleys)
            means[b] = float(np.mean(diff))
            stds[b] = float(np.std(diff))
    return means, stds


def extract_features_from_waveform(samples: np.ndarray, sample_rate: int) -> Optional[Tuple[np.ndarray, Dict[str, float]]]:
    """
    Extracts aligned 177-dim ML feature vector + summary dict from mono waveform.
    Returns (feature_vector, summary_dict) or None if buffer has zero usable vocal frames.
    """
    y, sr = preprocess_waveform(samples, sample_rate)
    if len(y) < 512:
        return None

    win_len = 512   # 32 ms at 16 kHz
    hop_len = 160   # 10 ms hop at 16 kHz
    n_fft = 512
    hop_sec = hop_len / float(sr)

    if len(y) < win_len:
        padded = np.zeros(win_len, dtype=np.float64)
        padded[: len(y)] = y
        y = padded

    n_frames = 1 + (len(y) - win_len) // hop_len
    raw_frames_mat = np.lib.stride_tricks.sliding_window_view(y, win_len)[::hop_len][:n_frames]
    raw_rms_arr = np.sqrt(np.mean(raw_frames_mat * raw_frames_mat, axis=1))
    if float(np.max(raw_rms_arr)) <= 0.0012:
        return None

    # Loudness-invariant active speech normalization so close-mic vs far-mic gain
    # does not skew vocal emotion predictions toward ANG or SAD
    raw_peak = float(np.percentile(raw_rms_arr, 95))
    raw_active = raw_rms_arr[raw_rms_arr >= max(0.0025, raw_peak * 0.18)]
    raw_active_rms = float(np.mean(raw_active)) if len(raw_active) > 0 else float(np.mean(raw_rms_arr))
    norm_gain = float(np.clip(0.08 / max(raw_active_rms, 1e-4), 0.15, 25.0))
    y = np.clip(y * norm_gain, -1.0, 1.0)
    frames_mat = np.lib.stride_tricks.sliding_window_view(y, win_len)[::hop_len][:n_frames]
    rms_arr = np.sqrt(np.mean(frames_mat * frames_mat, axis=1))

    signs = frames_mat >= 0.0
    zcr_arr = np.sum(signs[:, 1:] != signs[:, :-1], axis=1) / float(win_len - 1)

    hann = np.hanning(win_len)
    spec = np.fft.rfft(frames_mat * hann[np.newaxis, :], n=n_fft, axis=1)
    power = (np.abs(spec) ** 2) + 1e-12
    freqs = np.fft.rfftfreq(n_fft, d=1.0 / sr)
    band_mask = (freqs >= 75.0) & (freqs <= 6500.0)
    high_mask = band_mask & (freqs >= 1500.0)
    band_freqs = freqs[band_mask]

    band_pow = power[:, band_mask]
    band_mag = np.sqrt(band_pow)
    total_pow = np.sum(band_pow, axis=1)
    total_mag = np.maximum(np.sum(band_mag, axis=1), 1e-12)
    centroid_arr = np.sum(band_mag * band_freqs[np.newaxis, :], axis=1) / total_mag
    bw_arr = np.sqrt(
        np.sum(band_mag * ((band_freqs[np.newaxis, :] - centroid_arr[:, np.newaxis]) ** 2), axis=1)
        / total_mag
    )
    geo_mean = np.exp(np.mean(np.log(band_pow), axis=1))
    arith_mean = np.mean(band_pow, axis=1)
    flatness_arr = np.clip(geo_mean / np.maximum(arith_mean, 1e-12), 0.0, 1.0)
    high_ratio_arr = np.clip(np.sum(power[:, high_mask], axis=1) / np.maximum(total_pow, 1e-12), 0.0, 1.0)

    # Spectral rolloff (85% cumulative energy frequency)
    cum_pow = np.cumsum(band_pow, axis=1)
    rolloff_thresh = 0.85 * cum_pow[:, -1:]
    rolloff_idx = np.argmax(cum_pow >= rolloff_thresh, axis=1)
    rolloff_arr = band_freqs[rolloff_idx]

    # Adaptive voice activity detection covering both quiet studio sadness and loud bursts
    peak_rms_global = float(np.percentile(rms_arr, 95))
    quiet_or_flat = rms_arr[(flatness_arr > 0.58) | (rms_arr <= max(0.002, peak_rms_global * 0.10))]
    if len(quiet_or_flat) > 0:
        est_floor = max(0.0008, float(np.percentile(quiet_or_flat, 25)))
    else:
        est_floor = max(0.0008, float(np.percentile(rms_arr, 10)) * 0.5)
    active_thresh = max(0.0020, est_floor * 1.8, peak_rms_global * 0.08)

    f0_arr = np.zeros(n_frames, dtype=np.float64)
    harm_arr = np.zeros(n_frames, dtype=np.float64)
    cand_indices = np.where((rms_arr >= active_thresh * 0.65) & (flatness_arr <= 0.72))[0]
    for idx in cand_indices:
        f0_v, h_v = _estimate_f0_autocorr(frames_mat[idx], sr)
        f0_arr[idx] = f0_v
        harm_arr[idx] = h_v

    voiced_mask = (rms_arr >= active_thresh) & ((harm_arr >= 0.24) | (flatness_arr <= 0.55))
    voiced_indices = np.where(voiced_mask)[0]
    if len(voiced_indices) < 8:
        # Fallback to top energetic non-flat frames so soft emotional clips are never dropped
        soft_mask = (rms_arr >= max(0.0015, peak_rms_global * 0.06)) & (flatness_arr <= 0.58)
        voiced_indices = np.where(soft_mask)[0]
        voiced_mask = soft_mask

    if len(voiced_indices) == 0:
        return None

    # Pre-emphasized waveform for crisp formant/Mel/MFCC extraction
    y_pre = np.append(y[0], y[1:] - 0.97 * y[:-1])
    pre_frames = np.lib.stride_tricks.sliding_window_view(y_pre, win_len)[::hop_len][:n_frames]
    voiced_pre = pre_frames[voiced_indices]
    pre_rms_level = float(np.sqrt(np.mean(voiced_pre * voiced_pre)))
    voiced_pre_norm = voiced_pre * (0.10 / max(pre_rms_level, 1e-6))

    norm_spec = np.fft.rfft(voiced_pre_norm * hann[np.newaxis, :], n=n_fft, axis=1)
    norm_mag = np.abs(norm_spec)
    norm_pow = (norm_mag ** 2) + 1e-12

    # Spectral flux & spectral contrast on pre-emphasized normalized active speech
    if len(norm_mag) >= 2:
        norm_mag_unit = norm_mag / np.maximum(np.linalg.norm(norm_mag, axis=1, keepdims=True), 1e-8)
        flux_mean = float(np.mean(np.sqrt(np.sum(np.diff(norm_mag_unit, axis=0) ** 2, axis=1))))
    else:
        flux_mean = 0.0
    contrast_means, contrast_stds = _compute_spectral_contrast(norm_mag, freqs)

    fb = _get_mel_filterbank(sr, n_fft, N_MELS)
    mel_energies = np.maximum(norm_pow @ fb.T, 1e-10)
    log_mel = np.log(mel_energies)

    mfccs = dct(log_mel, type=2, axis=1, norm="ortho")[:, :N_MFCC]
    mfcc_means = np.mean(mfccs, axis=0)
    mfcc_stds = np.std(mfccs, axis=0)
    mfcc_p25 = np.percentile(mfccs, 25, axis=0)
    mfcc_p75 = np.percentile(mfccs, 75, axis=0)

    if len(mfccs) >= 4:
        dmfcc = np.diff(mfccs, axis=0)
        dmfcc_stds = np.std(dmfcc, axis=0)
        d2mfcc = np.diff(dmfcc, axis=0)
        d2mfcc_stds = np.std(d2mfcc, axis=0)
    else:
        dmfcc_stds = np.zeros(N_MFCC, dtype=np.float64)
        d2mfcc_stds = np.zeros(N_MFCC, dtype=np.float64)

    log_mel_bands = log_mel.reshape(log_mel.shape[0], N_MEL_BANDS, N_MELS // N_MEL_BANDS).mean(axis=2)
    mel_band_means = np.mean(log_mel_bands, axis=0)
    mel_band_stds = np.std(log_mel_bands, axis=0)

    # Prosody summary including speaker-gender-invariant semitone spread
    v_f0_idx = voiced_indices[(f0_arr[voiced_indices] >= 75.0) & (f0_arr[voiced_indices] <= 420.0)]
    if len(v_f0_idx) > 0:
        vf0 = f0_arr[v_f0_idx]
        vts = v_f0_idx.astype(np.float64) * hop_sec
        f0_mean = float(np.mean(vf0))
        f0_median = float(np.median(vf0))
        semis = 12.0 * np.log2(np.maximum(vf0, 50.0) / max(f0_median, 50.0))
        f0_iqr_st = float(np.percentile(semis, 75) - np.percentile(semis, 25))
        f0_range_st = float(np.percentile(semis, 90) - np.percentile(semis, 10))
        f0_cv = float(np.std(vf0)) / max(f0_mean, 1.0)
        if len(vf0) >= 2:
            f0_jitter = float(np.mean(np.abs(np.diff(vf0)))) / max(f0_mean, 1.0)
            t_mean = float(np.mean(vts))
            den = float(np.sum((vts - t_mean) ** 2))
            f0_slope = float(np.sum((vts - t_mean) * (vf0 - f0_mean)) / den) if den > 1e-6 else 0.0
        else:
            f0_jitter, f0_slope = 0.0, 0.0
    else:
        f0_mean = f0_median = f0_iqr_st = f0_range_st = f0_cv = f0_jitter = f0_slope = 0.0

    v_rms = rms_arr[voiced_indices]
    rms_mean = float(np.mean(v_rms))
    rms_log10 = float(math.log10(max(rms_mean, 1e-5)))
    rms_cv = float(np.std(v_rms) / max(rms_mean, 1e-6))
    rms_db = 20.0 * np.log10(np.maximum(v_rms, 1e-5))
    rms_db_range = float(np.percentile(rms_db, 90) - np.percentile(rms_db, 10))
    v_samples_active = frames_mat[voiced_indices]
    crest_factor = float(np.max(np.abs(v_samples_active)) / max(rms_mean, 1e-6))

    harm_mean = float(np.mean(harm_arr[voiced_indices]))
    harm_std = float(np.std(harm_arr[voiced_indices]))
    centroid_mean = float(np.mean(centroid_arr[voiced_indices]))
    centroid_std = float(np.std(centroid_arr[voiced_indices]))
    bw_mean = float(np.mean(bw_arr[voiced_indices]))
    rolloff_mean = float(np.mean(rolloff_arr[voiced_indices]))
    flatness_mean = float(np.mean(flatness_arr[voiced_indices]))
    high_ratio_mean = float(np.mean(high_ratio_arr[voiced_indices]))
    zcr_mean = float(np.mean(zcr_arr[voiced_indices]))
    zcr_std = float(np.std(zcr_arr[voiced_indices]))
    voiced_ratio = float(len(voiced_indices) / float(n_frames))
    total_dur = max(len(y) / float(sr), n_frames * hop_sec)

    peak_rms = float(np.max(v_rms))
    burst_on = max(active_thresh, peak_rms * 0.42)
    burst_off = max(active_thresh * 0.75, peak_rms * 0.25)
    burst_count = 0
    in_burst = False
    cur_start = 0
    burst_durs = []
    for i in range(n_frames):
        v = bool(voiced_mask[i])
        r = float(rms_arr[i])
        if not in_burst and v and r >= burst_on:
            in_burst = True
            cur_start = i
            burst_count += 1
        elif in_burst and ((not v) or r < burst_off):
            in_burst = False
            burst_durs.append(max(hop_sec * 1000.0, (i - cur_start) * hop_sec * 1000.0))
    if in_burst:
        burst_durs.append(max(hop_sec * 1000.0, (n_frames - cur_start) * hop_sec * 1000.0))

    mean_burst_dur = float(np.mean(burst_durs)) if burst_durs else 0.0
    burst_rate_hz = (burst_count / total_dur) if total_dur > 0.2 else 0.0

    scalar_vec = np.array(
        [
            f0_mean,
            f0_median,
            f0_iqr_st,
            f0_range_st,
            f0_cv,
            f0_jitter,
            f0_slope,
            harm_mean,
            harm_std,
            centroid_mean,
            centroid_std,
            bw_mean,
            rolloff_mean,
            flatness_mean,
            flux_mean,
            high_ratio_mean,
            zcr_mean,
            zcr_std,
            rms_log10,
            rms_cv,
            rms_db_range,
            crest_factor,
            burst_rate_hz,
            mean_burst_dur,
            voiced_ratio,
        ],
        dtype=np.float64,
    )

    feature_vector = np.concatenate(
        [
            mfcc_means,
            mfcc_stds,
            mfcc_p25,
            mfcc_p75,
            dmfcc_stds,
            d2mfcc_stds,
            mel_band_means,
            mel_band_stds,
            contrast_means,
            contrast_stds,
            scalar_vec,
        ]
    ).astype(np.float64)
    feature_vector = np.nan_to_num(feature_vector, nan=0.0, posinf=0.0, neginf=0.0)

    summary = {
        "duration_sec": round(total_dur, 3),
        "voiced_duration_sec": round(len(voiced_indices) * hop_sec, 3),
        "voiced_ratio": round(voiced_ratio, 3),
        "rms_mean": round(raw_active_rms, 5),
        "rms_cv": round(rms_cv, 3),
        "harmonicity_mean": round(harm_mean, 3),
        "spectral_flatness_mean": round(flatness_mean, 3),
        "f0_mean_hz": round(f0_mean, 1),
        "f0_cv": round(f0_cv, 4),
        "f0_jitter": round(f0_jitter, 4),
        "f0_slope_hz_per_sec": round(f0_slope, 2),
        "spectral_centroid_mean_hz": round(centroid_mean, 1),
        "burst_count": int(burst_count),
        "burst_rate_hz": round(burst_rate_hz, 2),
        "mean_burst_duration_ms": round(mean_burst_dur, 1),
    }
    return feature_vector, summary


def extract_features_from_file(wav_path: str) -> Optional[Tuple[np.ndarray, Dict[str, float]]]:
    with open(wav_path, "rb") as f:
        raw = f.read()
    samples, sr, _ = decode_wav_or_pcm(raw)
    return extract_features_from_waveform(samples, sr)


_SPEAKER_MFCC_WEIGHTS = np.sqrt(np.arange(2, 16, dtype=np.float64))


def extract_speaker_embedding_from_feature_vector(
    feature_vector: np.ndarray,
    summary: Optional[Dict[str, float]] = None,
) -> Optional[Dict[str, Any]]:
    """
    Extracts an emotion-tolerant speaker voiceprint profile from the 177-dim real-audio vector:
    - 14-dim L2-normalized liftered formant MFCC baseline (0.5 * (p25 + p75) across c2..c15)
    - Median vocal pitch baseline (Hz) and mean RMS energy
    """
    if feature_vector is None or len(feature_vector) < 160:
        return None
    mfcc_med = 0.5 * (feature_vector[42:56] + feature_vector[62:76]) * _SPEAKER_MFCC_WEIGHTS
    norm = float(np.linalg.norm(mfcc_med))
    if norm < 1e-8:
        return None
    emb = (mfcc_med / norm).astype(np.float64)
    src_summary = summary or {}
    return {
        "embedding": [round(float(v), 6) for v in emb],
        "f0_median_hz": round(float(feature_vector[153]), 2),
        "rms_mean": round(float(src_summary.get("rms_mean", 0.0) or 0.0), 5),
        "voiced_duration_sec": round(float(src_summary.get("voiced_duration_sec", 0.0) or 0.0), 3),
    }


def verify_speaker_against_profile(
    feature_vector: np.ndarray,
    summary: Dict[str, float],
    enrolled_profile: Dict[str, Any],
    threshold: float = 0.62,
) -> Dict[str, Any]:
    """
    Compares current speech against an enrolled elder speaker profile.
    Tolerates emotional pitch swings (+/- 6.5 semitones cleanly, soft rolloff above)
    while rejecting distinct speakers and far-field background voices.
    """
    cur_prof = extract_speaker_embedding_from_feature_vector(feature_vector, summary)
    base_raw = enrolled_profile.get("embedding") if isinstance(enrolled_profile, dict) else None
    if cur_prof is None or not base_raw or len(base_raw) != len(cur_prof["embedding"]):
        return {
            "verified": False,
            "similarity": 0.0,
            "threshold": threshold,
            "reason": "Insufficient vocal contour to verify speaker identity.",
        }

    cur_emb = np.asarray(cur_prof["embedding"], dtype=np.float64)
    base_emb = np.asarray(base_raw, dtype=np.float64)
    base_norm = float(np.linalg.norm(base_emb))
    if base_norm < 1e-8:
        return {
            "verified": False,
            "similarity": 0.0,
            "threshold": threshold,
            "reason": "Invalid baseline speaker profile.",
        }
    base_emb = base_emb / base_norm

    sim = float(np.clip(np.dot(cur_emb, base_emb), -1.0, 1.0))

    # Strict close-mic vs far-field background speech loudness ratio guard
    base_rms = float(enrolled_profile.get("rms_mean", 0.0) or 0.0)
    cur_rms = float(summary.get("rms_mean", cur_prof.get("rms_mean", 0.0)) or 0.0)
    if base_rms >= 0.020 and cur_rms < (base_rms * 0.20):
        return {
            "verified": False,
            "similarity": round(float(sim * 0.70), 3),
            "threshold": float(threshold),
            "reason": "Background voice detected / Ignored (distant low-energy sound compared to enrolled elder baseline).",
        }

    # Pitch proximity guard (emotional speech shifts stay within +/- 10.5 semitones; distinct gender/age shifts diverge)
    base_f0 = float(enrolled_profile.get("f0_median_hz", 0.0) or 0.0)
    cur_f0 = float(cur_prof.get("f0_median_hz", 0.0) or 0.0)
    if base_f0 > 40.0 and cur_f0 > 40.0:
        semitones = abs(12.0 * math.log2(cur_f0 / base_f0))
        if semitones > 10.5:
            sim *= max(0.65, 1.0 - 0.045 * (semitones - 10.5))

    verified = sim >= threshold
    return {
        "verified": bool(verified),
        "similarity": round(float(sim), 3),
        "threshold": float(threshold),
        "reason": (
            "Voice matched enrolled elder profile."
            if verified
            else "Background voice detected / Ignored (speaker differs from enrolled elder baseline)."
        ),
    }
