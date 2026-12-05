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
from torch.utils.data import Dataset, DataLoader

import vision_analyzer

ZIP_PATH = r"C:\Users\HP\Downloads\archive (1).zip"
CURRENT_DIR = os.path.dirname(os.path.abspath(__file__))
RESNET_SAVE_PATH = os.path.join(CURRENT_DIR, "resnet18_emotion_synthetic.pth")

FIVE_LABELS = ["happy", "sad", "angry", "fear", "calm"]
FER_SRC = [("happy", 0), ("sad", 1), ("angry", 2), ("fear", 3), ("neutral", 4)]

IMAGENET_MEAN = torch.tensor([0.485, 0.456, 0.406], dtype=torch.float32).view(3, 1, 1)
IMAGENET_STD = torch.tensor([0.229, 0.224, 0.225], dtype=torch.float32).view(3, 1, 1)


def apply_webcam_synthetic_aug(img: Image.Image, rng: random.Random) -> Image.Image:
    """Generates clean synthetic webcam/lighting/tilt variations from 48x48 FER images."""
    if rng.random() < 0.50:
        img = ImageOps.mirror(img)

    if rng.random() < 0.55:
        scale = rng.uniform(0.88, 1.0)
        w, h = img.size
        nw, nh = int(w * scale), int(h * scale)
        cx, cy = w // 2 + rng.randint(-2, 2), h // 2 + rng.randint(-2, 2)
        x0 = max(0, min(w - nw, cx - nw // 2))
        y0 = max(0, min(h - nh, cy - nh // 2))
        img = img.crop((x0, y0, x0 + nw, y0 + nh))

    img = img.resize((80, 80), Image.Resampling.BILINEAR)

    if rng.random() < 0.50:
        img = img.rotate(rng.uniform(-10.0, 10.0), resample=Image.Resampling.BILINEAR)

    if rng.random() < 0.45:
        img = img.filter(ImageFilter.GaussianBlur(rng.uniform(0.30, 0.70)))

    arr = np.asarray(img, dtype=np.float32)
    arr = arr * rng.uniform(0.84, 1.18) + rng.uniform(-14.0, 14.0)
    if rng.random() < 0.35:
        gx = np.linspace(rng.uniform(-12.0, 12.0), rng.uniform(-12.0, 12.0), 80, dtype=np.float32)[None, :]
        arr = arr + gx
    arr = np.clip(arr, 0, 255).astype(np.uint8)
    out = Image.fromarray(arr, mode="L")
    if rng.random() < 0.45:
        out = ImageOps.autocontrast(out, cutoff=rng.randint(1, 2))
    return out


def pil_to_resnet_tensor(gray_pil: Image.Image) -> torch.Tensor:
    g = gray_pil.convert("L").resize((80, 80), Image.Resampling.BILINEAR)
    g = ImageOps.autocontrast(g, cutoff=1)
    rgb = np.asarray(g.convert("RGB"), dtype=np.float32) / 255.0
    t = torch.from_numpy(rgb).permute(2, 0, 1)
    return (t - IMAGENET_MEAN) / IMAGENET_STD


class SyntheticResNetDataset(Dataset):
    def __init__(self, samples, eval_mode=False):
        self.samples = samples
        self.eval_mode = eval_mode
        self.rng = random.Random(101)

    def __len__(self):
        return len(self.samples)

    def __getitem__(self, idx):
        arr_u8, label = self.samples[idx]
        img = Image.fromarray(arr_u8, mode="L")
        if not self.eval_mode:
            img = apply_webcam_synthetic_aug(img, self.rng)
        else:
            img = ImageOps.autocontrast(img.resize((80, 80), Image.Resampling.BILINEAR), cutoff=1)
        rgb = np.asarray(img.convert("RGB"), dtype=np.float32) / 255.0
        t = torch.from_numpy(rgb).permute(2, 0, 1)
        return (t - IMAGENET_MEAN) / IMAGENET_STD, label


def build_resnet_model():
    net = tv_models.resnet18(weights=tv_models.ResNet18_Weights.DEFAULT)
    for name, param in net.named_parameters():
        if not name.startswith(("layer3", "layer4", "fc")):
            param.requires_grad = False
    net.fc = nn.Sequential(
        nn.Dropout(0.35),
        nn.Linear(512, 5),
    )
    return net


def load_fer_5class():
    train_by_cls = {i: [] for i in range(5)}
    test_by_cls = {i: [] for i in range(5)}
    src_map = dict(FER_SRC)
    with zipfile.ZipFile(ZIP_PATH, "r") as z:
        for name in z.namelist():
            parts = name.split("/")
            if len(parts) >= 4 and parts[0] == "images1" and name.endswith((".jpg", ".png")):
                split, emo = parts[1], parts[2]
                if emo not in src_map:
                    continue
                idx = src_map[emo]
                arr = np.asarray(
                    Image.open(io.BytesIO(z.read(name))).convert("L").resize((48, 48), Image.Resampling.BILINEAR),
                    dtype=np.uint8,
                )
                if split == "train":
                    train_by_cls[idx].append(arr)
                elif split == "test":
                    test_by_cls[idx].append(arr)
    return train_by_cls, test_by_cls


def evaluate(net, test_by_cls):
    net.eval()
    total_ok = 0
    total_n = 0
    per_cls = {}
    for cls_idx, cls_name in enumerate(FIVE_LABELS):
        imgs = test_by_cls[cls_idx][:400]
        xs = torch.stack([
            pil_to_resnet_tensor(Image.fromarray(a, mode="L"))
            for a in imgs
        ], dim=0)
        xs_f = torch.flip(xs, dims=[3])
        with torch.no_grad():
            pr = (0.5 * torch.softmax(net(xs), dim=1) + 0.5 * torch.softmax(net(xs_f), dim=1)).numpy()
        preds = pr.argmax(axis=1)
        hits = int(np.sum(preds == cls_idx))
        per_cls[cls_name] = hits / len(imgs) * 100.0
        total_ok += hits
        total_n += len(imgs)
    fer_acc = total_ok / total_n * 100.0

    # Check Senior Portraits (raw ResNet without AU overrides)
    expected = {
        "senior_confused_face.jpg": "angry",
        "senior_fear_face.jpg": "fear",
        "senior_happy_face.jpg": "happy",
        "senior_neutral_calm_face.jpg": "calm",
        "senior_sad_face.jpg": "sad",
    }
    sen_ok = 0
    sen_det = {}
    for p in sorted(glob.glob(os.path.join(os.path.dirname(CURRENT_DIR), "assets", "images", "landing", "senior_*face.jpg"))):
        fn = os.path.basename(p)
        crop, _, _ = vision_analyzer.detect_and_crop_face(ImageOps.exif_transpose(Image.open(p)).convert("RGB"))
        xs = torch.stack([pil_to_resnet_tensor(crop), pil_to_resnet_tensor(ImageOps.mirror(crop))], dim=0)
        with torch.no_grad():
            pr = torch.softmax(net(xs), dim=1).mean(dim=0).numpy()
        pred = FIVE_LABELS[int(pr.argmax())]
        if pred == expected.get(fn):
            sen_ok += 1
        sen_det[fn] = f"{pred}({round(float(pr.max()*100), 1)}%)"
    return fer_acc, per_cls, sen_ok, sen_det


def main():
    torch.set_num_threads(4)
    rng = random.Random(42)
    t0 = time.time()
    print("Loading 5-class FER-2013 dataset...")
    train_by_cls, test_by_cls = load_fer_5class()
    print({FIVE_LABELS[k]: len(v) for k, v in train_by_cls.items()})

    net = build_resnet_model()
    epochs = 7
    per_class_quota = 1500  # 7,500 balanced synthetic samples per epoch -> 52,500 across 7 epochs
    optimizer = torch.optim.AdamW(
        [p for p in net.parameters() if p.requires_grad],
        lr=3.5e-4,
        weight_decay=5e-4,
    )
    scheduler = torch.optim.lr_scheduler.CosineAnnealingLR(optimizer, T_max=epochs, eta_min=3e-5)
    criterion = nn.CrossEntropyLoss(label_smoothing=0.04)

    best_fer = 0.0
    for ep in range(1, epochs + 1):
        ep_samples = []
        for c_idx in range(5):
            pool = train_by_cls[c_idx]
            chosen = rng.sample(pool, min(per_class_quota, len(pool)))
            for a in chosen:
                ep_samples.append((a, c_idx))
        rng.shuffle(ep_samples)

        ds = SyntheticResNetDataset(ep_samples, eval_mode=False)
        loader = DataLoader(ds, batch_size=64, shuffle=True, num_workers=0)

        net.train()
        for mod_name, mod in net.named_modules():
            if mod_name.startswith(("bn1", "layer1", "layer2")):
                mod.eval()

        ep_loss = 0.0
        for bx, by in loader:
            optimizer.zero_grad()
            out = net(bx)
            loss = criterion(out, by)
            loss.backward()
            optimizer.step()
            ep_loss += float(loss.item())

        scheduler.step()
        fer_acc, per_cls, sen_ok, s_det = evaluate(net, test_by_cls)
        print(
            f"EP {ep:02d}/{epochs} | loss={ep_loss/len(loader):.3f} | "
            f"FER 5-cls={fer_acc:.2f}% { {k: round(v,1) for k,v in per_cls.items()} } | "
            f"RawSeniors={sen_ok}/5 ({time.time()-t0:.0f}s)"
        )
        if fer_acc > best_fer:
            best_fer = fer_acc
            torch.save(net.state_dict(), RESNET_SAVE_PATH)
            print(f"  -> Saved best {RESNET_SAVE_PATH} (FER={best_fer:.2f}%) {s_det}")


if __name__ == "__main__":
    main()
