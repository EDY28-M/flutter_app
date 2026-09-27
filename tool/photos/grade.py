"""FastGo photo grade: one look for every photo so they read as one shoot."""
import numpy as np
from PIL import Image, ImageEnhance

WARM = 8          # temperature shift (+6..+10)
SAT = 0.89        # saturation -10%
BLACK_LIFT = 20   # matte blacks (0-255)
CONTRAST = 1.06   # medium contrast before the lift
VIGNETTE = 0.15   # 10-15%
GRAIN = 0.025     # 2-3% luminance noise

def crop(im, ratio, cx=0.5, cy=0.5, zoom=1.0):
    W, H = im.size
    w = min(W, H * ratio) / zoom
    h = w / ratio
    x = min(max(cx * W - w / 2, 0), W - w)
    y = min(max(cy * H - h / 2, 0), H - h)
    return im.crop((round(x), round(y), round(x + w), round(y + h)))

def grade(im, seed=7):
    im = ImageEnhance.Color(im.convert('RGB')).enhance(SAT)
    a = np.asarray(im).astype(np.float32) / 255.0
    # temperature: warm reds/yellows, cool-cut blues
    a[..., 0] *= 1 + WARM * 0.007
    a[..., 1] *= 1 + WARM * 0.0015
    a[..., 2] *= 1 - WARM * 0.010
    # medium contrast around mid-grey, then matte black lift
    a = (a - 0.5) * CONTRAST + 0.5
    a = np.clip(a, 0, 1)
    lift = BLACK_LIFT / 255.0
    a = lift + a * (1 - lift)
    # soft vignette
    h, w = a.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    r = np.sqrt(((xx - w / 2) / (w / 2)) ** 2 + ((yy - h / 2) / (h / 2)) ** 2) / np.sqrt(2)
    a *= (1 - VIGNETTE * np.clip(r, 0, 1) ** 2)[..., None]
    # fine luminance grain
    rng = np.random.default_rng(seed)
    a += rng.normal(0, GRAIN, (h, w, 1)).astype(np.float32) * 0.8
    return Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))

def export(im, path, max_side=1200):
    im = im.copy()
    im.thumbnail((max_side, max_side), Image.LANCZOS)
    im.save(path, 'WEBP', quality=82, method=6)
