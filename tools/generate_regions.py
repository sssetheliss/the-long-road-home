#!/usr/bin/env python3
"""Generate all 7 stitched dark-folk region .tscn scenes totaling 7,630 m.

Each scene has:
- RegionRoot with exact metadata from data/regions.json
- RoadPath (Path3D) with organic winding Curve3D scaled to exact target length
- EntrySeam (Marker3D) & ExitSeam (Marker3D)
- WaystoneCairn (cairn_01..cairn_07, constellation_id 1..7)
- Perches (6 Marker3D raven perches distributed ahead along the verge)
- VistaZones, Hearthstones, HamletBell (Region 4), EndingThreshold (Region 7)
"""

from __future__ import annotations

import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REGIONS_JSON = ROOT / "data" / "regions.json"
OUT_DIR = ROOT / "scenes" / "regions"

BIOME_CONFIG = {
    "region_01_barrow": {
        "biome": "barrow",
        "surface": "earth",
        "road_mat": "mud_road",
        "circling_raven": False,
        "sway_x": 18.0,
        "sway_freq": 1.6,
        "elev_gain": -6.0,
        "elev_wave": 3.5,
        "vista": (0.28, 7.6, 2.5, 70.0, -5.0),
        "hearth": None,
        "bell": False,
        "ending": False,
        "echo": None,
    },
    "region_02_pines": {
        "biome": "pines",
        "surface": "earth",
        "road_mat": "mud_road",
        "circling_raven": False,
        "sway_x": 34.0,
        "sway_freq": 2.3,
        "elev_gain": -10.0,
        "elev_wave": 5.0,
        "vista": None,
        "hearth": 0.42,
        "bell": False,
        "ending": False,
        "echo": {
            "id": "echo_01",
            "frac": 0.22,
            "side_offset": 4.2,
            "variant": "cloak",
            "wind_chime": True,
            "prompt": "Inspect Cloak",
        },
    },
    "region_03_stones": {
        "biome": "stones",
        "surface": "stone",
        "road_mat": "cobble_road",
        "circling_raven": False,
        "sway_x": 28.0,
        "sway_freq": 2.0,
        "elev_gain": 6.0,
        "elev_wave": 4.2,
        "vista": (0.60, 8.2, 2.7, 73.0, 2.0),
        "hearth": None,
        "bell": False,
        "ending": False,
        "echo": {
            "id": "echo_02",
            "frac": 0.30,
            "side_offset": -4.4,
            "variant": "inscription",
            "wind_chime": True,
            "prompt": "Read Stones",
        },
    },
    "region_04_hamlet": {
        "biome": "hamlet",
        "surface": "stone",
        "road_mat": "cobble_road",
        "circling_raven": False,
        "sway_x": 22.0,
        "sway_freq": 2.2,
        "elev_gain": -4.0,
        "elev_wave": 2.4,
        "vista": None,
        "hearth": 0.35,
        "bell": True,
        "ending": False,
        "echo": None,
    },
    "region_05_causeway": {
        "biome": "causeway",
        "surface": "wood_plank",
        "road_mat": "causeway_wood",
        "circling_raven": False,
        "sway_x": 16.0,
        "sway_freq": 1.4,
        "elev_gain": 0.0,
        "elev_wave": 0.25,
        "vista": (0.35, 9.2, 3.1, 76.0, -3.0),
        "hearth": None,
        "bell": False,
        "ending": False,
        "echo": {
            "id": "echo_04",
            "frac": 0.22,
            "side_offset": -4.1,
            "variant": "lantern",
            "wind_chime": True,
            "prompt": "Inspect Lantern",
        },
    },
    "region_06_ridge": {
        "biome": "ridge",
        "surface": "stone",
        "road_mat": "cobble_road",
        "circling_raven": True,
        "sway_x": 42.0,
        "sway_freq": 2.5,
        "elev_gain": 28.0,
        "elev_wave": 6.0,
        "vista": (0.45, 9.8, 3.2, 78.0, -4.0),
        "hearth": 0.50,
        "bell": False,
        "ending": False,
        "echo": {
            "id": "echo_05",
            "frac": 0.41,
            "side_offset": -4.4,
            "variant": "feather",
            "wind_chime": False,
            "prompt": "Inspect Cairn",
        },
    },
    "region_07_threshold": {
        "biome": "threshold",
        "surface": "earth",
        "road_mat": "mud_road",
        "circling_raven": False,
        "sway_x": 14.0,
        "sway_freq": 1.3,
        "elev_gain": 12.0,
        "elev_wave": 2.2,
        "vista": (0.52, 7.8, 2.4, 68.0, 2.0),
        "hearth": None,
        "bell": False,
        "ending": True,
        "echo": None,
    },
}


def polyline_length(pts: list[tuple[float, float, float]]) -> float:
    total = 0.0
    for i in range(1, len(pts)):
        dx = pts[i][0] - pts[i - 1][0]
        dy = pts[i][1] - pts[i - 1][1]
        dz = pts[i][2] - pts[i - 1][2]
        total += math.sqrt(dx * dx + dy * dy + dz * dz)
    return total


def build_points(target_len: float, cfg: dict, n_pts: int = 24) -> list[tuple[float, float, float]]:
    # Build shape parameterized by forward z span, then scale z so exact arc length == target_len
    def make(z_span: float) -> list[tuple[float, float, float]]:
        pts = []
        for i in range(n_pts):
            t = i / (n_pts - 1)
            # Zero sway at exact endpoints so adjacent regions stitch smoothly
            env = math.sin(math.pi * t)
            x = cfg["sway_x"] * math.sin(math.pi * cfg["sway_freq"] * t) * env
            y = cfg["elev_gain"] * t + cfg["elev_wave"] * math.sin(math.pi * 2.0 * t) * env
            z = -z_span * t
            pts.append((x, y, z))
        return pts

    lo, hi = target_len * 0.5, target_len * 1.05
    for _ in range(36):
        mid = (lo + hi) * 0.5
        if polyline_length(make(mid)) < target_len:
            lo = mid
        else:
            hi = mid
    return make((lo + hi) * 0.5)


def sample_point(pts: list[tuple[float, float, float]], frac: float) -> tuple[float, float, float]:
    scaled = max(0.0, min(1.0, frac)) * (len(pts) - 1)
    i0 = int(math.floor(scaled))
    i1 = min(i0 + 1, len(pts) - 1)
    a = scaled - i0
    return (
        pts[i0][0] + (pts[i1][0] - pts[i0][0]) * a,
        pts[i0][1] + (pts[i1][1] - pts[i0][1]) * a,
        pts[i0][2] + (pts[i1][2] - pts[i0][2]) * a,
    )


def fmt_vec(v: tuple[float, float, float]) -> str:
    return f"Vector3({v[0]:.3f}, {v[1]:.3f}, {v[2]:.3f})"


def sample_right_xz(pts: list[tuple[float, float, float]], frac: float) -> tuple[float, float]:
    p0 = sample_point(pts, max(0.0, frac - 0.01))
    p1 = sample_point(pts, min(1.0, frac + 0.01))
    tx = p1[0] - p0[0]
    tz = p1[2] - p0[2]
    ln = math.hypot(tx, tz)
    if ln < 1e-6:
        return (1.0, 0.0)
    tx /= ln
    tz /= ln
    # tangent x UP (0,1,0) = (-tz, 0, tx)
    return (-tz, tx)


def min_dist_to_polyline_xz(pts: list[tuple[float, float, float]], x: float, z: float) -> float:
    best = 1e9
    for i in range(1, len(pts)):
        ax, az = pts[i - 1][0], pts[i - 1][2]
        bx, bz = pts[i][0], pts[i][2]
        vx, vz = bx - ax, bz - az
        denom = vx * vx + vz * vz
        t = 0.0 if denom < 1e-9 else max(0.0, min(1.0, ((x - ax) * vx + (z - az) * vz) / denom))
        cx, cz = ax + vx * t, az + vz * t
        d = math.hypot(x - cx, z - cz)
        if d < best:
            best = d
    return best


def write_region_scene(r: dict) -> None:
    rid = r["id"]
    idx = int(r["index"])
    target_len = float(r["length_m"])
    cid = int(r["constellation_id"])
    cfg = BIOME_CONFIG[rid]
    pts = build_points(target_len, cfg)
    actual_len = polyline_length(pts)

    # Godot 4.8 Curve3D _data["points"] order: (in, out, pos) triplets
    flat_coords: list[str] = []
    for p in pts:
        flat_coords.extend(["0", "0", "0", "0", "0", "0", f"{p[0]:.3f}", f"{p[1]:.3f}", f"{p[2]:.3f}"])
    tilts = ", ".join(["0"] * len(pts))

    ext_resources = [
        '[ext_resource type="Script" path="res://scripts/world/region_root.gd" id="1_root"]',
        '[ext_resource type="PackedScene" path="res://scenes/interactables/waystone_cairn.tscn" id="2_cairn"]',
    ]
    next_id = 3
    vista_id = hearth_id = bell_id = end_id = echo_res_id = ""
    if cfg["vista"] is not None:
        vista_id = f"{next_id}_vista"
        ext_resources.append(f'[ext_resource type="PackedScene" path="res://scenes/interactables/vista_zone.tscn" id="{vista_id}"]')
        next_id += 1
    if cfg["hearth"] is not None:
        hearth_id = f"{next_id}_hearth"
        ext_resources.append(f'[ext_resource type="PackedScene" path="res://scenes/interactables/hearthstone.tscn" id="{hearth_id}"]')
        next_id += 1
    if cfg["bell"]:
        bell_id = f"{next_id}_bell"
        ext_resources.append(f'[ext_resource type="PackedScene" path="res://scenes/interactables/hamlet_bell.tscn" id="{bell_id}"]')
        next_id += 1
    if cfg["ending"]:
        end_id = f"{next_id}_end"
        ext_resources.append(f'[ext_resource type="PackedScene" path="res://scenes/interactables/ending_threshold.tscn" id="{end_id}"]')
        next_id += 1
    if cfg["echo"] is not None:
        echo_res_id = f"{next_id}_echo"
        ext_resources.append(f'[ext_resource type="PackedScene" path="res://scenes/interactables/echo_vignette.tscn" id="{echo_res_id}"]')
        next_id += 1

    lines: list[str] = []
    lines.append(f"[gd_scene load_steps={len(ext_resources) + 2} format=3]")
    lines.append("")
    lines.extend(ext_resources)
    lines.append("")
    lines.append('[sub_resource type="Curve3D" id="Curve3D_road"]')
    lines.append("bake_interval = 2.0")
    lines.append("_data = {")
    lines.append(f'"points": PackedVector3Array({", ".join(flat_coords)}),')
    lines.append(f'"tilts": PackedFloat32Array({tilts})')
    lines.append("}")
    lines.append(f"point_count = {len(pts)}")
    lines.append("")

    node_name = "".join(part.capitalize() for part in rid.split("_"))
    lines.append(f'[node name="{node_name}" type="Node3D"]')
    lines.append('script = ExtResource("1_root")')
    lines.append(f"region_index = {idx}")
    lines.append(f'region_id = "{rid}"')
    lines.append(f'biome_type = "{cfg["biome"]}"')
    lines.append(f"expected_length_m = {target_len:.1f}")
    lines.append(f'road_surface_type = "{cfg["surface"]}"')
    lines.append(f'road_material_kind = "{cfg["road_mat"]}"')
    lines.append(f'enable_circling_raven = {"true" if cfg["circling_raven"] else "false"}')
    lines.append("")

    lines.append('[node name="RoadPath" type="Path3D" parent="."]')
    lines.append('curve = SubResource("Curve3D_road")')
    lines.append("")

    entry = pts[0]
    exit_p = pts[-1]
    lines.append('[node name="EntrySeam" type="Marker3D" parent="."]')
    lines.append(f"position = {fmt_vec(entry)}")
    lines.append("")
    lines.append('[node name="ExitSeam" type="Marker3D" parent="."]')
    lines.append(f"position = {fmt_vec(exit_p)}")
    lines.append("")

    cairn_p = sample_point(pts, 0.65)
    # Offset cleanly onto the right verge (+4.6m) so the runestone never clips the 2.6m road edge
    cairn_pos = (cairn_p[0] + 4.6, cairn_p[1], cairn_p[2])
    lines.append('[node name="WaystoneCairn" parent="." instance=ExtResource("2_cairn")]')
    lines.append(f"transform = Transform3D(-0.88, 0, 0.47, 0, 1, 0, -0.47, 0, -0.88, {cairn_pos[0]:.3f}, {cairn_pos[1]:.3f}, {cairn_pos[2]:.3f})")
    lines.append(f'cairn_id = "cairn_{cid:02d}"')
    lines.append(f"constellation_id = {cid}")
    lines.append("")

    lines.append('[node name="Perches" type="Node3D" parent="."]')
    lines.append("")
    for p_i in range(6):
        frac = 0.08 + p_i * 0.165
        pp = sample_point(pts, frac)
        side = 3.8 if p_i % 2 == 0 else -3.8
        lines.append(f'[node name="Perch_{p_i}" type="Marker3D" parent="Perches"]')
        lines.append(f"position = {fmt_vec((pp[0] + side, pp[1] + 2.05, pp[2]))}")
        lines.append("")

    if cfg["vista"] is not None:
        frac, dist, height, fov, bias = cfg["vista"]
        vp = sample_point(pts, frac)
        lines.append(f'[node name="VistaZone" parent="." instance=ExtResource("{vista_id}")]')
        lines.append(f"position = {fmt_vec((vp[0], vp[1] + 2.0, vp[2]))}")
        lines.append(f'zone_id = "{rid}_vista"')
        lines.append(f"target_distance = {dist:.1f}")
        lines.append(f"target_height = {height:.1f}")
        lines.append(f"target_fov = {fov:.1f}")
        lines.append(f"pitch_bias_deg = {bias:.1f}")
        lines.append("")

    if cfg["hearth"] is not None:
        hp = sample_point(pts, float(cfg["hearth"]))
        lines.append(f'[node name="Hearthstone" parent="." instance=ExtResource("{hearth_id}")]')
        lines.append(f"position = {fmt_vec((hp[0] - 3.6, hp[1], hp[2]))}")
        lines.append("")

    if cfg["bell"]:
        bp = sample_point(pts, 0.52)
        lines.append(f'[node name="HamletBell" parent="." instance=ExtResource("{bell_id}")]')
        lines.append(f"position = {fmt_vec((bp[0] + 4.0, bp[1], bp[2]))}")
        lines.append("")

    if cfg["ending"]:
        ep = (exit_p[0], exit_p[1], exit_p[2] - 1.5)
        lines.append(f'[node name="EndingThreshold" parent="." instance=ExtResource("{end_id}")]')
        lines.append(f"position = {fmt_vec(ep)}")
        lines.append("")

    if cfg["echo"] is not None:
        ec = cfg["echo"]
        ep_c = sample_point(pts, float(ec["frac"]))
        rx, rz = sample_right_xz(pts, float(ec["frac"]))
        off = float(ec["side_offset"])
        ex, ey, ez = ep_c[0] + rx * off, ep_c[1], ep_c[2] + rz * off
        # Guarantee >= 3.8 m horizontal clearance even around tight bends
        clearance = min_dist_to_polyline_xz(pts, ex, ez)
        if clearance < 3.8:
            sign = 1.0 if off >= 0.0 else -1.0
            boost = (4.0 - clearance) * sign
            ex += rx * boost
            ez += rz * boost
        # Face inward toward the road
        inward_x = -rx * (1.0 if off >= 0.0 else -1.0)
        inward_z = -rz * (1.0 if off >= 0.0 else -1.0)
        yaw = math.atan2(inward_x, inward_z)
        c_y = math.cos(yaw)
        s_y = math.sin(yaw)
        node_label = f'EchoVignette_{ec["id"].split("_")[1]}'
        lines.append(f'[node name="{node_label}" parent="." instance=ExtResource("{echo_res_id}")]')
        lines.append(f"transform = Transform3D({c_y:.4f}, 0, {s_y:.4f}, 0, 1, 0, {-s_y:.4f}, 0, {c_y:.4f}, {ex:.3f}, {ey:.3f}, {ez:.3f})")
        lines.append(f'prompt_label = "{ec["prompt"]}"')
        lines.append(f'echo_id = "{ec["id"]}"')
        lines.append(f'variant = "{ec["variant"]}"')
        lines.append(f'play_wind_chime_sfx = {"true" if ec["wind_chime"] else "false"}')
        lines.append("")

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    out_path = OUT_DIR / f"{rid}.tscn"
    out_path.write_text("\n".join(lines), encoding="utf-8")
    print(f"Wrote {out_path.relative_to(ROOT)} (target={target_len:.1f}m, polyline={actual_len:.2f}m)")


def main() -> None:
    data = json.loads(REGIONS_JSON.read_text(encoding="utf-8"))
    for region in data["regions"]:
        write_region_scene(region)
    print("All 7 region scenes generated.")


if __name__ == "__main__":
    main()
