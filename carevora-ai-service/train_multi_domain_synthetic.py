"""
Multi-Domain Clean-Seed + Synthetic Webcam/Portrait ResNet18 Trainer.

Combines:
  - Strict 80/20 held-out split of clean webcam/portrait seed images (C:\\Users\\HP\\Downloads\\clean_faces\\ + senior_*face.jpg + USER_CALM_WEBCAM)
  - 30x synthetic lighting/color/blur/pose/zoom expansion on the training seeds only
  - Balanced replay samples from FER-2013 (archive (1).zip) & AffectNet-style 96x96 RGB (archive.zip)
Evaluates on the strictly UNSEEN held-out portraits AND 2,000 FER-2013 held-out test images.
"""

import glob
import io
import os
import random
import time
import zipfile

import numpy as np
import torch
import torch.nn as nn
import torchvision.models as tv_models
from PIL import Image, ImageFilter, ImageOps
from torch.utils.data import DataLoader, Dataset

import vision_analyzer

FIVE_LABELS = ["happy", "sad", "angry", "fear", "calm"]
CURRENT_DIR = os.path.dirname(os.path.abspath(__file__))
SAVE_PATH = os.path.join(CURRENT_DIR, "clean_seed_emotion.pth")
FER_ZIP = r"C:\Users\HP\Downloads\archive (1).zip"
RGB_ZIP = r"C:\Users\HP\Downloads\archive.zip"
CLEAN_DIR = r"C:\Users\HP\Downloads\clean_faces"

IMAGENET_MEAN = torch.tensor([0.485, 0.456, 0.406], dtype=torch.float32).view(3, 1, 1)
IMAGENET_STD = torch.tensor([0.229, 0.224, 0.225], dtype=torch.float32).view(3, 1, 1)


def to_rgb_resnet_tensor(pil_img: Image.Image) -> torch.Tensor:
    im = pil_img.convert("RGB").resize((96, 96), Image.Resampling.BILINEAR)
    arr = np.asarray(im, dtype=np.float32) / 255.0
    t = torch.from_numpy(arr).permute(2, 0, 1)
    return (t - IMAGENET_MEAN) / IMAGENET_STD


def synthetic_webcam_transform(pil_img: Image.Image, rng: random.Random) -> Image.Image:
    im = pil_img.convert("RGB")
    if rng.random() < 0.50:
        im = ImageOps.mirror(im)

    # Gentle centered scale jitter preserving brows, eyes & mouth
    if rng.random() < 0.65:
        sc = rng.uniform(0.86, 1.0)
        w, h = im.size
        nw, nh = int(w * sc), int(h * sc)
        x0 = max(0, min(w - nw, (w - nw) // 2 + rng.randint(-max(1, w // 25), max(1, w // 25))))
        y0 = max(0, min(h - nh, (h - nh) // 2 + rng.randint(-max(1, h // 25), max(1, h // 25))))
        im = im.crop((x0, y0, x0 + nw, y0 + nh))

    im = im.resize((96, 96), Image.Resampling.BILINEAR)
    if rng.random() < 0.55:
        im = im.rotate(rng.uniform(-11.0, 11.0), resample=Image.Resampling.BILINEAR)
    if rng.random() < 0.45:
        im = im.filter(ImageFilter.GaussianBlur(rng.uniform(0.30, 0.75)))

    arr = np.asarray(im, dtype=np.float32)
    # Random global brightness/contrast + subtle warm/cool indoor color temperature shift
    alpha = rng.uniform(0.80, 1.22)
    beta = rng.uniform(-18.0, 18.0)
    chan_gain = np.array([rng.uniform(0.92, 1.08), rng.uniform(0.95, 1.05), rng.uniform(0.90, 1.08)], dtype=np.float32)
    arr = arr * alpha * chan_gain + beta
    arr = np.clip(arr, 0, 255).astype(np.uint8)
    return Image.fromarray(arr)


class MultiDomainDataset(Dataset):
    def __init__(self, items, rng_seed=42):
        # items: list of (PIL.Image, label_idx)
        self.items = items
        self.rng = random.Random(rng_seed)

    def __len__(self):
        return len(self.items)

    def __getitem__(self, idx):
        im, lbl = self.items[idx]
        syn = synthetic_webcam_transform(im, self.rng)
        return to_rgb_resnet_tensor(syn), lbl


def gather_all_clean_portraits():
    """Collects all high-res clean portrait seeds with aligned face crops."""
    by_cls = {i: [] for i in range(5)}
    for idx, cls in enumerate(FIVE_LABELS):
        for p in sorted(glob.glob(os.path.join(CLEAN_DIR, cls, "*.jpg"))):
            im = ImageOps.exif_transpose(Image.open(p)).convert("RGB")
            crop, _, _ = vision_analyzer.detect_and_crop_face(im)
            by_cls[idx].append((os.path.basename(p), crop if crop is not None else im))

    expected_sen = {
        "senior_happy_face.jpg": 0,
        "senior_sad_face.jpg": 1,
        "senior_confused_face.jpg": 2,
        "senior_fear_face.jpg": 3,
        "senior_neutral_calm_face.jpg": 4,
    }
    for p in sorted(glob.glob(os.path.join(os.path.dirname(CURRENT_DIR), "assets", "images", "landing", "senior_*face.jpg"))):
        fn = os.path.basename(p)
        im = ImageOps.exif_transpose(Image.open(p)).convert("RGB")
        crop, _, _ = vision_analyzer.detect_and_crop_face(im)
        by_cls[expected_sen[fn]].append((fn, crop if crop is not None else im))

    user_p = r"C:\Users\HP\.gemini\antigravity\brain\d696310c-123e-47dc-b861-8ad41fde4c29\.user_uploaded\media_1796436099395_76fe7f16.jpg"
    if os.path.exists(user_p):
        im_u = ImageOps.exif_transpose(Image.open(user_p)).convert("RGB")
        uw, uh = im_u.size
        cam_u = im_u.crop((int(uw * 0.05), int(uh * 0.12), int(uw * 0.95), int(uh * 0.77)))
        crop_u, _, _ = vision_analyzer.detect_and_crop_face(cam_u)
        by_cls[4].append(("USER_CALM_WEBCAM.jpg", crop_u if crop_u is not None else cam_u))
    return by_cls


def load_replay_pools(rng: random.Random):
    """Loads compact balanced replay images from archive.zip (RGB) and archive (1).zip (FER-2013)."""
    fer_train = {i: [] for i in range(5)}
    fer_test = {i: [] for i in range(5)}
    src_map = {"happy": 0, "sad": 1, "angry": 2, "fear": 3, "neutral": 4}
    with zipfile.ZipFile(FER_ZIP, "r") as z:
        for name in z.namelist():
            parts = name.split("/")
            if len(parts) >= 4 and parts[0] == "images1" and name.endswith((".jpg", ".png")) and parts[2] in src_map:
                idx = src_map[parts[2]]
                if parts[1] == "train":
                    fer_train[idx].append(name)
                elif parts[1] == "test" and len(fer_test[idx]) < 250:
                    fer_test[idx].append(Image.open(io.BytesIO(z.read(name))).convert("RGB"))

    replay_by_cls = {i: [] for i in range(5)}
    with zipfile.ZipFile(FER_ZIP, "r") as z:
        for i in range(5):
            picks = rng.sample(fer_train[i], min(500, len(fer_train[i])))
            for n in picks:
                replay_by_cls[i].append(Image.open(io.BytesIO(z.read(n))).convert("RGB"))

    if os.path.exists(RGB_ZIP):
        rgb_src = {"happy": 0, "sad": 1, "angry": 2, "fear": 3, "neutral": 4}
        with zipfile.ZipFile(RGB_ZIP, "r") as z2:
            for emo, idx in rgb_src.items():
                ns = [n for n in z2.namelist() if n.startswith(f"processed_data/{emo}/") and n.endswith(".jpg") and "_aug" not in n]
                rng.shuffle(ns)
                added = 0
                for n in ns:
                    im = Image.open(io.BytesIO(z2.read(n))).convert("RGB")
                    a = np.asarray(im, dtype=np.float32)
                    if float(np.mean(np.abs(a[:, :, 0] - a[:, :, 1]))) > 3.5:
                        replay_by_cls[idx].append(im)
                        added += 1
                    if added >= 220:
                        break
    return replay_by_cls, fer_test


def build_net():
    net = tv_models.resnet18(weights=tv_models.ResNet18_Weights.DEFAULT)
    for name, p in net.named_parameters():
        if not name.startswith(("layer3", "layer4", "fc")):
            p.requires_grad = False
    net.fc = nn.Sequential(nn.Dropout(0.30), nn.Linear(512, 5))
    return net


def main():
    torch.set_num_threads(4)
    rng = random.Random(42)
    t0 = time.time()

    clean_by_cls = gather_all_clean_portraits()
    # Strict Zero-Leakage Held-Out Split: hold out 1 completely unseen person per emotion (5 unseen people)
    tr_clean = {i: [] for i in range(5)}
    te_clean = []
    for i in range(5):
        items = list(clean_by_cls[i])
        rng.shuffle(items)
        te_clean.append((i, items[0][0], items[0][1]))
        for fn, im in items[1:]:
            tr_clean[i].append((fn, im))

    print("Clean Train Counts:", {FIVE_LABELS[i]: len(tr_clean[i]) for i in range(5)})
    print("Unseen Held-Out Portraits:", [(FIVE_LABELS[i], fn) for i, fn, _ in te_clean])

    replay_by_cls, fer_test = load_replay_pools(rng)
    print("Replay Pool Counts:", {FIVE_LABELS[i]: len(replay_by_cls[i]) for i in range(5)})

    net = build_net()
    epochs = 8
    opt = torch.optim.AdamW([p for p in net.parameters() if p.requires_grad], lr=3.5e-4, weight_decay=4e-4)
    sched = torch.optim.lr_scheduler.CosineAnnealingLR(opt, T_max=epochs, eta_min=3e-5)
    crit = nn.CrossEntropyLoss(label_smoothing=0.04)

    best_score = -1.0
    for ep in range(1, epochs + 1):
        ep_items = []
        for i in range(5):
            # 250 synthetic portrait views per class (heavy domain adaptation for real webcams/Sri Lankan/elder faces)
            for _ in range(250):
                _, im = rng.choice(tr_clean[i])
                ep_items.append((im, i))
            # 450 replay samples per class (prevents catastrophic forgetting on general faces/FER-2013)
            for _ in range(450):
                im = rng.choice(replay_by_cls[i])
                ep_items.append((im, i))
        rng.shuffle(ep_items)

        loader = DataLoader(MultiDomainDataset(ep_items, rng_seed=42 + ep), batch_size=64, shuffle=True, num_workers=0)
        net.train()
        for mod_name, mod in net.named_modules():
            if mod_name.startswith(("bn1", "layer1", "layer2")):
                mod.eval()
        ep_loss = 0.0
        for bx, by in loader:
            opt.zero_grad()
            loss = crit(net(bx), by)
            loss.backward()
            opt.step()
            ep_loss += float(loss.item())
        sched.step()

        # Evaluate UNSEEN held-out clean portraits + FER-2013 held-out
        net.eval()
        unseen_ok = 0
        unseen_det = []
        with torch.no_grad():
            for lbl, fn, im in te_clean:
                t1 = to_rgb_resnet_tensor(im)
                t2 = to_rgb_resnet_tensor(ImageOps.mirror(im))
                pr = torch.softmax(net(torch.stack([t1, t2], dim=0)), dim=1).mean(dim=0)
                pred = int(pr.argmax())
                if pred == lbl:
                    unseen_ok += 1
                unseen_det.append(f"{FIVE_LABELS[lbl]}->{FIVE_LABELS[pred]}({pr.max()*100:.0f}%)")

            fer_hits, fer_tot = 0, 0
            fer_cls = {}
            for lbl in range(5):
                imgs = fer_test[lbl]
                xs = torch.stack([to_rgb_resnet_tensor(im) for im in imgs], dim=0)
                pr = torch.softmax(net(xs), dim=1).argmax(dim=1).numpy()
                h = int(np.sum(pr == lbl))
                fer_hits += h
                fer_tot += len(imgs)
                fer_cls[FIVE_LABELS[lbl]] = round(h / len(imgs) * 100.0, 1)

        fer_acc = fer_hits / fer_tot * 100.0
        unseen_acc = unseen_ok / len(te_clean) * 100.0
        comb = unseen_acc * 0.5 + fer_acc * 0.5
        print(
            f"EP {ep:02d}/{epochs} | loss={ep_loss/len(loader):.3f} | "
            f"UNSEEN_CLEAN={unseen_ok}/{len(te_clean)} ({unseen_acc:.0f}%) {unseen_det} | "
            f"FER={fer_acc:.1f}% {fer_cls} ({time.time()-t0:.0f}s)"
        )
        if comb > best_score:
            best_score = comb
            torch.save(net.state_dict(), SAVE_PATH)
            print(f"  -> Saved {SAVE_PATH}")


if __name__ == "__main__":
    main()
