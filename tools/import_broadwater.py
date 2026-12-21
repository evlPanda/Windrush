"""Convert the City of Gold Coast Float32 GeoTIFF export into Windrush terrain.

The expected sources are the EPSG:32756 GeoTIFF exports described in
assets/maps/Broadwater-Source.md. Requires NumPy. No GIS network access needed.
"""
import argparse
import math
import struct
import zlib
from pathlib import Path

import numpy as np


def read_geotiff(path, expected_height=1886):
    data = path.read_bytes()
    endian = '<' if data[:2] == b'II' else '>'
    assert struct.unpack_from(endian + 'H', data, 2)[0] == 42
    directory = struct.unpack_from(endian + 'I', data, 4)[0]
    count = struct.unpack_from(endian + 'H', data, directory)[0]
    tags = {}
    for index in range(count):
        tag, kind, length, offset = struct.unpack_from(endian + 'HHII', data, directory + 2 + index * 12)
        tags[tag] = (kind, length, offset)

    def values(tag):
        kind, length, offset = tags[tag]
        fmt = {3: 'H', 4: 'I', 12: 'd'}[kind]
        size = struct.calcsize(fmt) * length
        raw = data[offset:offset + size] if size > 4 else struct.pack(endian + 'I', offset)[:size]
        return struct.unpack(endian + str(length) + fmt, raw)

    width, height = values(256)[0], values(257)[0]
    tile_w, tile_h = values(322)[0], values(323)[0]
    assert (width, height) == (1770, expected_height)
    assert values(258)[0] == 32 and values(259)[0] == 1 and values(339)[0] == 3
    assert math.isclose(values(33550)[0], 5.02043380957)
    terrain = np.empty((height, width), dtype=np.float32)
    for index, offset in enumerate(values(324)):
        row, col = divmod(index, math.ceil(width / tile_w))
        tile = np.frombuffer(data, dtype=endian + 'f4', count=tile_w * tile_h, offset=offset).reshape(tile_h, tile_w)
        h, w = min(tile_h, height - row * tile_h), min(tile_w, width - col * tile_w)
        terrain[row * tile_h:row * tile_h + h, col * tile_w:col * tile_w + w] = tile[:h, :w]
    return terrain[::2, ::2].copy()


def model_unmeasured_depths(terrain):
    valid = np.isfinite(terrain) & (np.abs(terrain) < 10000)
    dry = valid & (terrain >= 0)
    # The source contains a uniform -2.165 m value across much of the water.
    # Preserve actual variable survey elevations and replace this flat fill
    # with a gentle, depth-limited shelf around mapped sandbanks and shores.
    flat = valid & np.isclose(terrain, -2.165, atol=0.0001)
    distance = np.where(dry, 0.0, 1000.0).astype(np.float32)
    for _ in range(40):
        previous = np.pad(distance, 1, constant_values=1000)
        distance = np.minimum(distance, previous[:-2, 1:-1] + 10.04)
        distance = np.minimum(distance, previous[2:, 1:-1] + 10.04)
        distance = np.minimum(distance, previous[1:-1, :-2] + 10.04)
        distance = np.minimum(distance, previous[1:-1, 2:] + 10.04)
        for dy, dx in ((0, 0), (0, 2), (2, 0), (2, 2)):
            distance = np.minimum(distance, previous[dy:dy + terrain.shape[0], dx:dx + terrain.shape[1]] + 14.2)
    lagoon = -np.clip(0.15 + distance * 0.021, 0.25, 5.0)
    # Trace the eastern shoreline of the Spit and South Stradbroke Island.
    # Interpolate across the Seaway entrance so the shelf is continuous.
    cols = np.arange(terrain.shape[1])
    coast = np.max(np.where(dry & (cols[None, :] > 330), cols[None, :], -1), axis=1)
    observed = np.flatnonzero(coast >= 0)
    coast = np.interp(np.arange(len(coast)), observed, coast[observed])
    offshore_distance = np.maximum(0, (cols[None, :] - coast[:, None]) * 10.0408676)
    ocean = -np.clip(0.15 + offshore_distance * 0.019, 0.25, 22.0)
    modeled = np.where(offshore_distance > 0, ocean, lagoon)
    terrain[flat | ~valid] = modeled[flat | ~valid]
    return np.clip(terrain, -22.0, 65.0)


def write_png(path, rgb):
    height, width = rgb.shape[:2]

    def chunk(kind, payload):
        return struct.pack('>I', len(payload)) + kind + payload + struct.pack('>I', zlib.crc32(kind + payload) & 0xffffffff)

    pixels = b''.join(b'\0' + row.tobytes() for row in rgb)
    path.write_bytes(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 2, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(pixels, 9)) + chunk(b'IEND', b''))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('geotiff', type=Path)
    parser.add_argument("--shearwater", action="store_true", help="Use the northern 1770 × 2686 survey and crop the Shearwater map")
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    map_name = "shearwater" if args.shearwater else "broadwater"
    output = args.output or Path(__file__).resolve().parents[1] / f"assets/maps/{map_name}-height.png"
    terrain = model_unmeasured_depths(read_geotiff(args.geotiff, 2686 if args.shearwater else 1886))
    origin_z = -4729.24864962
    start_x, start_z = -1610.0, 565.0
    if args.shearwater:
        terrain = terrain[:1000, :]
        origin_z -= 400 * 10.04086761914
        start_x, start_z = -2060.0, -4625.0
    encoded = np.round((terrain + 32.0) * 100).astype(np.uint16)
    rgb = np.stack((encoded >> 8, encoded & 255, np.zeros_like(encoded)), axis=-1).astype(np.uint8)
    write_png(output, rgb)
    # North-up location preview using the same terrain grid. The orange dot
    # indicates the game's starting position in the main lagoon.
    preview = terrain[::3, ::3]
    colors = np.zeros((*preview.shape, 3), dtype=np.uint8)
    for low, high, color in [(-23, -12, (24, 66, 103)), (-12, -6, (30, 100, 140)), (-6, -3, (49, 139, 161)), (-3, -1, (84, 187, 180)), (-1, 0, (164, 220, 199)), (0, 1, (235, 215, 153)), (1, 3, (175, 198, 113)), (3, 10, (105, 165, 95)), (10, 66, (66, 122, 81))]:
        colors[(preview >= low) & (preview < high)] = color
    x = (start_x + 4438.06348766) / (10.04086761914 * 3)
    z = (start_z - origin_z) / (10.04086761914 * 3)
    yy, xx = np.ogrid[:preview.shape[0], :preview.shape[1]]
    radius = (xx - x) ** 2 + (yy - z) ** 2
    colors[radius < 27] = (255, 245, 218)
    colors[radius < 13] = (245, 131, 56)
    write_png(output.with_name(f"{map_name}-preview.png"), colors)
