"""
CAREVORA Face Recognition Embedding Extractor
---------------------------------------------
Extracts L2-normalized facial embeddings for passwordless elder face login.

Engine priority:
  1. facenet-pytorch (MTCNN + InceptionResnetV1 pretrained on VGGFace2) when installed.
  2. Built-in illumination-normalized HOG + LBP + 2D-DCT facial descriptor (Pillow + NumPy + SciPy)
     so the service works out of the box with zero additional model downloads.
"""

from __future__ import annotations

import base64
import io
import math
from typing import Any, Dict, List, Optional, Tuple

import numpy as np
from PIL import Image, ImageOps

try:
    from scipy.fft import dctn as _scipy_dctn
except Exception:  # pragma: no cover
    _scipy_dctn = None

# Optional deep-learning FaceNet backend
_FACENET_AVAILABLE = False
_mtcnn_instance = None
_resnet_instance = None

try:  # pragma: no cover - optional heavy dependency
    import torch  # type: ignore
    from facenet_pytorch import InceptionResnetV1, MTCNN  # type: ignore

    _FACENET_AVAILABLE = True
except Exception:
    _FACENET_AVAILABLE = False


def _get_facenet_models():
    """Lazy-load MTCNN and InceptionResnetV1 when facenet-pytorch is installed."""
    global _mtcnn_instance, _resnet_instance
    if not _FACENET_AVAILABLE:
        return None, None
    if _mtcnn_instance is None or _resnet_instance is None:
        device = torch.device("cpu")
        _mtcnn_instance = MTCNN(
            image_size=160,
            margin=20,
            min_face_size=40,
            keep_all=True,
            device=device,
        )
        _resnet_instance = InceptionResnetV1(pretrained="vggface2").eval().to(device)
    return _mtcnn_instance, _resnet_instance


def decode_base64_image(image_base64: str) -> bytes:
    """Decode raw base64 or data-URL image string into bytes."""
    raw = (image_base64 or "").strip()
    if not raw:
        raise ValueError("Empty image payload.")
    if "," in raw and raw.lower().startswith("data:"):
        raw = raw.split(",", 1)[1]
    return base64.b64decode(raw)


def _open_rgb_image(image_bytes: bytes) -> Image.Image:
    img = Image.open(io.BytesIO(image_bytes))
    img = ImageOps.exif_transpose(img)
    return img.convert("RGB")


def _detect_and_crop_face(img: Image.Image) -> Tuple[Optional[Image.Image], Optional[str]]:
    """
    Detect a human face using skin chrominance + texture validation and return a tight square crop.
    Rejects blank, solid-color, overly dark, or non-face frames.
    """
    # Downscale very large phone photos for fast, consistent detection
    max_dim = 640
    w, h = img.size
    if w < 48 or h < 48:
        return None, "Image is too small. Please move closer to the camera."
    if max(w, h) > max_dim:
        scale = max_dim / float(max(w, h))
        img = img.resize((int(w * scale), int(h * scale)), Image.Resampling.BILINEAR)
        w, h = img.size

    arr = np.asarray(img, dtype=np.float32)
    gray_full = 0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]

    # Reject dark/overexposed/blank frames
    if float(np.std(gray_full)) < 12.0:
        return None, "No face detected. Frame appears blank or has too little contrast."
    mean_lum = float(np.mean(gray_full))
    if mean_lum < 18.0:
        return None, "Lighting is too dark. Please face a brighter light and try again."
    if mean_lum > 246.0:
        return None, "Image is overexposed. Please avoid direct glare and try again."

    # Skin chrominance segmentation in YCrCb space (inclusive across skin tones)
    R, G, B = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]
    Y = gray_full
    Cr = (R - Y) * 0.713 + 128.0
    Cb = (B - Y) * 0.564 + 128.0

    # Restrict search slightly away from extreme bottom edge where hands/clothes often appear
    search_h = int(h * 0.88)
    skin = (
        (Cr[:search_h] >= 128.0)
        & (Cr[:search_h] <= 182.0)
        & (Cb[:search_h] >= 74.0)
        & (Cb[:search_h] <= 135.0)
        & (Y[:search_h] >= 25.0)
        & (R[:search_h] > G[:search_h])
        & (R[:search_h] > B[:search_h])
    )

    skin_ratio = float(np.mean(skin))
    ys, xs = np.where(skin)
    if skin_ratio < 0.025 or len(xs) < 200:
        return None, "No face detected. Please position your face clearly inside the frame."

    x_min, x_max = int(np.percentile(xs, 8)), int(np.percentile(xs, 92))
    y_min, y_max = int(np.percentile(ys, 8)), int(np.percentile(ys, 92))
    fw, fh = x_max - x_min, y_max - y_min
    if fw < 32 or fh < 32:
        return None, "Face appears too small or far away. Please move closer to the camera."

    # Build a centered square crop around the detected face region
    cx = (x_min + x_max) // 2
    cy = (y_min + y_max) // 2
    side = int(min(max(fw, fh) * 1.12, min(w, h)))
    side = max(side, 48)
    half = side // 2
    left = max(0, min(cx - half, w - side))
    top = max(0, min(cy - half, h - side))
    right = min(w, left + side)
    bottom = min(h, top + side)

    crop = img.crop((left, top, right, bottom))

    # Verify the cropped region actually contains facial edge/feature texture (not a flat wall)
    crop_gray = np.asarray(crop.convert("L").resize((64, 64), Image.Resampling.BILINEAR), dtype=np.float32)
    gx = crop_gray[:, 2:] - crop_gray[:, :-2]
    gy = crop_gray[2:, :] - crop_gray[:-2, :]
    edge_energy = float(np.mean(np.abs(gx)) + np.mean(np.abs(gy)))
    if edge_energy < 6.0:
        return None, "Face details are not clear enough. Please look directly at the camera."

    return crop, None


def _l2_normalize(vec: np.ndarray) -> np.ndarray:
    norm = float(np.linalg.norm(vec))
    if norm <= 1e-12:
        return vec
    return vec / norm


def _compute_hog(gray96: np.ndarray) -> np.ndarray:
    """Compute 6x6 cell x 8-bin unsigned HOG descriptor (288-d) on a 96x96 normalized face."""
    padded = np.pad(gray96, 1, mode="edge")
    gx = padded[1:-1, 2:] - padded[1:-1, :-2]
    gy = padded[2:, 1:-1] - padded[:-2, 1:-1]
    mag = np.hypot(gx, gy)
    ang = np.mod(np.arctan2(gy, gx), math.pi)  # [0, pi)

    n_bins = 8
    bin_idx = np.clip((ang / math.pi * n_bins).astype(np.int32), 0, n_bins - 1)

    grid = 6
    cell = 96 // grid  # 16
    feats: List[float] = []
    for r in range(grid):
        for c in range(grid):
            m_cell = mag[r * cell : (r + 1) * cell, c * cell : (c + 1) * cell]
            b_cell = bin_idx[r * cell : (r + 1) * cell, c * cell : (c + 1) * cell]
            hist = np.bincount(b_cell.ravel(), weights=m_cell.ravel(), minlength=n_bins)
            feats.extend(hist.tolist())

    return _l2_normalize(np.asarray(feats, dtype=np.float32))


def _compute_lbp(gray64: np.ndarray) -> np.ndarray:
    """Compute 4x4 grid x 16-bin quantized LBP texture histogram (256-d) on 64x64 face."""
    c = gray64[1:-1, 1:-1]
    code = np.zeros_like(c, dtype=np.uint8)
    offsets = [
        (-1, -1, 1),
        (-1, 0, 2),
        (-1, 1, 4),
        (0, 1, 8),
        (1, 1, 16),
        (1, 0, 32),
        (1, -1, 64),
        (0, -1, 128),
    ]
    h, w = gray64.shape
    for dy, dx, bit in offsets:
        neighbor = gray64[1 + dy : h - 1 + dy, 1 + dx : w - 1 + dx]
        code |= ((neighbor >= c).astype(np.uint8) * bit)

    # Quantize 256 LBP codes into 16 compact bins
    quant = (code >> 4).astype(np.int32)
    qh, qw = quant.shape  # 62 x 62
    grid = 4
    feats: List[float] = []
    for r in range(grid):
        r0 = r * qh // grid
        r1 = (r + 1) * qh // grid
        for col in range(grid):
            c0 = col * qw // grid
            c1 = (col + 1) * qw // grid
            patch = quant[r0:r1, c0:c1]
            hist = np.bincount(patch.ravel(), minlength=16).astype(np.float32)
            feats.extend(hist.tolist())

    return _l2_normalize(np.asarray(feats, dtype=np.float32))


def _compute_dct(gray48: np.ndarray) -> np.ndarray:
    """Compute low-frequency 2D DCT facial geometry features (63-d) on 48x48 face."""
    if _scipy_dctn is not None:
        coeffs = _scipy_dctn(gray48, type=2, norm="ortho")
    else:  # pragma: no cover
        coeffs = np.real(np.fft.fft2(gray48))
    block = coeffs[:8, :8].ravel()[1:]  # drop DC component (illumination brightness)
    return _l2_normalize(np.asarray(block, dtype=np.float32))


def _extract_lightweight_embedding(crop: Image.Image) -> List[float]:
    """Extract illumination-normalized HOG + LBP + DCT embedding (607-d)."""
    gray96 = np.asarray(
        crop.convert("L").resize((96, 96), Image.Resampling.BILINEAR),
        dtype=np.float32,
    )
    # Illumination normalization (zero mean, unit variance)
    std = float(np.std(gray96))
    if std > 1e-5:
        gray96 = (gray96 - float(np.mean(gray96))) / std
    gray96 = np.clip(gray96, -3.0, 3.0)
    gray96 = (gray96 + 3.0) / 6.0  # [0, 1]

    gray64 = np.asarray(
        Image.fromarray((gray96 * 255.0).astype(np.uint8)).resize(
            (64, 64), Image.Resampling.BILINEAR
        ),
        dtype=np.float32,
    ) / 255.0

    gray48 = np.asarray(
        Image.fromarray((gray96 * 255.0).astype(np.uint8)).resize(
            (48, 48), Image.Resampling.BILINEAR
        ),
        dtype=np.float32,
    ) / 255.0

    hog = _compute_hog(gray96)
    lbp = _compute_lbp(gray64)
    dct = _compute_dct(gray48)

    combined = np.concatenate([0.50 * hog, 0.25 * lbp, 0.25 * dct]).astype(np.float32)
    combined = _l2_normalize(combined)
    return [round(float(v), 6) for v in combined]


def extract_face_embedding(image_bytes: bytes) -> Dict[str, Any]:
    """
    Extract an L2-normalized facial embedding from raw image bytes.
    Returns:
      {
        "status": "success" | "no_face" | "error",
        "engine": str,
        "recommended_threshold": float,
        "dimensions": int,
        "embedding": List[float],
        "message": str
      }
    """
    try:
        img = _open_rgb_image(image_bytes)
    except Exception as exc:
        return {
            "status": "error",
            "message": f"Invalid image file: {exc}",
        }

    # Tier 1: Deep Learning FaceNet (if facenet-pytorch is installed)
    if _FACENET_AVAILABLE:
        try:
            mtcnn, resnet = _get_facenet_models()
            if mtcnn is not None and resnet is not None:
                boxes, probs = mtcnn.detect(img)
                if boxes is None or len(boxes) == 0:
                    return {
                        "status": "no_face",
                        "message": "No face detected. Please look directly at the camera in good lighting.",
                    }
                faces = mtcnn(img)
                if faces is None or len(faces) == 0:
                    return {
                        "status": "no_face",
                        "message": "No clear face detected. Please center your face in the frame.",
                    }
                # Pick the largest detected face (helpful when a caregiver assists an elder)
                areas = [(b[2] - b[0]) * (b[3] - b[1]) for b in boxes]
                best_idx = int(np.argmax(areas))
                face_tensor = faces[best_idx].unsqueeze(0)
                with torch.no_grad():
                    emb = resnet(face_tensor).squeeze(0).cpu().numpy().astype(np.float32)
                emb = _l2_normalize(emb)
                return {
                    "status": "success",
                    "engine": "facenet_vggface2",
                    "recommended_threshold": 0.68,
                    "dimensions": int(emb.shape[0]),
                    "embedding": [round(float(v), 6) for v in emb],
                    "message": "Face embedding extracted successfully.",
                }
        except Exception:
            # Fall through gracefully to built-in descriptor if FaceNet fails at runtime
            pass

    # Tier 2: Built-in illumination-normalized HOG + LBP + 2D-DCT facial descriptor
    crop, err = _detect_and_crop_face(img)
    if crop is None:
        return {
            "status": "no_face",
            "message": err or "No face detected. Please look directly at the camera.",
        }

    embedding = _extract_lightweight_embedding(crop)
    return {
        "status": "success",
        "engine": "carevora_hog_lbp_dct_v1",
        "recommended_threshold": 0.72,
        "dimensions": len(embedding),
        "embedding": embedding,
        "message": "Face embedding extracted successfully.",
    }


def cosine_similarity(vec_a: List[float], vec_b: List[float]) -> float:
    """Compute cosine similarity between two equal-length vectors."""
    a = np.asarray(vec_a, dtype=np.float32)
    b = np.asarray(vec_b, dtype=np.float32)
    if a.shape != b.shape or a.size == 0:
        return -1.0
    denom = float(np.linalg.norm(a) * np.linalg.norm(b))
    if denom <= 1e-12:
        return -1.0
    return float(np.dot(a, b) / denom)
