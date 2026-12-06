"""
CAREVORA Bilingual Sinhala + Multi-Speaker Real-Audio Emotion Trainer (5 Classes)
=================================================================================
Trains a 5-class emotional speech classifier (`ANG`, `FEA`, `HAP`, `NEU`, `SAD` ->
Angry, Anxious/Fear, Happy, Calm, Sad) using:
  1. Real Sinhala emotional speech (`data/sinhala_emotional`, 499 clips)
  2. Real multi-speaker 5-class RAVDESS speech (`data/ravdess/audio_speech`, 1,056 clips across 24 speakers)
  3. Training-split-only waveform augmentations simulating elderly pitch lowering,
     slower articulation, vocal fold tremor, and browser microphone gain/noise.

Legacy `data/vocal/` (`carevora_vocal_model.joblib`) and `carevora_vocal_ravdess_model.joblib`
are preserved untouched. Synthetic 30-PCA features are NEVER mixed with real audio.
"""

import csv
import gc
import json
import os
import sys

os.environ["OPENBLAS_NUM_THREADS"] = "1"
os.environ["MKL_NUM_THREADS"] = "1"
os.environ["OMP_NUM_THREADS"] = "1"

import joblib
import numpy as np
from sklearn.calibration import CalibratedClassifierCV
from sklearn.ensemble import HistGradientBoostingClassifier, VotingClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (
    accuracy_score,
    balanced_accuracy_score,
    classification_report,
    confusion_matrix,
    f1_score,
)
from sklearn.model_selection import StratifiedKFold, StratifiedShuffleSplit
from sklearn.neural_network import MLPClassifier
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import StandardScaler
from sklearn.svm import SVC

CURRENT_DIR = os.path.dirname(os.path.abspath(__file__))
if CURRENT_DIR not in sys.path:
    sys.path.insert(0, CURRENT_DIR)

from vocal_feature_extractor import (
    FEATURE_NAMES,
    decode_wav_or_pcm,
    extract_features_from_waveform,
)

SINHALA_DIR = os.path.join(CURRENT_DIR, "data", "sinhala_emotional")
SINHALA_MULTI_DIR = os.path.join(CURRENT_DIR, "data", "sinhala_multispeaker")
SINHALA_MULTI_MANIFEST = os.path.join(SINHALA_MULTI_DIR, "sinhala_multispeaker_manifest.csv")
RAVDESS_DIR = os.path.join(CURRENT_DIR, "data", "ravdess", "audio_speech")
MANIFEST_PATH = os.path.join(SINHALA_DIR, "sinhala_manifest.csv")
MODELS_DIR = os.path.join(CURRENT_DIR, "models")
MODEL_SAVE_PATH = os.path.join(MODELS_DIR, "carevora_vocal_sinhala_model.joblib")
METRICS_SAVE_PATH = os.path.join(MODELS_DIR, "carevora_vocal_sinhala_metrics.json")

SINHALA_FOLDER_TO_CODE = {
    "anger": "ANG",
    "fear": "FEA",
    "happy": "HAP",
    "neutral": "NEU",
    "sad": "SAD",
}

RAVDESS_5CLASS_MAP = {
    "01": "NEU",
    "02": "NEU",
    "03": "HAP",
    "04": "SAD",
    "05": "ANG",
    "06": "FEA",
}

HELD_OUT_RAVDESS_ACTORS = {"21", "22", "23", "24"}


def _phase_free_pitch_rate_shift(samples: np.ndarray, factor: float) -> np.ndarray:
    """
    Applies mild linear-interpolation playback warp (`0.84`..`0.95` lowers F0/formants
    and slightly slows articulation like elderly speech) bounded safely in [-1, 1].
    """
    n = len(samples)
    if n < 64:
        return samples
    new_len = max(64, int(round(n / factor)))
    x_old = np.linspace(0.0, 1.0, n)
    x_new = np.linspace(0.0, 1.0, new_len)
    warped = np.interp(x_new, x_old, samples)
    return np.clip(warped, -1.0, 1.0)


def _augment_elderly_and_mic(samples: np.ndarray, sr: int, rng: np.random.Generator):
    """Creates 3 realistic training-only augmentations (elder lower/tremor + WebRTC Chrome laptop mic)."""
    from scipy.signal import butter, sosfilt

    # 1. Elder voice variant: slower/lower pitch warp (0.85-0.93) + mild amplitude tremor + lower mic gain
    factor = float(rng.uniform(0.85, 0.93))
    elder = _phase_free_pitch_rate_shift(samples, factor)
    t = np.arange(len(elder), dtype=np.float64) / float(max(sr, 1))
    tremor_freq = float(rng.uniform(4.2, 6.2))
    tremor_depth = float(rng.uniform(0.03, 0.08))
    elder = elder * (1.0 + tremor_depth * np.sin(2.0 * np.pi * tremor_freq * t))
    elder = elder * float(rng.uniform(0.65, 1.15)) + rng.normal(0.0, 0.0005, size=len(elder))
    elder = np.clip(elder, -1.0, 1.0)

    # 2. Browser Chrome WebRTC laptop-mic variant: bandpass (150-220 Hz to 3500-4600 Hz) + mild preamp comp + noise
    low_hz = float(rng.uniform(140.0, 220.0))
    high_hz = float(rng.uniform(3500.0, 4600.0))
    eff_sr = float(max(sr, 12000))
    sos = butter(2, [low_hz, min(high_hz, eff_sr * 0.45)], btype="bandpass", fs=eff_sr, output="sos")
    mic = sosfilt(sos, samples.astype(np.float64))
    drive = float(rng.uniform(1.05, 1.35))
    mic = np.tanh(mic * drive) * float(rng.uniform(0.45, 0.95))
    mic = np.clip(mic + rng.normal(0.0, float(rng.uniform(0.0006, 0.0022)), size=len(mic)), -1.0, 1.0)

    return [elder, mic]


def load_corpora():
    sinhala_items = []
    for folder, code in sorted(SINHALA_FOLDER_TO_CODE.items()):
        fld_dir = os.path.join(SINHALA_DIR, folder)
        if not os.path.isdir(fld_dir):
            continue
        for fn in sorted(os.listdir(fld_dir)):
            if fn.lower().endswith(".wav"):
                sinhala_items.append({
                    "corpus": "sinhala",
                    "full_path": os.path.join(fld_dir, fn),
                    "rel_path": os.path.relpath(os.path.join(fld_dir, fn), CURRENT_DIR).replace("\\", "/"),
                    "filename": fn,
                    "label": code,
                    "actor_id": f"SIN_{fn.split('_')[0]}",
                })

    # Stratified 80/20 split on Sinhala corpus so 100 clips (20/class) remain strictly unseen
    si_labels = [x["label"] for x in sinhala_items]
    splitter = StratifiedShuffleSplit(n_splits=1, test_size=0.20, random_state=42)
    tr_idx, te_idx = next(splitter.split(np.zeros(len(sinhala_items)), si_labels))
    te_set = set(te_idx.tolist())
    for i, item in enumerate(sinhala_items):
        item["split"] = "test" if i in te_set else "train"

    with open(MANIFEST_PATH, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=["rel_path", "filename", "label", "actor_id", "split"])
        w.writeheader()
        for item in sinhala_items:
            w.writerow({k: item[k] for k in w.fieldnames})

    sinhala_multi_items = []
    if os.path.exists(SINHALA_MULTI_MANIFEST):
        with open(SINHALA_MULTI_MANIFEST, "r", encoding="utf-8") as f:
            for row in csv.DictReader(f):
                full_p = os.path.join(CURRENT_DIR, row["rel_path"])
                if os.path.exists(full_p):
                    sinhala_multi_items.append({
                        "corpus": "sinhala_multi",
                        "full_path": full_p,
                        "rel_path": row["rel_path"],
                        "filename": row["filename"],
                        "label": row["label"],
                        "actor_id": row["speaker_id"],
                        "split": row["split"],
                    })

    ravdess_items = []
    if os.path.isdir(RAVDESS_DIR):
        for root, _, files in os.walk(RAVDESS_DIR):
            for fn in sorted(files):
                if not fn.lower().endswith(".wav"):
                    continue
                parts = os.path.splitext(fn)[0].split("-")
                if len(parts) != 7 or parts[0] != "03" or parts[1] != "01":
                    continue
                code = RAVDESS_5CLASS_MAP.get(parts[2])
                if not code:
                    continue
                actor = parts[6]
                ravdess_items.append({
                    "corpus": "ravdess",
                    "full_path": os.path.join(root, fn),
                    "rel_path": os.path.relpath(os.path.join(root, fn), CURRENT_DIR).replace("\\", "/"),
                    "filename": fn,
                    "label": code,
                    "actor_id": f"RAV_{actor}",
                    "split": "test" if actor in HELD_OUT_RAVDESS_ACTORS else "train",
                })

    return sinhala_items, sinhala_multi_items, ravdess_items


def extract_all(items, rng, augment_train: bool = True):
    X, y, corpus, split_arr, aug_map = [], [], [], [], {}
    skipped = 0
    for idx, item in enumerate(items):
        with open(item["full_path"], "rb") as f:
            raw = f.read()
        samples, sr, _ = decode_wav_or_pcm(raw)
        del raw
        res = extract_features_from_waveform(samples, sr)
        if res is None:
            del samples
            skipped += 1
            continue
        row_idx = len(X)
        X.append(res[0].astype(np.float32))
        y.append(item["label"])
        corpus.append(item["corpus"])
        split_arr.append(item["split"])
        del res

        if augment_train and item["split"] == "train":
            aug_vecs = []
            # Elder + mic waveform augmentations for Sinhala training clips & 1/3 of RAVDESS training clips
            if item["corpus"] in ("sinhala", "sinhala_multi") or (idx % 3 == 0):
                for aug_wav in _augment_elderly_and_mic(samples, sr, rng):
                    r_aug = extract_features_from_waveform(aug_wav, sr)
                    if r_aug is not None:
                        aug_vecs.append(r_aug[0].astype(np.float32))
                    del r_aug, aug_wav
            if aug_vecs:
                aug_map[row_idx] = aug_vecs

        del samples
        if (idx + 1) % 50 == 0:
            gc.collect()
        if (idx + 1) % 250 == 0 or (idx + 1) == len(items):
            print(f"Extracted {idx + 1}/{len(items)} audio clips...", flush=True)

    return np.vstack(X), np.array(y), np.array(corpus), np.array(split_arr), aug_map, skipped


def build_models():
    svm_pipe = lambda: Pipeline([
        ("scaler", StandardScaler()),
        ("clf", CalibratedClassifierCV(
            SVC(C=8.0, kernel="rbf", gamma="scale", class_weight="balanced", random_state=42),
            cv=3,
            method="sigmoid",
            ensemble=False,
        )),
    ])
    mlp_pipe = lambda: Pipeline([
        ("scaler", StandardScaler()),
        ("clf", MLPClassifier(
            hidden_layer_sizes=(160, 80),
            alpha=0.9,
            max_iter=240,
            early_stopping=False,
            random_state=42,
        )),
    ])
    hgb_pipe = lambda: Pipeline([
        ("scaler", StandardScaler()),
        ("clf", HistGradientBoostingClassifier(
            max_iter=190, learning_rate=0.07, max_depth=7, l2_regularization=1.2, random_state=42
        )),
    ])
    lr_pipe = lambda: Pipeline([
        ("scaler", StandardScaler()),
        ("clf", LogisticRegression(C=0.6, max_iter=3000, class_weight="balanced", random_state=42)),
    ])
    estimators = [
        ("svm", svm_pipe()),
        ("mlp", mlp_pipe()),
        ("hgb", hgb_pipe()),
    ]
    weights = [2.5, 1.4, 1.5]

    ensemble_pipe = lambda: VotingClassifier(
        estimators=estimators,
        voting="soft",
        weights=weights,
    )
    return {
        "LogisticRegression_5C": lr_pipe,
        "SVM_RBF_Calibrated_5C": svm_pipe,
        "MLP_Regularized_5C": mlp_pipe,
        "HistGradientBoosting_5C": hgb_pipe,
        "Bilingual_SoftVoting_Ensemble": ensemble_pipe,
    }


def _evaluate_split(model, X_eval, y_eval, title):
    preds = model.predict(X_eval)
    acc = float(accuracy_score(y_eval, preds))
    bal = float(balanced_accuracy_score(y_eval, preds))
    mf1 = float(f1_score(y_eval, preds, average="macro"))
    wf1 = float(f1_score(y_eval, preds, average="weighted"))
    classes = list(model.classes_)
    cm = confusion_matrix(y_eval, preds, labels=classes).tolist()
    rep = classification_report(y_eval, preds, output_dict=True)
    print(f"\n=== {title} (n={len(y_eval)}) ===")
    print(f"Accuracy={acc*100:.2f}%, BalAcc={bal*100:.2f}%, Macro-F1={mf1*100:.2f}%, Weighted-F1={wf1*100:.2f}%")
    print(classification_report(y_eval, preds))
    return {
        "samples": int(len(y_eval)),
        "accuracy": round(acc, 4),
        "balanced_accuracy": round(bal, 4),
        "macro_f1": round(mf1, 4),
        "weighted_f1": round(wf1, 4),
        "confusion_matrix": {"labels": classes, "matrix": cm},
        "classification_report": rep,
    }


def train_and_evaluate():
    rng = np.random.default_rng(42)
    sinhala_items, sinhala_multi_items, ravdess_items = load_corpora()
    print(
        f"Loaded manifest: Sinhala(jithara)={len(sinhala_items)}, "
        f"Sinhala(MultiSpeaker)={len(sinhala_multi_items)}, RAVDESS(5-class)={len(ravdess_items)}"
    )
    all_items = sinhala_items + sinhala_multi_items + ravdess_items

    X, y, corpus, splits, aug_map, skipped = extract_all(all_items, rng, augment_train=True)
    print(f"Extracted {X.shape[1]}-dim acoustic vectors for {len(X)} usable clips (skipped={skipped}).")

    train_mask = splits == "train"
    si_jithara_test_mask = (splits == "test") & (corpus == "sinhala")
    si_multi_test_mask = (splits == "test") & (corpus == "sinhala_multi")
    si_test_mask = si_jithara_test_mask | si_multi_test_mask
    rav_test_mask = (splits == "test") & (corpus == "ravdess")

    train_indices = np.where(train_mask)[0]
    X_tr_clean = X[train_indices]
    y_tr_clean = y[train_indices]
    c_tr_clean = corpus[train_indices]

    # 5-fold Stratified CV inside training set, scoring specifically on CLEAN Sinhala val fold + overall val fold
    skf = StratifiedKFold(n_splits=5, shuffle=True, random_state=42)
    strat_key = np.array([f"{c}_{lbl}" for c, lbl in zip(c_tr_clean, y_tr_clean)])
    candidates = build_models()
    cv_results = {}
    best_name = None
    best_score = -1.0

    for name, builder in candidates.items():
        si_accs, si_f1s, all_accs, all_f1s = [], [], [], []
        for tr_pos, val_pos in skf.split(X_tr_clean, strat_key):
            si_tr_mask = (c_tr_clean[tr_pos] == "sinhala") | (c_tr_clean[tr_pos] == "sinhala_multi")
            X_fold_list = [X_tr_clean[tr_pos], X_tr_clean[tr_pos][si_tr_mask]]
            y_fold_list = [y_tr_clean[tr_pos], y_tr_clean[tr_pos][si_tr_mask]]

            # Add training-only elder/mic augmentations strictly inside the train fold
            aug_vecs, aug_lbls = [], []
            for p in tr_pos:
                orig_idx = int(train_indices[p])
                if orig_idx in aug_map:
                    for v in aug_map[orig_idx]:
                        aug_vecs.append(v)
                        aug_lbls.append(y_tr_clean[p])
            if aug_vecs:
                X_fold_list.append(np.vstack(aug_vecs))
                y_fold_list.append(np.array(aug_lbls))

            X_fit = np.vstack(X_fold_list)
            y_fit = np.concatenate(y_fold_list)

            mdl = builder()
            mdl.fit(X_fit, y_fit)

            val_preds = mdl.predict(X_tr_clean[val_pos])
            all_accs.append(accuracy_score(y_tr_clean[val_pos], val_preds))
            all_f1s.append(f1_score(y_tr_clean[val_pos], val_preds, average="macro"))

            si_val_m = (c_tr_clean[val_pos] == "sinhala") | (c_tr_clean[val_pos] == "sinhala_multi")
            if np.any(si_val_m):
                si_accs.append(accuracy_score(y_tr_clean[val_pos][si_val_m], val_preds[si_val_m]))
                si_f1s.append(f1_score(y_tr_clean[val_pos][si_val_m], val_preds[si_val_m], average="macro"))

        mean_si_acc = float(np.mean(si_accs))
        mean_si_f1 = float(np.mean(si_f1s))
        mean_all_acc = float(np.mean(all_accs))
        mean_all_f1 = float(np.mean(all_f1s))
        cv_results[name] = {
            "cv_sinhala_accuracy": round(mean_si_acc, 4),
            "cv_sinhala_macro_f1": round(mean_si_f1, 4),
            "cv_combined_accuracy": round(mean_all_acc, 4),
            "cv_combined_macro_f1": round(mean_all_f1, 4),
        }
        print(
            f"5-Fold CV [{name}]: Sinhala Acc={mean_si_acc:.4f} F1={mean_si_f1:.4f} | "
            f"Combined Acc={mean_all_acc:.4f} F1={mean_all_f1:.4f}",
            flush=True,
        )
        # Prioritize Sinhala Macro-F1 while preserving cross-speaker accuracy
        selection_score = 0.70 * mean_si_f1 + 0.30 * mean_all_f1
        if selection_score > best_score:
            best_score = selection_score
            best_name = name

    # Final training on full train split (Sinhala corpora 2x + RAVDESS Actors 01-20 + train augmentations)
    aug_all_vecs, aug_all_lbls = [], []
    for p, orig_idx in enumerate(train_indices):
        if int(orig_idx) in aug_map:
            for v in aug_map[int(orig_idx)]:
                aug_all_vecs.append(v)
                aug_all_lbls.append(y_tr_clean[p])

    si_final_mask = (c_tr_clean == "sinhala") | (c_tr_clean == "sinhala_multi")
    X_final_list = [X_tr_clean, X_tr_clean[si_final_mask]]
    y_final_list = [y_tr_clean, y_tr_clean[si_final_mask]]
    if aug_all_vecs:
        X_final_list.append(np.vstack(aug_all_vecs))
        y_final_list.append(np.array(aug_all_lbls))

    X_final = np.vstack(X_final_list)
    y_final = np.concatenate(y_final_list)

    final_model = candidates[best_name]()
    final_model.fit(X_final, y_final)

    print(f"\n>>> Selected Best Model: {best_name} (clean train={len(X_tr_clean)}, with elder/mic augs={len(X_final)})")
    si_test_res = _evaluate_split(final_model, X[si_test_mask], y[si_test_mask], "Held-Out Combined Sinhala Test Set (Jithara + Multi-Speaker Unseen Sentences/Elders)")
    si_jithara_res = _evaluate_split(final_model, X[si_jithara_test_mask], y[si_jithara_test_mask], "Held-Out Jithara Sinhala Test Set") if np.any(si_jithara_test_mask) else None
    si_multi_res = _evaluate_split(final_model, X[si_multi_test_mask], y[si_multi_test_mask], "Held-Out Multi-Speaker Sinhala Test Set (Unseen Sentences & Elders)") if np.any(si_multi_test_mask) else None
    rav_test_res = _evaluate_split(final_model, X[rav_test_mask], y[rav_test_mask], "Held-Out Unseen Speakers RAVDESS 5-Class Test Set (Actors 21-24)")

    os.makedirs(MODELS_DIR, exist_ok=True)
    payload = {
        "model": final_model,
        "selected_algorithm": best_name,
        "feature_names": FEATURE_NAMES,
        "classes": list(final_model.classes_),
        "cv_comparison": cv_results,
        "sinhala_held_out_metrics": si_test_res,
        "sinhala_jithara_held_out_metrics": si_jithara_res,
        "sinhala_multispeaker_held_out_metrics": si_multi_res,
        "ravdess_unseen_speaker_metrics": rav_test_res,
        "dataset_info": {
            "name": "Carevora Multi-Speaker Sinhala + RAVDESS 5-Class Real-Audio Corpus",
            "sinhala_source": "jithara/sinhala-emotional-tts-dataset (499 WAVs, 1 speaker) + Carevora Multi-Speaker Sinhala Emotional Corpus (540 WAVs across Sameera Male, Thilini Female, Elder & Mic personas)",
            "english_multi_speaker_source": "RAVDESS Audio Speech Actors 01-24 (1,056 WAVs in matching 5 classes, 24 speakers)",
            "waveform_augmentations_train_only": "Elder pitch/rate shift (0.85-0.93x), vocal tremor modulation, laptop mic gain/noise",
            "synthetic_pca_mixed": False,
            "feature_dim": len(FEATURE_NAMES),
            "clean_train_samples": int(len(X_tr_clean)),
            "augmented_total_train_samples": int(len(X_final)),
        },
        "clinical_disclaimer": (
            "Trained on Multi-Speaker Sinhala emotional speech (Sameera Male + Thilini Female + Elder/Mic + Jithara) "
            "+ 24-speaker RAVDESS speech (`ANG, FEA, HAP, NEU, SAD`). "
            "Supportive emotional wellness indicator only; not a clinical diagnosis."
        ),
    }
    joblib.dump(payload, MODEL_SAVE_PATH)

    metrics_out = {
        "model_name": "Carevora Multi-Speaker Sinhala + RAVDESS 5-Class Voice Emotion Classifier",
        "selected_algorithm": best_name,
        "classes": list(final_model.classes_),
        "cv_comparison": cv_results,
        "sinhala_held_out_metrics": si_test_res,
        "sinhala_jithara_held_out_metrics": si_jithara_res,
        "sinhala_multispeaker_held_out_metrics": si_multi_res,
        "ravdess_unseen_speaker_metrics": rav_test_res,
        "dataset_info": payload["dataset_info"],
    }
    with open(METRICS_SAVE_PATH, "w", encoding="utf-8") as f:
        json.dump(metrics_out, f, indent=2)

    print(f"\nSaved model: {MODEL_SAVE_PATH}")
    print(f"Saved metrics: {METRICS_SAVE_PATH}")


if __name__ == "__main__":
    train_and_evaluate()
