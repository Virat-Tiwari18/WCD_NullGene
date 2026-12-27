"""Turn raw ComfyUI output into game-ready files.

usage (with ComfyUI's own Python): python tools/prepare_assets.py
In:  .local/comfy/raw/tex_*.png and .local/comfy/audio/*.flac
Out: assets/textures/*.png  (tileable, lighting flattened)  and  assets/audio/*.wav, *.ogg  (trimmed, levelled, loops closed)
"""
import pathlib
import numpy as np
import soundfile as sf
from PIL import Image
from scipy.ndimage import gaussian_filter

ROOT = pathlib.Path(__file__).resolve().parent.parent
RAW, AUD = ROOT / ".local/comfy/raw", ROOT / ".local/comfy/audio"
TEX_OUT, AUD_OUT = ROOT / "assets/textures", ROOT / "assets/audio"
SIZE = 512
# peak level per sound; footsteps and chirps play often, so they stay low
PEAK = {"sfx_step": 0.35, "sfx_chirp": 0.5, "sfx_gust": 0.6, "amb_table": 0.25, "music_table": 0.7}
MAX_LEN = {"sfx_pull": 0.7, "sfx_press": 0.7, "sfx_chirp": 0.7, "sfx_step": 0.3, "sfx_splat": 0.8, "sfx_glug": 1.6, "sfx_lock": 1.8, "sfx_home": 1.6}
LOOPS = {"amb_table": 2.0, "music_table": 3.0}  # seconds of crossfade


def flatten(a):
    """Remove slow changes in brightness so the repeat does not show as patches."""
    low = np.stack([gaussian_filter(a[..., c], 90, mode="reflect") for c in range(3)], -1)
    return np.clip(a - low + low.mean((0, 1)), 0, 1)


def tile(a):
    """Blend the image with a copy shifted by half, so that opposite edges match."""
    h, w, _ = a.shape
    moved = np.roll(a, (h // 2, w // 2), (0, 1))
    ramp = lambda n: np.clip((np.abs(np.linspace(-1, 1, n)) - 0.55) / 0.35, 0, 1)
    edge = np.maximum(ramp(h)[:, None], ramp(w)[None, :])
    edge = (edge * edge * (3 - 2 * edge))[..., None]
    return a * (1 - edge) + moved * edge


def textures():
    TEX_OUT.mkdir(parents=True, exist_ok=True)
    for f in sorted(RAW.glob("tex_*.png")):
        a = np.asarray(Image.open(f).convert("RGB"), float) / 255
        a = tile(flatten(a))
        seam = max(np.abs(a[0] - a[-1]).mean(), np.abs(a[:, 0] - a[:, -1]).mean())
        inner = np.abs(np.diff(a, axis=0)).mean()
        im = Image.fromarray((a * 255).round().astype("uint8")).resize((SIZE, SIZE), Image.LANCZOS)
        if f.stem == "tex_clay":  # height only: grey, full range, used for dents in the shader
            g = np.asarray(im.convert("L"), float)
            lo, hi = np.percentile(g, (0.5, 99.5))
            im = Image.fromarray((np.clip((g - lo) / (hi - lo), 0, 1) * 255).astype("uint8"))
        im.save(TEX_OUT / f.name, optimize=True)
        print(f"{f.name}: seam {seam:.4f}, normal pixel step {inner:.4f}")


def trim(x, rate, name):
    level = np.abs(x).max(1)
    loud = np.flatnonzero(level > 0.03 * level.max())
    start = max(0, loud[0] - int(0.004 * rate))
    end = min(len(x), loud[-1] + int(0.05 * rate), start + int(MAX_LEN.get(name, 99) * rate))
    x = x[start:end].copy()
    fade = min(len(x) // 4, int(0.06 * rate))
    x[-fade:] *= np.linspace(1, 0, fade)[:, None] ** 1.5
    x[: int(0.002 * rate)] *= np.linspace(0, 1, int(0.002 * rate))[:, None]
    return x


def loop(x, rate, secs):
    """Fold the tail over the head with equal power, so the end runs into the start."""
    level = np.abs(x).max(1)
    loud = np.flatnonzero(level > 0.02 * level.max())
    x = x[loud[0]: loud[-1]]
    n = int(secs * rate)
    t = np.linspace(0, np.pi / 2, n)[:, None]
    return np.concatenate([x[-n:] * np.cos(t) + x[:n] * np.sin(t), x[n:-n]])


def sounds():
    AUD_OUT.mkdir(parents=True, exist_ok=True)
    for f in sorted(AUD.glob("*.flac")):
        x, rate = sf.read(f, always_2d=True)
        n = f.stem
        x = loop(x, rate, LOOPS[n]) if n in LOOPS else trim(x, rate, n)
        if n not in LOOPS:
            x = x.mean(1, keepdims=True)  # one-shots are placed in the scene, so mono
        x *= PEAK.get(n, 0.8) / max(1e-6, np.abs(x).max())
        out = AUD_OUT / (f"{n}.ogg" if n in LOOPS else f"{n}.wav")
        if n in LOOPS:
            with sf.SoundFile(out, "w", rate, x.shape[1], format="OGG", subtype="VORBIS") as o:
                for i in range(0, len(x), rate):  # in pieces: libsndfile can crash on one long Vorbis write
                    o.write(x[i: i + rate])
        else:
            sf.write(out, x, rate, subtype="PCM_16")
        print(f"{out.name}: {len(x) / rate:.2f} s, {rate} Hz, {out.stat().st_size // 1024} KB")


if __name__ == "__main__":
    textures()
    sounds()
