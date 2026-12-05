import glob
import io
import os
import random
import time
import zipfile

import numpy as np
import torch
import torch.nn as nn
from PIL import Image, ImageFilter, ImageOps
from torch.utils.data import Dataset, DataLoader

import vision_analyzer

ZIP_PATH = r"C:\Users\HP\Downloads\archive (1).zip"
CURRENT_DIR = os.path.dirname(os.path.abspath(__file__))
BASE_MODEL_PATH = os.path.join(CURRENT_DIR, "emotion_model.pth")
SYNTH_MODEL_PATH = os.path.join(CURRENT_DIR, "emotion_model_synthetic.pth")

EMOTIONS = ["angry", "disgust", "fear", "happy", "neutral", "sad", "surprise"]
FIVE_LABELS = ["happy", "sad", "angry", "fear", "calm"]


def apply_clean_synthetic_domain(img: Image.Image, rng: random.Random) -> Image.Image:
    """
    Generate realistic synthetic webcam/elder portrait domain variations
    without cropping out key facial landmarks (eyes, brows, mouth).
    """
    # 1. Horizontal mirror invariance
    if rng.random() < 0.50:
        img = ImageOps.mirror(img)

    # 2. Gentle centered zoom/margin jitter (preserves brows & mouth!)
    if rng.random() < 0.55:
        scale = rng.uniform(0.88, 1.0)
        w, h = img.size
        nw, nh = int(w * scale), int(h * scale)
        cx, cy = w // 2 + rng.randint(-2, 2), h // 2 + rng.randint(-2, 2)
        x0 = max(0, min(w - nw, cx - nw // 2))
        y0 = max(0, min(h - nh, cy - nh // 2))
        img = img.crop((x0, y0, x0 + nw, y0 + nh)).resize((48, 48), Image.Resampling.BILINEAR)

    # 3. Gentle head tilt
    if rng.random() < 0.50:
        img = img.rotate(rng.uniform(-9.0, 9.0), resample=Image.Resampling.BILINEAR)

    # 4. Mild webcam lens softness / upsample-blur-downsample
    if rng.random() < 0.40:
        radius = rng.uniform(0.30, 0.65)
        img = (
            img.resize((72, 72), Image.Resampling.BILINEAR)
            .filter(ImageFilter.GaussianBlur(radius))
            .resize((48, 48), Image.Resampling.BILINEAR)
        )

    # 5. Synthetic brightness, contrast & mild room lighting gradient
    arr = np.asarray(img, dtype=np.float32)
    alpha = rng.uniform(0.84, 1.18)
    beta = rng.uniform(-16.0, 16.0)
    arr = arr * alpha + beta

    if rng.random() < 0.35:
        grad_x = np.linspace(rng.uniform(-10.0, 10.0), rng.uniform(-10.0, 10.0), 48, dtype=np.float32)[None, :, None]
        arr = arr + grad_x

    arr = np.clip(arr, 0, 255).astype(np.uint8)
    out = Image.fromarray(arr)

    if rng.random() < 0.25:
        out = ImageOps.autocontrast(out, cutoff=rng.randint(1, 2))

    return out


class SyntheticFERDataset(Dataset):
    def __init__(self, samples, eval_mode=False):
        self.samples = samples
        self.eval_mode = eval_mode
        self.rng = random.Random(42)

    def __len__(self):
        return len(self.samples)

    def __getitem__(self, idx):
        arr_u8, label = self.samples[idx]
        img = Image.fromarray(arr_u8)
        if not self.eval_mode:
            img = apply_clean_synthetic_domain(img, self.rng)
        tensor = torch.from_numpy(np.asarray(img, dtype=np.float32)).permute(2, 0, 1) / 255.0
        tensor = (tensor - 0.5) / 0.5
        return tensor, label


def load_zip_arrays():
    train_by_cls = {i: [] for i in range(7)}
    test_by_cls = {i: [] for i in range(7)}
    with zipfile.ZipFile(ZIP_PATH, "r") as z:
        for name in z.namelist():
            parts = name.split("/")
            if len(parts) >= 4 and parts[0] == "images1" and name.endswith((".jpg", ".png")):
                split, emo = parts[1], parts[2]
                if emo not in EMOTIONS:
                    continue
                cls_idx = EMOTIONS.index(emo)
                arr = np.asarray(
                    Image.open(io.BytesIO(z.read(name))).convert("RGB").resize((48, 48), Image.Resampling.BILINEAR),
                    dtype=np.uint8,
                )
                if split == "train":
                    train_by_cls[cls_idx].append(arr)
                elif split == "test":
                    test_by_cls[cls_idx].append(arr)
    return train_by_cls, test_by_cls


def probs_to_5class(probs):
    return np.stack([
        probs[..., 3],                        # happy
        probs[..., 5] + 0.35 * probs[..., 1], # sad
        probs[..., 0] + 0.65 * probs[..., 1], # angry
        probs[..., 2] + 0.55 * probs[..., 6], # fear
        probs[..., 4] + 0.25 * probs[..., 6], # calm
    ], axis=-1)


def smart_face_crop_local(img: Image.Image) -> Image.Image:
    w, h = img.size
    if w <= 64 and h <= 64:
        return img
    arr = np.asarray(img.resize((160, 160), Image.Resampling.BILINEAR), dtype=np.float32)
    R, G, B = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]
    Y = 0.299 * R + 0.587 * G + 0.114 * B
    Cr = (R - Y) * 0.713 + 128.0
    Cb = (B - Y) * 0.564 + 128.0
    skin = (Cr >= 134.0) & (Cr <= 174.0) & (Cb >= 78.0) & (Cb <= 126.0) & ((Cr - Cb) >= 12.0) & (Y >= 35.0)
    gy = np.zeros_like(Y)
    gy[1:-1, :] = np.abs(Y[2:, :] - Y[:-2, :])
    score_map = skin.astype(np.float32) * (1.0 + np.clip(gy / 18.0, 0.0, 2.5))
    score_map[int(160 * 0.78):, :] *= 0.2
    col_conv = np.convolve(score_map.sum(axis=0), np.ones(44), mode="same")
    row_conv = np.convolve(score_map.sum(axis=1), np.ones(44), mode="same")
    cx160, cy160 = int(np.argmax(col_conv)), int(np.argmax(row_conv))
    yy, xx = np.ogrid[:160, :160]
    local = skin & (np.abs(xx - cx160) <= 52) & (np.abs(yy - cy160) <= 58)
    ys, xs = np.where(local)
    if len(xs) < 120:
        c, _, _ = vision_analyzer.detect_and_crop_face(img)
        return c or img
    x0, x1 = int(np.percentile(xs, 5)), int(np.percentile(xs, 95))
    y0, y1 = int(np.percentile(ys, 5)), int(np.percentile(ys, 95))
    fw, fh = (x1 - x0) * w / 160.0, (y1 - y0) * h / 160.0
    cx, cy = (x0 + x1) * 0.5 * w / 160.0, (y0 + y1) * 0.5 * h / 160.0
    side = max(48.0, min(max(fw, fh) * 1.10, float(min(w, h))))
    l = int(max(0, min(cx - side / 2, w - side)))
    top = int(max(0, min(cy - side / 2, h - side)))
    return img.crop((l, top, int(min(w, l + side)), int(min(h, top + side))))


def evaluate(model, test_by_cls):
    model.eval()
    eval_emos = [("happy", "happy"), ("sad", "sad"), ("angry", "angry"), ("fear", "fear"), ("neutral", "calm")]
    total_ok = 0
    total_n = 0
    per_cls = {}
    for src_emo, tgt_5 in eval_emos:
        cls_idx = EMOTIONS.index(src_emo)
        imgs = test_by_cls[cls_idx][:400]
        x_orig = torch.stack([
            (torch.from_numpy(a.astype(np.float32)).permute(2, 0, 1) / 255.0 - 0.5) / 0.5
            for a in imgs
        ], dim=0)
        x_flip = torch.flip(x_orig, dims=[3])
        with torch.no_grad():
            p = 0.5 * torch.softmax(model(x_orig), dim=1) + 0.5 * torch.softmax(model(x_flip), dim=1)
        p5 = probs_to_5class(p.numpy())
        preds = [FIVE_LABELS[int(i)] for i in p5.argmax(axis=1)]
        hits = sum(1 for pr in preds if pr == tgt_5)
        per_cls[tgt_5] = hits / len(imgs) * 100.0
        total_ok += hits
        total_n += len(imgs)
    fer_acc = total_ok / total_n * 100.0

    expected = {
        "senior_confused_face.jpg": "angry",
        "senior_fear_face.jpg": "fear",
        "senior_happy_face.jpg": "happy",
        "senior_neutral_calm_face.jpg": "calm",
        "senior_sad_face.jpg": "sad",
    }
    senior_ok = 0
    senior_details = {}
    for p in sorted(glob.glob(os.path.join(os.path.dirname(CURRENT_DIR), "assets", "images", "landing", "senior_*face.jpg"))):
        fname = os.path.basename(p)
        crop = smart_face_crop_local(ImageOps.exif_transpose(Image.open(p)).convert("RGB"))
        t1 = vision_analyzer.transform(crop)
        t2 = vision_analyzer.transform(ImageOps.mirror(crop))
        with torch.no_grad():
            pr = torch.softmax(model(torch.stack([t1, t2], dim=0)), dim=1).mean(dim=0).numpy()
        p5 = probs_to_5class(pr)
        pred = FIVE_LABELS[int(p5.argmax())]
        if pred == expected.get(fname):
            senior_ok += 1
        senior_details[fname] = f"{pred}({round(float(p5.max()/p5.sum()*100),1)}%)"
    return fer_acc, per_cls, senior_ok, senior_details


def main():
    torch.set_num_threads(4)
    rng = random.Random(42)
    t0 = time.time()
    train_by_cls, test_by_cls = load_zip_arrays()

    model = vision_analyzer.LightweightEmotionCNN(num_classes=7)
    if os.path.exists(BASE_MODEL_PATH):
        model.load_state_dict(torch.load(BASE_MODEL_PATH, map_location="cpu"))
        print("Warm-started from emotion_model.pth")

    fer0, cls0, sen0, det0 = evaluate(model, test_by_cls)
    print(f"BASELINE | FER 5-cls={fer0:.2f}% { {k: round(v,1) for k,v in cls0.items()} } | Seniors={sen0}/5 {det0}")

    quotas = {
        EMOTIONS.index("angry"): 1800,
        EMOTIONS.index("fear"): 1800,
        EMOTIONS.index("sad"): 1800,
        EMOTIONS.index("happy"): 1600,
        EMOTIONS.index("neutral"): 1600,
        EMOTIONS.index("surprise"): 600,
        EMOTIONS.index("disgust"): 400,
    }

    epochs = 10
    optimizer = torch.optim.AdamW(model.parameters(), lr=2.5e-4, weight_decay=1e-4)
    scheduler = torch.optim.lr_scheduler.CosineAnnealingLR(optimizer, T_max=epochs, eta_min=4e-5)
    criterion = nn.CrossEntropyLoss(label_smoothing=0.02)

    best_fer = 0.0
    best_sen = -1

    for ep in range(1, epochs + 1):
        ep_samples = []
        for c_idx, q in quotas.items():
            pool = train_by_cls[c_idx]
            chosen = rng.sample(pool, min(q, len(pool)))
            while len(chosen) < q:
                chosen.append(rng.choice(pool))
            for a in chosen:
                ep_samples.append((a, c_idx))
        rng.shuffle(ep_samples)

        ds = SyntheticFERDataset(ep_samples, eval_mode=False)
        loader = DataLoader(ds, batch_size=128, shuffle=True, num_workers=0)

        model.train()
        ep_loss = 0.0
        for bx, by in loader:
            optimizer.zero_grad()
            out = model(bx)
            loss = criterion(out, by)
            loss.backward()
            optimizer.step()
            ep_loss += float(loss.item())

        scheduler.step()
        fer_acc, per_cls, sen_ok, s_det = evaluate(model, test_by_cls)
        print(
            f"EP {ep:02d}/{epochs} | loss={ep_loss/len(loader):.3f} | "
            f"FER={fer_acc:.2f}% { {k: round(v,1) for k,v in per_cls.items()} } | "
            f"Seniors={sen_ok}/5 ({time.time()-t0:.0f}s)"
        )
        if fer_acc > best_fer:
            best_fer = fer_acc
            best_sen = sen_ok
            torch.save(model.state_dict(), SYNTH_MODEL_PATH)
            print(f"  -> Saved new best {SYNTH_MODEL_PATH} (FER={best_fer:.2f}%, Seniors={best_sen}/5) {s_det}")


if __name__ == "__main__":
    main()
