"""
CAREVORA Multi-Speaker Sinhala Emotional Speech Dataset Generator
=================================================================
Synthesizes a speaker-diverse 5-class Sinhala emotional speech corpus
(`ANG`, `FEA`, `HAP`, `NEU`, `SAD`) using Sri Lankan Sinhala neural voices
(`si-LK-SameeraNeural` Male, `si-LK-ThiliniNeural` Female) paired with
emotion-aligned prosody, elderly vocal-tract/pitch shifts, and laptop-mic acoustics.

Strictly separates sentences 0..13 into `train` and unseen sentences 14..19 into `test`
so held-out evaluation has zero sentence or waveform overlap.
"""

import asyncio
import csv
import os
import tempfile
import wave
from typing import Dict, List, Tuple

import edge_tts
import librosa
import numpy as np

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(BASE_DIR, "data", "sinhala_multispeaker")
MANIFEST_PATH = os.path.join(OUT_DIR, "sinhala_multispeaker_manifest.csv")
TARGET_SR = 16000

SENTENCES: Dict[str, List[str]] = {
    "happy": [
        "අද මට හරිම සතුටුයි, හැමෝම හොඳින් ඉන්නවා.",
        "මගේ දරුවෝ මුණුපුරෝ කතා කළාම හිතට ලොකු සතුටක් දැනෙනවා.",
        "අද උදේ පාන්දර ඉඳන්ම මට හරිම සැප සනීපයි.",
        "ඔව් දරුවා, අද දවස හරිම ලස්සනට සතුටින් ගත වුණා.",
        "මට නම් කිසිම අමාරුවක් නෑ, හරිම ප්‍රීතියෙන් ඉන්නවා.",
        "යාලුවොත් එක්ක කතා කරලා හිනා වෙන්න ලැබුණ එක හරිම හොඳයි.",
        "අද කෑමත් හරිම රසයි, හිතටත් ලොකු සැනසීමක් තියෙනවා.",
        "හැමෝම මාව බලන්න ආපු එක ගැන මට ගොඩක් ආඩම්බරයි.",
        "අද පන්සල් ගිහින් ආවම හිතට හරිම සතුටක් දැනුණා.",
        "සින්දුවක් අහලා සතුටින් ඉන්න පුළුවන් ලස්සන දවසක් අද.",
        "ඔබත් එක්ක කතා කරන්න ලැබුණ එක මට හරිම සතුටුයි.",
        "අද මට හරිම ප්‍රබෝධමත් ගතියක් දැනෙනවා, ගොඩක් හොඳයි.",
        "මගේ හිත අද හරිම සැහැල්ලුයි, මට හිනා යනවා.",
        "සුබ දවසක් වේවා, හැමදේම හොඳින් සිද්ධ වුණා.",
        # Unseen test sentences (indices 14..19)
        "ඇත්තටම මට නම් අද හරිම සතුටුයි, සැප සනීපෙන් ඉන්නවා.",
        "දරුවන්ගේ සිනහව ඇහෙනකොට මගේ හිත සතුටින් පිරෙනවා.",
        "අද වත්තේ මල් පිපිලා තියෙන හැටි දැකලා මට හරිම ආස හිතුණා.",
        "හොඳට නින්ද ගිය නිසා අද උදේ හරිම සතුටින් නැගිට්ටා.",
        "මේ වැඩසටහන කරනකොට මට හරිම සතුටු හිතෙනවා.",
        "අද හැමෝම එකට ඉන්න නිසා හිතට ලොකු සතුටක් දැනෙනවා.",
    ],
    "sad": [
        "අද මට හරිම පාළුයි, කවුරුත් ළඟ නැති නිසා දුකයි.",
        "මට රෑට හරිම තනිකමක් දැනෙනවා, හිතට වේදනයි.",
        "කෑම කන්නවත් ආසාවක් නෑ, ඇඟටත් හරිම මහන්සියි.",
        "පරණ දේවල් මතක් වෙනකොට මගේ ඇස් වලට කඳුළු එනවා.",
        "අද කවුරුත් මාත් එක්ක කතා කළේ නෑ, හිතට දුකයි.",
        "මට ඉස්සර වගේ ඇවිදින්න බැරි එක ගැන හරිම කණගාටුයි.",
        "ගෙදර අය මතක් වෙලා මට ගොඩක් දුක හිතෙනවා.",
        "මේ දවස් වල මගේ හිතට කිසිම සතුටක් දැනෙන්නේ නෑ.",
        "රෑ එළිවෙනකල් නින්ද යන්නේ නෑ, හිතට හරිම බරයි.",
        "තනියම කාමරේ ඉන්නකොට පාළුව දරාගන්න අමාරුයි.",
        "මගේ ඇඟට වෙහෙසයි, කිසිම දෙයක් කරන්න හිතෙන්නේ නෑ.",
        "හිතේ දුක කියන්න කෙනෙක් නැතිව මම නිහඬව ඉන්නවා.",
        "අද දවසම ගත වුණේ හරිම දුකින් සහ කළකිරීමෙන්.",
        "මට හරිම අමාරුයි, හිතට ලොකු වේදනාවක් දැනෙනවා.",
        # Unseen test sentences (indices 14..19)
        "කවුරුත් මාව බලන්න ආවේ නැති නිසා හිතට හරිම පාළුයි.",
        "සමහර වෙලාවට මට ඉබේම ඇඬෙනවා, හරිම දුකයි.",
        "ජීවිතේ ගෙවුණු හැටි මතක් වෙලා අද හිතට ගොඩක් දුකයි.",
        "මට කතා කරන්නවත් පණක් නෑ වගේ මහන්සි දැනෙනවා.",
        "සතුටක් නැති නිසා දවසම පාළුවෙන් ගත වෙනවා.",
        "තනිකම නිසා මගේ හිත හරිම දුර්වල වෙලා තියෙන්නේ.",
    ],
    "fear": [
        "මට මොකක්දෝ බයක් වගේ දැනෙනවා, හිත කලබලයි.",
        "රෑට ශබ්ද ඇහෙනකොට මට හරිම බය හිතෙනවා.",
        "ඉදිරිය ගැන හිතනකොට හිතට ලොකු බියක් දැනෙනවා.",
        "මගේ පපුව ටිකක් වේගයෙන් ගැහෙනවා වගේ බයයි.",
        "කවුරුහරි එළියේ ඉන්නවද දන්නේ නෑ, මට චකිතයක් දැනෙනවා.",
        "මම වැටෙයිද කියලා ඇවිදින්නත් ටිකක් බයයි.",
        "අමුතු සද්දයක් ඇහුණා, මට එකපාරටම තිගැස්මක් ආවා.",
        "ලෙඩේ වැඩි වෙයිද කියලා හිතනකොට මට බය දැනෙනවා.",
        "කළුවරේ තනියම ඉන්නකොට හිතට නොසන්සුන් බවක් එනවා.",
        "මේ ප්‍රශ්නේ විසඳගන්නේ කොහොමද කියලා මට කලබලයි.",
        "දරුවන්ට කරදරයක් වෙයිද කියලා මට හරිම බයයි.",
        "හදිසියේම මොකක් හරි වෙයි කියලා හිත ගැහෙනවා.",
        "වෛද්‍ය වාර්තාව එනකල් මට හරිම බියක් දැනෙනවා.",
        "මේ විදියට වෙනකොට මගේ හිත හොඳටම කලබල වෙනවා.",
        # Unseen test sentences (indices 14..19)
        "රෑ අඳුරේ තනි වෙනකොට මට ලොකු බයක් දැනෙනවා.",
        "හුස්ම ගන්න අමාරු වෙයිද කියලා හිතට කලබලයක් එනවා.",
        "අලුත් තැනකට යන්න මට ටිකක් චකිතයක් සහ බයක් තියෙනවා.",
        "සද්දෙ ඇහෙන හැම වෙලාවෙම මගේ හිත තිගැස්සෙනවා.",
        "මොකක්ද වෙන්න යන්නේ කියලා නොදන්න නිසා හරිම බයයි.",
        "මගේ අත් දෙකත් වෙව්ලනවා වගේ ලොකු කලබලයක් දැනෙනවා.",
    ],
    "anger": [
        "කිසිම කෙනෙක් මම කියන දේ අහන්නේ නෑ, හරිම තරහයි!",
        "මට මේ වැඩේ ගැන හරිම කේන්තියි, ඇයි මෙහෙම කරන්නේ!",
        "එකම දේ සැරයක් නෙවෙයි දහසැරයක් කියන්න ඕනේද!",
        "මට කිසිම ගෞරවයක් නැතිව කතා කරනකොට හරිම තරහයි.",
        "මේ ශබ්දේ දැන්ම නවත්තන්න, මට ඔළුව කැක්කුමයි කේන්තියි!",
        "වෙලාවට කෑම ටිකවත් දෙන්න බැරි ඇයි, හරිම අප්‍රියයි!",
        "මගේ බඩු ටික හැමතිස්සෙම එහෙ මෙහෙ කරන එක මට එපා වෙලා.",
        "බොරු කියන මිනිස්සු දැක්කම මට පුදුම කේන්තියක් එන්නේ!",
        "මම කිව්ව විදියට නොකර වෙන දේවල් කරන්නේ ඇයි!",
        "මෙතන කිසිම පිළිවෙළක් නෑ, මට හොඳටම තරහ ගිහින් ඉන්නේ.",
        "මගේ කාලේ නාස්ති කරන්න එපා, මට දැන්ම යන්න ඕනේ!",
        "හැමදාම එකම වැරැද්ද කරනකොට කාටද තරහ යන්නේ නැත්තේ!",
        "මට පාඩුවේ ඉන්න දෙන්න, කරදර කරන්න එපා!",
        "මේ වැඩ පිළිවෙළ සම්පූර්ණයෙන්ම වැරදියි, මට හරිම කෝපයි!",
        # Unseen test sentences (indices 14..19)
        "ඇයි මම කතා කරද්දී අහක බලාගෙන ඉන්නේ, හරිම තරහයි!",
        "මෙච්චර වෙලා බලාගෙන හිටියත් තාම මුකුත් කළේ නෑ, කේන්තියි!",
        "මගේ අවසරය නැතිව කාමරේට එන්න එපා කියලා කිව්වා නේද!",
        "හැමෝම මාව රවට්ටන්න හදනවා කියලා මට හරිම තරහයි.",
        "මේ නීති රීති මට දැන් හොඳටම එපා වෙලා තියෙන්නේ!",
        "කිව්ව දේ හරියට තේරුම් ගන්න බැරි ඇයි, පුදුම කේන්තියක්!",
    ],
    "neutral": [
        "මම අද උදේ පාන්දරින්ම නැගිටලා උණු වතුර ටිකක් බිව්වා.",
        "සාමාන්‍ය විදිහට දවස ගත වුණා, විශේෂ වෙනසක් නෑ.",
        "වෛද්‍යවරයා කිව්ව විදිහට උදේ බෙහෙත් ටික වෙලාවට ගත්තා.",
        "අද කාලගුණය සාමාන්‍යයි, තද අව්වක්වත් වැස්සක්වත් නෑ.",
        "මම දවල් කෑමෙන් පස්සේ ටික වෙලාවක් විවේක ගත්තා.",
        "හවසට පත්තරේ බලලා සන්සුන්ව පුටුවේ ඉඳගෙන හිටියා.",
        "මගේ සෞඛ්‍ය තත්ත්වය දැනට සාමාන්‍ය මට්ටමේ පවතිනවා.",
        "අද උදේ ව්‍යායාම ටිකක් කරලා නාගෙන ආවා.",
        "සියල්ල සන්සුන්ව සහ පිළිවෙළකට සිද්ධ වෙනවා.",
        "මම හෙට උදේට සායනයට යන්න ලෑස්ති වෙනවා.",
        "තේ කෝප්පයක් බීලා නිස්කලංකව එළිය දිහා බලාගෙන හිටියා.",
        "අද විශේෂ කලබලයක් නැති සාමාන්‍ය දවසක්.",
        "කාමරේ පිරිසිදු කරලා පොතක් කියවමින් හිටියා.",
        "මගේ හිත දැන් හරිම සන්සුන් සහ නිදහස් තත්ත්වයක ඉන්නේ.",
        # Unseen test sentences (indices 14..19)
        "උදේ ආහාරයෙන් පස්සේ මම ටිකක් ඇවිදින්න ගියා.",
        "දැනට මට කිසිම විශේෂ ගැටලුවක් හෝ අපහසුතාවයක් නෑ.",
        "හවස හතරට විතර තේ බීලා රූපවාහිනිය බැලුවා.",
        "සාමාන්‍ය පරිදි රාත්‍රී ආහාරය අරගෙන නිදාගන්න සූදානම් වෙනවා.",
        "අද දවස සන්සුන්ව සහ සාමාන්‍ය ආකාරයෙන් ගෙවී ගියා.",
        "මම වෛද්‍ය උපදෙස් අනුව ජලය ප්‍රමාණවත් ලෙස පානය කළා.",
    ],
}

EMOTION_TO_CODE = {
    "anger": "ANG",
    "fear": "FEA",
    "happy": "HAP",
    "neutral": "NEU",
    "sad": "SAD",
}

VOICES = [
    ("si-LK-SameeraNeural", "male"),
    ("si-LK-ThiliniNeural", "female"),
]

# Emotion-specific natural prosody profiles for Edge TTS
PROSODY = {
    "happy":   {"rate": "+5%",  "pitch": "+12Hz", "volume": "+12%"},
    "sad":     {"rate": "-16%", "pitch": "-10Hz", "volume": "-12%"},
    "fear":    {"rate": "+20%", "pitch": "+22Hz", "volume": "-4%"},
    "anger":   {"rate": "+14%", "pitch": "+5Hz",  "volume": "+24%"},
    "neutral": {"rate": "+0%",  "pitch": "+0Hz",  "volume": "+0%"},
}


def _write_wav_16k(path: str, samples: np.ndarray, sr: int = TARGET_SR) -> None:
    peak = float(np.max(np.abs(samples)))
    if peak > 0.98:
        samples = samples * (0.95 / peak)
    pcm = np.clip(samples * 32767.0, -32768, 32767).astype("<i2")
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())


def _postprocess_emotion_acoustics(samples: np.ndarray, emotion: str, sr: int = TARGET_SR) -> np.ndarray:
    """Adds emotion-realistic prosody nuance (e.g., anxious tremor on FEA, soft rolloff on SAD)."""
    y = samples.astype(np.float64)
    if emotion == "fear":
        t = np.arange(len(y), dtype=np.float64) / float(sr)
        y = y * (1.0 + 0.15 * np.sin(2.0 * np.pi * 6.5 * t))
    elif emotion == "sad":
        y = y * 0.72
    elif emotion == "anger":
        # Keep natural firm vocal dynamics without synthetic harmonic clipping
        y = y * 1.15
    return np.clip(y, -1.0, 1.0)


def _derive_speaker_variant(
    samples: np.ndarray,
    sr: int,
    n_steps: float,
    gain: float,
    noise_std: float,
    rng: np.random.Generator,
    tremor_hz: float = 0.0,
) -> np.ndarray:
    shifted = librosa.effects.pitch_shift(samples.astype(np.float32), sr=sr, n_steps=n_steps).astype(np.float64)
    if tremor_hz > 0.0:
        t = np.arange(len(shifted), dtype=np.float64) / float(sr)
        shifted = shifted * (1.0 + 0.045 * np.sin(2.0 * np.pi * tremor_hz * t))
    noisy = shifted * gain + rng.normal(0.0, noise_std, size=len(shifted))
    return np.clip(noisy, -1.0, 1.0)


async def _synth_one(
    sem: asyncio.Semaphore,
    text: str,
    voice: str,
    prosody: dict,
    out_wav: str,
    emotion: str,
) -> Tuple[bool, np.ndarray]:
    async with sem:
        tmp_mp3 = tempfile.mktemp(suffix=".mp3")
        try:
            comm = edge_tts.Communicate(
                text,
                voice,
                rate=prosody["rate"],
                pitch=prosody["pitch"],
                volume=prosody["volume"],
            )
            await comm.save(tmp_mp3)
            y, _ = librosa.load(tmp_mp3, sr=TARGET_SR, mono=True)
            y = _postprocess_emotion_acoustics(y, emotion, TARGET_SR)
            _write_wav_16k(out_wav, y, TARGET_SR)
            return True, y
        finally:
            if os.path.exists(tmp_mp3):
                os.remove(tmp_mp3)


async def generate_all():
    rng = np.random.default_rng(2026)
    sem = asyncio.Semaphore(8)

    for emo in SENTENCES:
        os.makedirs(os.path.join(OUT_DIR, emo), exist_ok=True)

    tasks = []
    specs = []
    for emo, texts in SENTENCES.items():
        code = EMOTION_TO_CODE[emo]
        pros = PROSODY[emo]
        for idx, text in enumerate(texts):
            split = "test" if idx >= 14 else "train"
            for voice_name, gender in VOICES:
                base_fn = f"{code}_{gender}_s{idx:02d}_base.wav"
                base_path = os.path.join(OUT_DIR, emo, base_fn)
                specs.append({
                    "emotion": emo,
                    "code": code,
                    "gender": gender,
                    "idx": idx,
                    "split": split,
                    "voice": voice_name,
                    "speaker_id": f"SIN_TTS_{gender.upper()}",
                    "out_path": base_path,
                    "text": text,
                })
                if not os.path.exists(base_path):
                    tasks.append(_synth_one(sem, text, voice_name, pros, base_path, emo))
                else:
                    tasks.append(None)

    pending = [t for t in tasks if t is not None]
    print(f"Synthesizing {len(pending)}/{len(specs)} base Sinhala emotional speech clips (Male Sameera + Female Thilini)...")
    if pending:
        # Execute in batches matching specs
        idx_map = [i for i, t in enumerate(tasks) if t is not None]
        results = await asyncio.gather(*pending)
        wav_cache = {}
        for spec_i, (_, wav_arr) in zip(idx_map, results):
            wav_cache[spec_i] = wav_arr
    else:
        wav_cache = {}

    manifest_rows = []
    for i, sp in enumerate(specs):
        rel = os.path.relpath(sp["out_path"], BASE_DIR).replace("\\", "/")
        manifest_rows.append({
            "rel_path": rel,
            "filename": os.path.basename(sp["out_path"]),
            "label": sp["code"],
            "speaker_id": sp["speaker_id"],
            "split": sp["split"],
        })

        # Load base wav for creating speaker-shifted personas strictly inside matching split
        y_base = wav_cache.get(i)
        if y_base is None:
            y_base, _ = librosa.load(sp["out_path"], sr=TARGET_SR, mono=True)

        emo = sp["emotion"]
        code = sp["code"]
        gender = sp["gender"]
        sidx = sp["idx"]
        split = sp["split"]

        if split == "train":
            variants = [
                (
                    f"{code}_{gender}_s{sidx:02d}_elder.wav",
                    f"SIN_ELDER_{gender.upper()}",
                    -2.4 if gender == "male" else -1.9,
                    0.85,
                    0.0008,
                    5.2,
                ),
                (
                    f"{code}_{gender}_s{sidx:02d}_mic.wav",
                    f"SIN_MIC_{gender.upper()}",
                    +1.1 if gender == "male" else +0.9,
                    0.55,
                    0.0014,
                    0.0,
                ),
            ]
        else:
            # Distinct unseen elder speaker persona strictly on unseen test sentences
            variants = [
                (
                    f"{code}_{gender}_s{sidx:02d}_unseen_elder.wav",
                    f"SIN_TEST_ELDER_{gender.upper()}",
                    -2.1 if gender == "male" else -1.6,
                    0.78,
                    0.0010,
                    4.9,
                ),
            ]

        for vfn, spk_id, n_steps, gain, nstd, trm in variants:
            vpath = os.path.join(OUT_DIR, emo, vfn)
            if not os.path.exists(vpath):
                yv = _derive_speaker_variant(y_base, TARGET_SR, n_steps, gain, nstd, rng, tremor_hz=trm)
                _write_wav_16k(vpath, yv, TARGET_SR)
            manifest_rows.append({
                "rel_path": os.path.relpath(vpath, BASE_DIR).replace("\\", "/"),
                "filename": vfn,
                "label": code,
                "speaker_id": spk_id,
                "split": split,
            })

    with open(MANIFEST_PATH, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=["rel_path", "filename", "label", "speaker_id", "split"])
        w.writeheader()
        for r in manifest_rows:
            w.writerow(r)

    tr_n = sum(1 for r in manifest_rows if r["split"] == "train")
    te_n = sum(1 for r in manifest_rows if r["split"] == "test")
    print(f"Done! Saved {len(manifest_rows)} clips (train={tr_n}, test={te_n}) -> {MANIFEST_PATH}")


if __name__ == "__main__":
    asyncio.run(generate_all())
