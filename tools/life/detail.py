"""Generates baked height + pre-filtered derivative maps for finish.gdshader, room_cabin.gdshader, and cruiser_metal.gdshader.
Each map is 512x512 RGB: R = height (0..1), G = 0.5 + 0.5 * dH/du, B = 0.5 + 0.5 * dH/dv (matching 1.5/1024 UV step).
"""
import os
import numpy as np
from PIL import Image

N = 1024
OUT_DIR = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "life"))

fx = np.fft.fftfreq(N) * N
X, Y = np.meshgrid(fx, fx)
K = np.hypot(X, Y)

def nz(flt, sd):
    g = np.real(np.fft.ifft2(np.fft.fft2(np.random.RandomState(sd).randn(N, N)) * flt))
    return (g - g.mean()) / g.std()

def u(g, c=0.19):
    return np.clip(0.5 + g * c, 0.0, 1.0)

v, uu = np.mgrid[0:N, 0:N] / N

# wood: rings warped slowly, pores drawn out along the grain
warp = nz(np.exp(-((X / 2.2) ** 2 + (Y / 4) ** 2)), 1)
rings = np.sin(2 * np.pi * (9 * v + 0.55 * warp))
rings = np.sign(rings) * np.abs(rings) ** 0.7
pores = nz(np.exp(-(X / 9) ** 2 - ((np.abs(Y) - 150) / 110) ** 2), 2)
fib = nz(np.exp(-(X / 5) ** 2 - ((np.abs(Y) - 45) / 35) ** 2), 3)
wood = u(rings * 0.75 + fib * 0.8 + pores * 0.7, 0.2)

# cloth: over-under weave with slightly uneven threads
T = 64
a = np.sin(np.pi * uu * T) ** 2
b = np.sin(np.pi * v * T) ** 2
ck = (np.floor(uu * T) + np.floor(v * T)) % 2
cloth = np.where(ck > 0, a ** 0.5 * (0.55 + 0.45 * b), b ** 0.5 * (0.55 + 0.45 * a))
cloth = np.clip(cloth * 0.85 + 0.10 * nz(np.exp(-(K / 60) ** 2), 5), 0.0, 1.0)

# leather: cells from a band of frequencies, plus micro grain
le = nz(np.exp(-((K - 42) / 20) ** 2), 6)
le = np.clip(1.0 - np.abs(le) * 0.62, 0.0, 1.0)
leather = np.clip(0.75 * le + 0.25 * u(nz(np.exp(-((K - 210) / 85) ** 2), 7)), 0.0, 1.0)

def pack_and_save(height, filename):
    # Central difference matching 1.5/1024 UV step: 0.75 * (h[i+1] - h[i-1])
    du = 0.75 * (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1))
    dv = 0.75 * (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0))
    rgb = np.dstack([
        np.clip(height, 0.0, 1.0),
        np.clip(0.5 + 0.5 * du, 0.0, 1.0),
        np.clip(0.5 + 0.5 * dv, 0.0, 1.0),
    ])
    # Clean 2x2 box pre-filter down to 512x512 (zero aliasing, ~50-75 KB per map)
    rgb512 = rgb.reshape(512, 2, 512, 2, 3).mean(axis=(1, 3))
    out_path = os.path.join(OUT_DIR, filename)
    Image.fromarray(np.uint8(np.round(rgb512 * 255.0))).save(out_path, quality=85, method=6)
    print(f"Wrote {out_path} ({os.path.getsize(out_path) / 1024:.1f} KB)")

pack_and_save(wood, "detail_wood.webp")
pack_and_save(cloth, "detail_cloth.webp")
pack_and_save(leather, "detail_leather.webp")
