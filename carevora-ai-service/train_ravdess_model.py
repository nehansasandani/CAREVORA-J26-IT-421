"""
CAREVORA Real-Audio Voice Emotion Recognition Trainer (RAVDESS)
=================================================================
Trains a dedicated real-audio speech emotion classifier exclusively on real
RAVDESS WAV files (`data/ravdess/audio_speech`) using speaker-disjoint splits.

IMPORTANT: Preserves legacy `data/vocal/` and `models/carevora_vocal_model.joblib`
untouched and NEVER mixes synthetic 30-PCA features with real RAVDESS audio.
"""

import csv
import json
import os
import sys

os.environ["OPENBLAS_NUM_THREADS"] = "1"
os.environ["MKL_NUM_THREADS"] = "1"
os.environ["OMP_NUM_THREADS"] = "1"

import joblib
import numpy as np
from sklearn.calibration import CalibratedClassifierCV
from sklearn.ensemble import ExtraTreesClassifier, HistGradientBoostingClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (
    accuracy_score,
    balanced_accuracy_score,
    classification_report,
    confusion_matrix,
    f1_score,
)
from sklearn.model_selection import StratifiedGroupKFold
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

RAVDESS_DIR = os.path.join(CURRENT_DIR, "data", "ravdess", "audio_speech")
MANIFEST_PATH = os.path.join(CURRENT_DIR, "data", "ravdess", "ravdess_manifest.csv")
MODELS_DIR = os.path.join(CURRENT_DIR, "models")
MODEL_SAVE_PATH = os.path.join(MODELS_DIR, "carevora_vocal_ravdess_model.joblib")
METRICS_SAVE_PATH = os.path.join(MODELS_DIR, "carevora_vocal_ravdess_metrics.json")

RAVDESS_EMOTION_NAMES = {
    "01": "neutral",
    "02": "calm",
    "03": "happy",
    "04": "sad",
    "05": "angry",
    "06": "fearful",
    "07": "disgust",
    "08": "surprised",
}

# Maps RAVDESS discrete emotions cleanly into CAREVORA's 6 affective codes
CAREVORA_CLASS_MAP = {
    "01": "NEU",  # Neutral -> Calm baseline
    "02": "NEU",  # Calm -> Calm baseline
    "03": "HAP",  # Happy
    "04": "SAD",  # Sad
    "05": "ANG",  # Angry
    "06": "FEA",  # Fearful -> Anxious
    "07": "DIS",  # Disgust -> Discomfort / Confused code slot
}

HELD_OUT_TEST_ACTORS = {"21", "22", "23", "24"}  # 2 Male (21,23) + 2 Female (22,24)


def scan_ravdess_manifest():
    if not os.path.isdir(RAVDESS_DIR):
        raise FileNotFoundError(f"RAVDESS audio_speech folder not found at {RAVDESS_DIR}")

    records = []
    for root, _, files in os.walk(RAVDESS_DIR):
        for fn in sorted(files):
            if not fn.lower().endswith(".wav"):
                continue
            parts = os.path.splitext(fn)[0].split("-")
            if len(parts) != 7:
                continue
            mod, vch, emo_code, intensity, stmt, rep, actor = parts
            if mod != "03" or vch != "01":
                continue
            emo_name = RAVDESS_EMOTION_NAMES.get(emo_code, "unknown")
            carevora_label = CAREVORA_CLASS_MAP.get(emo_code)
            actor_num = int(actor)
            gender = "male" if (actor_num % 2 == 1) else "female"
            split = "test" if actor in HELD_OUT_TEST_ACTORS else "train_cv"
            full_path = os.path.join(root, fn)
            rel_path = os.path.relpath(full_path, CURRENT_DIR).replace("\\", "/")
            records.append(
                {
                    "rel_path": rel_path,
                    "full_path": full_path,
                    "filename": fn,
                    "actor_id": actor,
                    "gender": gender,
                    "ravdess_emotion_code": emo_code,
                    "ravdess_emotion": emo_name,
                    "carevora_label": carevora_label or "EXCLUDED",
                    "intensity": "strong" if intensity == "02" else "normal",
                    "statement": stmt,
                    "repetition": rep,
                    "split": split,
                }
            )

    records.sort(key=lambda r: (r["actor_id"], r["filename"]))
    with open(MANIFEST_PATH, "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(
            f,
            fieldnames=[
                "rel_path",
                "filename",
                "actor_id",
                "gender",
                "ravdess_emotion_code",
                "ravdess_emotion",
                "carevora_label",
                "intensity",
                "statement",
                "repetition",
                "split",
            ],
        )
        writer.writeheader()
        for r in records:
            writer.writerow({k: r[k] for k in writer.fieldnames})
    return records


def extract_dataset(records):
    included = [r for r in records if r["carevora_label"] != "EXCLUDED"]
    X_list, y_list, g_list, split_list = [], [], [], []
    aug_list, aug_y_list, aug_g_list = [], [], []
    rng = np.random.default_rng(42)

    skipped = 0
    for idx, r in enumerate(included):
        with open(r["full_path"], "rb") as f:
            raw = f.read()
        samples, sr, _ = decode_wav_or_pcm(raw)
        res = extract_features_from_waveform(samples, sr)
        if res is None:
            skipped += 1
            continue
        vec, _ = res
        X_list.append(vec)
        y_list.append(r["carevora_label"])
        g_list.append(r["actor_id"])
        split_list.append(r["split"])

        # Build subtle microphone-gain jitter + tiny ambient hiss augmentation for train-only folds
        if r["split"] == "train_cv":
            gain = float(rng.uniform(0.60, 1.40))
            noise_std = float(rng.uniform(0.0002, 0.0008))
            noisy = np.clip(samples * gain + rng.normal(0.0, noise_std, size=len(samples)), -1.0, 1.0)
            res_aug = extract_features_from_waveform(noisy, sr)
            if res_aug is not None:
                aug_list.append((idx, res_aug[0]))
                aug_y_list.append(r["carevora_label"])
                aug_g_list.append(r["actor_id"])

        if (idx + 1) % 250 == 0 or (idx + 1) == len(included):
            print(f"Processed {idx + 1}/{len(included)} RAVDESS clips...", flush=True)

    X = np.vstack(X_list)
    y = np.array(y_list)
    groups = np.array(g_list)
    splits = np.array(split_list)
    aug_map = {orig_i: vec for orig_i, vec in aug_list}
    return X, y, groups, splits, aug_map, skipped


def build_candidates():
    return {
        "LogisticRegression_Balanced": lambda: Pipeline([
            ("scaler", StandardScaler()),
            ("clf", LogisticRegression(C=0.35, max_iter=3000, class_weight="balanced", random_state=42)),
        ]),
        "SVM_RBF_Calibrated": lambda: Pipeline([
            ("scaler", StandardScaler()),
            ("clf", CalibratedClassifierCV(
                SVC(C=3.0, kernel="rbf", gamma="scale", class_weight="balanced", random_state=42),
                cv=3,
                method="sigmoid",
                ensemble=False,
            )),
        ]),
        "ExtraTrees_Balanced": lambda: Pipeline([
            ("scaler", StandardScaler()),
            ("clf", ExtraTreesClassifier(n_estimators=400, min_samples_leaf=2, class_weight="balanced", random_state=42)),
        ]),
        "HistGradientBoosting": lambda: Pipeline([
            ("scaler", StandardScaler()),
            ("clf", HistGradientBoostingClassifier(max_iter=250, learning_rate=0.05, max_depth=5, l2_regularization=2.0, random_state=42)),
        ]),
        "MLP_Regularized": lambda: Pipeline([
            ("scaler", StandardScaler()),
            ("clf", MLPClassifier(
                hidden_layer_sizes=(128, 64),
                alpha=1.5,
                max_iter=800,
                early_stopping=True,
                n_iter_no_change=20,
                random_state=42,
            )),
        ]),
    }


def train_and_evaluate():
    print("Scanning RAVDESS audio directory...")
    records = scan_ravdess_manifest()
    print(f"Total RAVDESS speech files found: {len(records)} (manifest written to {MANIFEST_PATH})")

    X, y, groups, splits, aug_map, skipped = extract_dataset(records)
    print(f"Extracted {X.shape[1]}-dim features for {len(X)} usable utterances (skipped={skipped}).")

    dev_mask = splits == "train_cv"
    test_mask = splits == "test"
    X_dev, y_dev, g_dev = X[dev_mask], y[dev_mask], groups[dev_mask]
    X_test, y_test, g_test = X[test_mask], y[test_mask], groups[test_mask]

    dev_indices = np.where(dev_mask)[0]
    candidates = build_candidates()
    cv = StratifiedGroupKFold(n_splits=5)

    cv_summary = {}
    best_name = None
    best_macro_f1 = -1.0

    for name, builder in candidates.items():
        oof_preds = np.empty_like(y_dev)
        fold_accs = []
        fold_f1s = []
        for tr_pos, val_pos in cv.split(X_dev, y_dev, g_dev):
            X_tr_list = [X_dev[tr_pos]]
            y_tr_list = [y_dev[tr_pos]]
            # Include noise/gain augmented copies ONLY for training fold actors
            aug_vecs, aug_lbls = [], []
            for p in tr_pos:
                orig_idx = int(dev_indices[p])
                if orig_idx in aug_map:
                    aug_vecs.append(aug_map[orig_idx])
                    aug_lbls.append(y_dev[p])
            if aug_vecs:
                X_tr_list.append(np.vstack(aug_vecs))
                y_tr_list.append(np.array(aug_lbls))
            X_tr_full = np.vstack(X_tr_list)
            y_tr_full = np.concatenate(y_tr_list)

            pipe = builder()
            pipe.fit(X_tr_full, y_tr_full)
            preds = pipe.predict(X_dev[val_pos])
            oof_preds[val_pos] = preds
            fold_accs.append(accuracy_score(y_dev[val_pos], preds))
            fold_f1s.append(f1_score(y_dev[val_pos], preds, average="macro"))

        mean_acc = float(np.mean(fold_accs))
        mean_f1 = float(np.mean(fold_f1s))
        overall_acc = float(accuracy_score(y_dev, oof_preds))
        overall_f1 = float(f1_score(y_dev, oof_preds, average="macro"))
        cv_summary[name] = {
            "cv_mean_accuracy": round(mean_acc, 4),
            "cv_mean_macro_f1": round(mean_f1, 4),
            "oof_accuracy": round(overall_acc, 4),
            "oof_macro_f1": round(overall_f1, 4),
        }
        print(f"5-Fold Speaker-Disjoint CV [{name}]: Acc={overall_acc:.4f}, Macro-F1={overall_f1:.4f}")
        if overall_f1 > best_macro_f1:
            best_macro_f1 = overall_f1
            best_name = name

    # Fit winning pipeline on all dev actors (with training-only mic augmentations)
    aug_all_vecs = [aug_map[int(i)] for i in dev_indices if int(i) in aug_map]
    aug_all_lbls = [y[int(i)] for i in dev_indices if int(i) in aug_map]
    if aug_all_vecs:
        X_train_final = np.vstack([X_dev, np.vstack(aug_all_vecs)])
        y_train_final = np.concatenate([y_dev, np.array(aug_all_lbls)])
    else:
        X_train_final = X_dev
        y_train_final = y_dev

    final_pipeline = candidates[best_name]()
    final_pipeline.fit(X_train_final, y_train_final)

    y_pred_test = final_pipeline.predict(X_test)
    test_acc = float(accuracy_score(y_test, y_pred_test))
    test_bal_acc = float(balanced_accuracy_score(y_test, y_pred_test))
    test_macro_f1 = float(f1_score(y_test, y_pred_test, average="macro"))
    test_weighted_f1 = float(f1_score(y_test, y_pred_test, average="weighted"))
    classes = list(final_pipeline.classes_)
    cm = confusion_matrix(y_test, y_pred_test, labels=classes).tolist()
    report = classification_report(y_test, y_pred_test, output_dict=True)

    print(f"\n=== Best Selected Model: {best_name} ===")
    print(f"Held-Out Unseen Actors (21-24, n={len(y_test)}): Acc={test_acc*100:.2f}%, BalAcc={test_bal_acc*100:.2f}%, Macro-F1={test_macro_f1*100:.2f}%")
    print(classification_report(y_test, y_pred_test))

    os.makedirs(MODELS_DIR, exist_ok=True)
    model_payload = {
        "model": final_pipeline,
        "selected_algorithm": best_name,
        "feature_names": FEATURE_NAMES,
        "classes": classes,
        "label_mapping": CAREVORA_CLASS_MAP,
        "held_out_test_metrics": {
            "test_actors": sorted(HELD_OUT_TEST_ACTORS),
            "test_samples": int(len(y_test)),
            "train_actors": sorted(set(g_dev.tolist())),
            "train_samples_clean": int(len(y_dev)),
            "train_samples_with_aug": int(len(y_train_final)),
            "test_accuracy": round(test_acc, 4),
            "test_balanced_accuracy": round(test_bal_acc, 4),
            "test_macro_f1": round(test_macro_f1, 4),
            "test_weighted_f1": round(test_weighted_f1, 4),
        },
        "cv_comparison": cv_summary,
        "dataset_info": {
            "name": "RAVDESS Audio-Only Speech Actors 01-24",
            "total_ravdess_files": len(records),
            "used_files": len(X),
            "excluded_classes": {"08": "surprised (192 clips excluded to align 6 CAREVORA labels)"},
            "sample_rate_hz": 16000,
            "feature_dim": len(FEATURE_NAMES),
            "synthetic": False,
        },
        "clinical_disclaimer": (
            "Trained exclusively on real RAVDESS acted English young-adult speech. "
            "Supportive emotional wellness indicator only; not validated for clinical diagnosis or spontaneous elderly dialect alone."
        ),
    }
    joblib.dump(model_payload, MODEL_SAVE_PATH)

    metrics_payload = {
        "model_name": "Carevora RAVDESS Real-Audio Speech Emotion Classifier",
        "selected_algorithm": best_name,
        "classes": classes,
        "cv_comparison": cv_summary,
        "held_out_test_metrics": model_payload["held_out_test_metrics"],
        "confusion_matrix": {"labels": classes, "matrix": cm},
        "classification_report": report,
        "dataset_info": model_payload["dataset_info"],
    }
    with open(METRICS_SAVE_PATH, "w", encoding="utf-8") as f:
        json.dump(metrics_payload, f, indent=2)

    print(f"Saved RAVDESS model to: {MODEL_SAVE_PATH}")
    print(f"Saved RAVDESS metrics to: {METRICS_SAVE_PATH}")


if __name__ == "__main__":
    train_and_evaluate()
