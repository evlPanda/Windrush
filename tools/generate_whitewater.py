"""Generate a seamless RGB whitewater data texture (requires NumPy).

R is warped multiscale patch coverage, G is the cellular bubble network,
and B is fine grain. All fields wrap periodically for world-space sampling.
"""
from pathlib import Path

import numpy as np

from import_broadwater import write_png


SIZE = 2048
rng = np.random.default_rng(68371)
axis = np.arange(SIZE, dtype=np.float32) / SIZE
x, y = np.meshgrid(axis, axis)


def gradient_noise(u, v, cells):
    """Periodic two-dimensional gradient noise with quintic interpolation."""
    angles = rng.uniform(0, 2 * np.pi, (cells, cells)).astype(np.float32)
    gx, gy = np.cos(angles), np.sin(angles)
    px, py = u * cells, v * cells
    ix, iy = np.floor(px).astype(np.int32), np.floor(py).astype(np.int32)
    fx, fy = px - ix, py - iy
    tx = fx**3 * (fx * (fx * 6 - 15) + 10)
    ty = fy**3 * (fy * (fy * 6 - 15) + 10)

    def corner(dx, dy):
        at = ((iy + dy) % cells, (ix + dx) % cells)
        return gx[at] * (fx - dx) + gy[at] * (fy - dy)

    top = corner(0, 0) * (1 - tx) + corner(1, 0) * tx
    bottom = corner(0, 1) * (1 - tx) + corner(1, 1) * tx
    return (top * (1 - ty) + bottom * ty).astype(np.float32)


def cellular_edges(u, v, cells):
    """Distance difference between the two nearest random bubble centres."""
    centres = rng.random((cells, cells, 2), dtype=np.float32)
    px, py = u * cells, v * cells
    ix, iy = np.floor(px).astype(np.int32), np.floor(py).astype(np.int32)
    fx, fy = px - ix, py - iy
    nearest = np.full_like(u, np.inf)
    second = np.full_like(u, np.inf)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            offsets = centres[(iy + dy) % cells, (ix + dx) % cells]
            squared = (fx - dx - offsets[..., 0])**2 + (fy - dy - offsets[..., 1])**2
            second = np.minimum(second, np.maximum(nearest, squared))
            nearest = np.minimum(nearest, squared)
    difference = np.sqrt(second) - np.sqrt(nearest)
    edge = np.clip(1.0 - difference / 0.23, 0.0, 1.0)
    return edge * edge * (3.0 - 2.0 * edge)


def main():
    u = x + gradient_noise(x, y, 5) * 0.13
    v = y + gradient_noise(x, y, 6) * 0.13
    patch = np.full_like(x, 0.5)
    for cells, weight in [(7, 0.70), (17, 0.38), (37, 0.22), (83, 0.13), (173, 0.07)]:
        patch += gradient_noise(u, v, cells) * weight
    bubbles = cellular_edges(u, v, 83) * 0.72 + cellular_edges(u, v, 191) * 0.28
    grain = 0.5 + gradient_noise(u, v, 131) * 0.85 + gradient_noise(u, v, 307) * 0.42
    rgb = (np.clip(np.stack((patch, bubbles, grain), axis=-1), 0, 1) * 255).astype(np.uint8)
    output = Path(__file__).resolve().parents[1] / "assets/textures/whitewater.png"
    output.parent.mkdir(parents=True, exist_ok=True)
    write_png(output, rgb)


if __name__ == "__main__":
    main()
