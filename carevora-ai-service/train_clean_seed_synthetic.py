"""
Clean Seed + 25x Synthetic Domain Expansion Trainer for Carevora 5-Class Facial Emotion.

Usage:
  1. Place 20-40 clear, accurately labeled photos in each subfolder of:
       C:\\Users\\HP\\Downloads\\clean_faces\\{happy,sad,angry,fear,calm}
  2. Run:
       python train_clean_seed_synthetic.py
  3. The script performs a strict 80/20 subject/image split BEFORE generating
     25x synthetic lighting/pose/webcam variations on the training split only
     (preventing data leakage), fine-tunes ResNet18, and saves clean_seed_emotion.pth.
"""

import argparse
import os
import random
import time

import numpy as np
import torch
import torch.nn as nn
import torchvision.models as tv_models
from PIL import Image, ImageFilter, ImageOps
from torch.utils.data import DataLoader, TensorDataset

import vision_analyzer

FIVE_LABELS = ["happy", "sad", "angry", "fear", "calm"]
CURRENT_DIR = os.path.dirname(os.path.abspath(__file__))
SAVE_PATH = os.path.join(CURRENT_DIR, "clean_seed_emotion.pth")
IMAGENET_MEAN = torch.tensor([0.485, 0.456, 0.406], dtype=torch.float32).view(3, 1, 1)
IMAGENET_STD = torch.tensor([0.229, 0.224, 0.225], dtype=torch.float32).view(3, 1, 1)


def to_tensor(pil_img: Image.Image) -> torch.Tensor:
    g = ImageOps.autocontrast(pil_img.convert("L").resize((96, 96), Image.Resampling.BILINEAR), cutoff=1)
    rgb = np.asarray(g.convert("RGB"), dtype=np.float32) / 255.0
    t = torch.from_numpy(rgb).permute(2, 0, 1)
    return (t - IMAGENET_MEAN) / IMAGENET_STD


def synthesize_variants(crop: Image.Image, rng: random.Random, n_variants: int = 25):
    variants = [crop, ImageOps.mirror(crop)]
    for _ in range(max(0, n_variants - 2)):
        im = crop
        if rng.random() < 0.5:
            im = ImageOps.mirror(im)
        # Centered scale jitter (preserves eyes/brows/mouth)
        sc = rng.uniform(0.88, 1.0)
        w, h = im.size
        nw, nh = int(w * sc), int(h * sc)
        x0 = max(0, (w - nw) // 2 + rng.randint(-3, 3))
        y0 = max(0, (h - nh) // 2 + rng.randint(-3, 3))
        x0 = min(x0, max(0, w - nw))
        y0 = min(y0, max(0, h - nh))
        im = im.crop((x0, y0, x0 + nw, y0 + nh)).resize((96, 96), Image.Resampling.BILINEAR)
        if rng.random() < 0.65:
            im = im.rotate(rng.uniform(-10.0, 10.0), resample=Image.Resampling.BILINEAR)
        if rng.random() < 0.45:
            im = im.filter(ImageFilter.GaussianBlur(rng.uniform(0.3, 0.8)))
        arr = np.asarray(im, dtype=np.float32)
        arr = np.clip(arr * rng.uniform(0.80, 1.22) + rng.uniform(-18.0, 18.0), 0, 255).astype(np.uint8)
        variants.append(Image.fromarray(arr))
    return variants


def load_seed_folder(data_dir: str):
    per_class = {i: [] for i in range(len(FIVE_LABELS))}
    for idx, cls_name in enumerate(FIVE_LABELS):
        folder = os.path.join(data_dir, cls_name)
        if not os.path.isdir(folder):
            continue
        for fname in sorted(os.listdir(folder)):
            if not fname.lower().endswith((".jpg", ".jpeg", ".png", ".webp")):
                continue
            fpath = os.path.join(folder, fname)
            im = ImageOps.exif_transpose(Image.open(fpath)).convert("RGB")
            crop, _, _ = vision_analyzer.detect_and_crop_face(im)
            per_class[idx].append(crop if crop is not None else im)
    return per_class


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--data-dir", default=r"C:\Users\HP\Downloads\clean_faces")
    parser.add_argument("--variants", type=int, default=25)
    parser.add_argument("--epochs", type=int, default=12)
    args = parser.parse_args()

    per_class = load_seed_folder(args.data_dir)
    counts = {FIVE_LABELS[i]: len(per_class[i]) for i in range(5)}
    print("Loaded clean seed counts:", counts)
    missing = [k for k, v in counts.items() if v < 5]
    if missing:
        raise SystemExit(
            f"Need at least 5 clean photos (20-40 recommended) in every class under {args.data_dir}. "
            f"Currently missing/insufficient: {missing}"
        )

    rng = random.Random(42)
    train_x, train_y = [], []
    val_items = []
    for idx, imgs in per_class.items():
        shuffled = list(imgs)
        rng.shuffle(shuffled)
        n_val = max(1, int(len(shuffled) * 0.20))
        val_split, tr_split = shuffled[:n_val], shuffled[n_val:]
        for v_im in val_split:
            val_items.append((v_im, idx))
        for t_im in tr_split:
            for syn in synthesize_variants(t_im, rng, n_variants=args.variants):
                train_x.append(to_tensor(syn))
                train_y.append(idx)

    X_tr = torch.stack(train_x, dim=0)
    y_tr = torch.tensor(train_y, dtype=torch.long)
    print(f"Prepared {len(X_tr)} synthetic-expanded train samples & {len(val_items)} strict held-out val samples.")

    torch.set_num_threads(4)
    net = tv_models.resnet18(weights=tv_models.ResNet18_Weights.DEFAULT)
    for name, p in net.named_parameters():
        if not name.startswith(("layer3", "layer4", "fc")):
            p.requires_grad = False
    net.fc = nn.Sequential(nn.Dropout(0.30), nn.Linear(512, 5))

    loader = DataLoader(TensorDataset(X_tr, y_tr), batch_size=32, shuffle=True)
    opt = torch.optim.AdamW([p for p in net.parameters() if p.requires_grad], lr=3e-4, weight_decay=3e-4)
    sched = torch.optim.lr_scheduler.CosineAnnealingLR(opt, T_max=args.epochs, eta_min=3e-5)
    crit = nn.CrossEntropyLoss(label_smoothing=0.03)

    best_acc = -1.0
    t0 = time.time()
    for ep in range(1, args.epochs + 1):
        net.train()
        for mod_name, mod in net.named_modules():
            if mod_name.startswith(("bn1", "layer1", "layer2")):
                mod.eval()
        for bx, by in loader:
            opt.zero_grad()
            loss = crit(net(bx), by)
            loss.backward()
            opt.step()
        sched.step()

        net.eval()
        hits = 0
        per_cls_ok = {c: [0, 0] for c in FIVE_LABELS}
        with torch.no_grad():
            for v_im, lbl in val_items:
                t1 = to_tensor(v_im)
                t2 = to_tensor(ImageOps.mirror(v_im))
                pr = torch.softmax(net(torch.stack([t1, t2], dim=0)), dim=1).mean(dim=0)
                pred = int(pr.argmax())
                cname = FIVE_LABELS[lbl]
                per_cls_ok[cname][1] += 1
                if pred == lbl:
                    hits += 1
                    per_cls_ok[cname][0] += 1
        val_acc = hits / len(val_items) * 100.0
        breakdown = {k: f"{v[0]}/{v[1]} ({(v[0]/v[1]*100 if v[1] else 0):.0f}%)" for k, v in per_cls_ok.items()}
        print(f"EP {ep:02d}/{args.epochs} | Held-Out Val Acc={val_acc:.1f}% {breakdown} ({time.time()-t0:.0f}s)")
        if val_acc >= best_acc:
            best_acc = val_acc
            torch.save(net.state_dict(), SAVE_PATH)
    print(f"Finished. Best Held-Out Validation Accuracy: {best_acc:.1f}% -> Saved: {SAVE_PATH}")


if __name__ == "__main__":
    main()
