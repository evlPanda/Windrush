"""Adapt the City of Gold Coast Road Segments GIS export into toy scenery.

Input: ArcGIS JSON polygons in EPSG:32756, plus the Shearwater terrain TIFF
used by import_broadwater.py. Houses are stylized, street-aligned placements.
"""
import argparse
import json
import math
import random
from pathlib import Path

import numpy as np
from import_broadwater import read_geotiff, model_unmeasured_depths


ORIGIN_X, ORIGIN_Y = 542296.6527807248, 6907986.695767861
GRID_X, GRID_Z = -4438.06348766, -8745.59569728
STEP = 10.04086761914


def inside(point, ring):
    x, z = point
    result = False
    for a, b in zip(ring, ring[1:] + ring[:1]):
        if (a[1] > z) != (b[1] > z) and x < (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) + a[0]:
            result = not result
    return result


def boxes_for(rings):
    return [(min(p[0] for p in ring), min(p[1] for p in ring), max(p[0] for p in ring), max(p[1] for p in ring), ring) for ring in rings]


def intersects_road(point, boxes):
    x, z = point
    return any(x0 <= x <= x1 and z0 <= z <= z1 and inside(point, ring) for x0, z0, x1, z1, ring in boxes)


def elevation(terrain, x, z):
    i, j = round((x - GRID_X) / STEP), round((z - GRID_Z) / STEP)
    if 0 <= i < terrain.shape[1] and 0 <= j < terrain.shape[0]:
        return float(terrain[j, i])
    return -22.0


def signed_area(ring):
    return sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(ring, ring[1:] + ring[:1])) * 0.5


def import_roads(source):
    payload = json.loads(source.read_text())
    assert payload["geometryType"] == "esriGeometryPolygon" and payload["spatialReference"]["wkid"] == 32756
    assert not payload.get("exceededTransferLimit")
    roads, esplanade = [], []
    for feature in payload["features"]:
        for raw in feature["geometry"].get("rings", []):
            ring = [(round(x - ORIGIN_X, 1), round(ORIGIN_Y - z, 1)) for x, z, *rest in raw[:-1]]
            if len(ring) < 3 or signed_area(ring) <= 0:
                continue
            roads.append(ring)
            if feature["attributes"]["FUNCTIONAL_LOC"] == "R-S-SHEARWATERESPLA":
                esplanade.append(ring)
    return roads, esplanade


def west_road_edge(esplanade, z):
    intersections = []
    for ring in esplanade:
        for a, b in zip(ring, ring[1:] + ring[:1]):
            if (a[1] > z) != (b[1] > z):
                intersections.append(a[0] + (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]))
    return min(intersections) if intersections else None


def place_houses(roads, esplanade, terrain):
    rng = random.Random(271460)
    boxes = boxes_for(roads)
    houses = []
    for ring in roads:
        for a, b in zip(ring, ring[1:] + ring[:1]):
            dx, dz = b[0] - a[0], b[1] - a[1]
            length = math.hypot(dx, dz)
            if length < 12:
                continue
            ux, uz = dx / length, dz / length
            nx, nz = uz, -ux
            count = max(1, int(length / 21))
            for index in range(count):
                along = length * (index + 0.5) / count
                setback = rng.uniform(11, 14)
                x, z = a[0] + ux * along + nx * setback, a[1] + uz * along + nz * setback
                # West of the actual Esplanade, leave the entire waterfront lawn open.
                # Elsewhere constrain houses to the mainland street network.
                edge = west_road_edge(esplanade, z)
                if x > -2150 or (edge is not None and x > edge - 12) or (-2188 <= x <= -2072 and -4808 <= z <= -4342):
                    continue
                if any((x - house[0]) ** 2 + (z - house[1]) ** 2 < 17.0 ** 2 for house in houses):
                    continue
                width, depth = rng.uniform(9, 13), rng.uniform(8, 12)
                corners = [(x + ux * s * width / 2 + nx * t * depth / 2, z + uz * s * width / 2 + nz * t * depth / 2) for s in (-1, 1) for t in (-1, 1)]
                points = [(x, z)] + corners
                if any(elevation(terrain, *p) < 0.75 or intersects_road(p, boxes) for p in points):
                    continue
                # Local X follows the road and local Z points inward/outward.
                yaw = math.atan2(-uz, ux)
                houses.append([round(x, 1), round(z, 1), round(yaw, 4), round(width, 1), round(depth, 1), round(rng.uniform(3, 5.8), 1)])
    return houses


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("roads", type=Path)
    parser.add_argument("terrain", type=Path)
    parser.add_argument("--output", type=Path, default=Path(__file__).resolve().parents[1] / "assets/maps/shearwater-streets.json")
    args = parser.parse_args()
    roads, esplanade = import_roads(args.roads)
    terrain = model_unmeasured_depths(read_geotiff(args.terrain, 2686))[:1000]
    houses = place_houses(roads, esplanade, terrain)
    args.output.write_text(json.dumps({"roads": roads, "houses": houses}, separators=(",", ":")))
    print(f"Imported {len(roads)} road polygons and placed {len(houses)} houses alongside them")
