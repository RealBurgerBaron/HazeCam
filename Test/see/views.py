# The same photo as a phone may see it over a few seconds. Always the same for the same photo.
import random
import numpy as np
from PIL import Image, ImageFilter
from net import SIDE, squeeze

def frames(p, seed):
    """The camera's frame, then shifted, tilted, darker and softer ones, all in the photo's own direction."""
    from train import frame
    R = random.Random(seed); wide = p.size[0] > p.size[1]; f = frame(p, wide); W, H = f.size; out = [f]
    for n in range(3):
        a = R.uniform(-4, 4); z = R.uniform(0.78, 0.9); w, h = W * z, H * z; x, y = (W - w) * R.random(), (H - h) * R.random()
        g = f.rotate(a, Image.BICUBIC).crop((round(x), round(y), round(x + w), round(y + h)))
        if n: g = g.filter(ImageFilter.GaussianBlur(R.uniform(0.4, 1.5)))
        gain = R.uniform(0.3, 0.7) if n == 1 else R.uniform(0.8, 1.2); v = np.asarray(g, np.float32) * gain
        if n == 1: v += np.random.default_rng(seed).normal(0, 6, v.shape)
        out.append(Image.fromarray(np.clip(v, 0, 255).astype(np.uint8)))
    return out
def look(p, seed): return [squeeze(f) for f in frames(p, seed)]
