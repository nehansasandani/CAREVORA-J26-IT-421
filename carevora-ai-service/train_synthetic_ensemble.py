import glob
import io
import os
import time
import zipfile

import joblib
import numpy as np
import torch
import torch.nn as nn
import torchvision.models as tv_models
from PIL import Image, ImageFilter, ImageOps
from sklearn.linear_model import LogisticRegression
from sklearn.neural_network import MLPClassifier
from sklearn.preprocessing import StandardScaler
from torchvision import transforms

import vision_analyzer

ZIP_PATH = r"C:\Users\HP\Downloads\archive (1).zip"
CURRENT_DIR = os.path.dirname(os.path.abspath(__file__))
META_PATH = os.path.join(CURRENT_DIR, "emotion_synthetic_calibrator.joblib")

FIVE_LABELS = ["happy", "sad", "angry", "fear", "calm"]
FER_TO_FIVE = {
    "happy": "happy",
    "sad": "sad",
    "disgust": "sad",
    "angry": "angry",
    "fear": "fear",
    "surprise": "fear",
    "neutral": "calm",
}


def build_feature_extractor():
    cnn = vision_analyzer.get_trained_model()
    resnet = tv_models.resnet18(weights=tv_models.ResNet18_Weights.DEFAULT)
    resnet.fc = nn.Identity()
    resnet.eval()
    return cnn, resnet


resnet_eval_tf = transforms.Compose([
    transforms.Resize((96, 96)),
    transforms.ToTensor(),
    transforms.Normalize((0.485, 0.456, 0.406), (0.229, 0.224, 0.225)),
])


def extract_features_batch(pil_images, cnn, resnet):
    cnn_tensors = torch.stack([vision_analyzer.transform(im) for im in pil_images], dim=0)
    res_tensors = torch.stack([resnet_eval_tf(im) for im in pil_images], dim=0)
    with torch.no_grad():
        c_feat = cnn.features(cnn_tensors)
        c_flat = c_feat.view(c_feat.size(0), -1)
        # Penultimate 128-d embedding (classifier[:3] = Dropout + Linear(4608,128) + ReLU)
        c_emb = cnn.classifier[:3](c_flat)
        c_logits = cnn.classifier[3:](c_emb)
        c_probs = torch.softmax(c_logits, dim=1)
        r_emb = resnet(res_tensors)

    c_emb_np = c_emb.numpy()
    c_probs_np = c_probs.numpy()
    r_emb_np = r_emb.numpy()
    # Normalize ResNet embedding per sample
    r_norms = np.linalg.norm(r_emb_np, axis=1, keepdims=True) + 1e-8
    r_emb_np = r_emb_np / r_norms

    au_rows = []
    for i, im in enumerate(pil_images):
        bf = vision_analyzer.detect_brow_furrow(im)
        fr = vision_analyzer.detect_furrow_ratio(im)
        ew = vision_analyzer.detect_eye_widen_signal(im)
        p_hap = float(c_probs_np[i][3])
        p_ang = float(c_probs_np[i][0])
        sm = vision_analyzer.detect_smile_signal(im, p_hap, p_ang, bf)
        arr = np.array(im.convert("L").resize((48, 48), Image.Resampling.BILINEAR), dtype=np.float32)
        mouth = arr[32:44, 10:38]
        m_mean = float(np.mean(mouth)) / 255.0
        m_std = float(np.std(mouth)) / 128.0
        au_rows.append([bf / 20.0, fr, ew, sm, m_mean, m_std])

    au_np = np.asarray(au_rows, dtype=np.float32)
    return np.hstack([c_probs_np, c_emb_np, r_emb_np, au_np]).astype(np.float32)


def make_synthetic_variants(img: Image.Image, rng: np.random.Generator):
    out = []
    # 1. Horizontal mirror (webcam flip invariance)
    out.append(ImageOps.mirror(img))
    # 2. Webcam-resolution smooth + brightness/contrast shift + slight head tilt (at 96x96 to save RAM)
    up = img.resize((96, 96), Image.Resampling.BILINEAR).filter(ImageFilter.GaussianBlur(0.5))
    arr = np.asarray(up, dtype=np.float32)
    alpha = float(rng.uniform(0.86, 1.16))
    beta = float(rng.uniform(-16.0, 16.0))
    arr = np.clip(arr * alpha + beta, 0, 255).astype(np.uint8)
    ang = float(rng.uniform(-9.0, 9.0))
    synth_img = Image.fromarray(arr).rotate(ang, resample=Image.Resampling.BILINEAR)
    out.append(synth_img)
    return out


def main():
    import gc
    torch.set_num_threads(4)
    t0 = time.time()
    cnn, resnet = build_feature_extractor()
    rng = np.random.default_rng(42)

    raw_train = {k: [] for k in FIVE_LABELS}
    test_names = {k: [] for k in ["happy", "sad", "angry", "fear", "neutral"]}
    with zipfile.ZipFile(ZIP_PATH, "r") as z:
        for name in z.namelist():
            parts = name.split("/")
            if len(parts) >= 4 and parts[0] == "images1" and name.endswith((".jpg", ".png")):
                split, emo = parts[1], parts[2]
                if split == "train" and emo in ("happy", "sad", "angry", "fear", "neutral"):
                    raw_train[FER_TO_FIVE[emo]].append(name)
                elif split == "test" and emo in test_names:
                    test_names[emo].append(name)

        # Balanced real + synthetic training pairs (streamed in small batches to keep RAM < 200 MB)
        per_class = 1600
        selected_pairs = []
        for idx, cls_name in enumerate(FIVE_LABELS):
            names = raw_train[cls_name]
            rng.shuffle(names)
            for n in names[:per_class]:
                selected_pairs.append((n, idx))
        rng.shuffle(selected_pairs)

        X_parts = []
        y_list = []
        batch_sz = 64
        for start in range(0, len(selected_pairs), batch_sz):
            batch_items = selected_pairs[start:start + batch_sz]
            batch_imgs = []
            for zname, y_idx in batch_items:
                im = Image.open(io.BytesIO(z.read(zname))).convert("RGB")
                batch_imgs.append(im)
                y_list.append(y_idx)
                for s in make_synthetic_variants(im, rng):
                    batch_imgs.append(s)
                    y_list.append(y_idx)
            X_parts.append(extract_features_batch(batch_imgs, cnn, resnet))
            del batch_imgs
            if (start // batch_sz) % 25 == 0:
                gc.collect()
                print(f"Extracted {len(y_list)}/{len(selected_pairs)*3} samples ({time.time() - t0:.1f}s)")

        X_train = np.vstack(X_parts).astype(np.float32)
        del X_parts
        y_train = np.asarray(y_list, dtype=np.int64)
        gc.collect()
        print(f"Prepared features {X_train.shape} in {time.time() - t0:.1f}s")

        scaler = StandardScaler()
        X_tr_s = scaler.fit_transform(X_train)
        del X_train
        gc.collect()

        t2 = time.time()
        mlp = MLPClassifier(hidden_layer_sizes=(192, 64), alpha=0.08, max_iter=40, early_stopping=True, random_state=42)
        mlp.fit(X_tr_s, y_train)
        lr = LogisticRegression(C=0.2, max_iter=300)
        lr.fit(X_tr_s, y_train)
        del X_tr_s
        gc.collect()
        print(f"Trained MLP + LogReg ensemble in {time.time() - t2:.1f}s")

        # Evaluate on held-out FER-2013 test set (2,000 samples: 400 per class)
        total_ok = 0
        total_n = 0
        for emo, names in test_names.items():
            true_lbl = "calm" if emo == "neutral" else emo
            sample_names = names[:400]
            Xt_parts = []
            for s in range(0, len(sample_names), 64):
                imgs = [Image.open(io.BytesIO(z.read(n))).convert("RGB") for n in sample_names[s:s+64]]
                Xt_parts.append(extract_features_batch(imgs, cnn, resnet))
                del imgs
            Xts = scaler.transform(np.vstack(Xt_parts))
            pr = 0.65 * mlp.predict_proba(Xts) + 0.35 * lr.predict_proba(Xts)
            preds = [FIVE_LABELS[int(p)] for p in pr.argmax(axis=1)]
            hits = sum(1 for p in preds if p == true_lbl)
            total_ok += hits
            total_n += len(sample_names)
            print(f"TEST {true_lbl:6s}: {hits}/{len(sample_names)} ({hits/len(sample_names)*100:.1f}%)")
        print(f"OVERALL 5-CLASS TEST ACC: {total_ok}/{total_n} ({total_ok/total_n*100:.2f}%)")

    # Evaluate on held-out Senior portraits
    expected = {
        "senior_confused_face.jpg": "angry",
        "senior_fear_face.jpg": "fear",
        "senior_happy_face.jpg": "happy",
        "senior_neutral_calm_face.jpg": "calm",
        "senior_sad_face.jpg": "sad",
    }
    senior_ok = 0
    for p in sorted(glob.glob(os.path.join(os.path.dirname(CURRENT_DIR), "assets", "images", "landing", "senior_*face.jpg"))):
        fname = os.path.basename(p)
        crop, _, _ = vision_analyzer.detect_and_crop_face(ImageOps.exif_transpose(Image.open(p)).convert("RGB"))
        Xs = scaler.transform(extract_features_batch([crop, ImageOps.mirror(crop)], cnn, resnet))
        pr = (0.65 * mlp.predict_proba(Xs) + 0.35 * lr.predict_proba(Xs)).mean(axis=0)
        pred = FIVE_LABELS[int(pr.argmax())]
        if pred == expected.get(fname):
            senior_ok += 1
        print("SENIOR:", fname, "->", pred, {FIVE_LABELS[i]: round(float(pr[i])*100, 1) for i in range(5)})
    print(f"SENIOR PORTRAITS: {senior_ok}/5")

    joblib.dump({"scaler": scaler, "mlp": mlp, "lr": lr, "labels": FIVE_LABELS}, META_PATH)
    print("Saved:", META_PATH)


if __name__ == "__main__":
    main()
