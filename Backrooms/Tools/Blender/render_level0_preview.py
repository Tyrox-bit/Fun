"""Look-development preview: builds a Level 0 scene in Blender from the REAL generator output
(brcli level0-export) and renders it with Cycles.

This is not the game renderer (Unreal/Lumen). It exists to validate scale, materials, layout and
lighting mood headlessly before the Unreal import, and to catch generator problems visually.

Usage (with the bpy module or blender --background --python):
  python Tools/Blender/render_level0_preview.py --layout layout.json --out preview.png
         [--samples 96] [--width 1280] [--height 720] [--cell X Y] [--yaw DEG] [--power W] [--save-blend f.blend]
"""
import argparse
import json
import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level0_common as L0  # noqa: E402

PLAIN, STAINED, MISSING, LIGHT, FLICKER, DEAD = range(6)            # ECeilingTile
PANEL_TILE, PANEL_STAINED, PANEL_MISSING, PANEL_DISPLACED, PANEL_TROFFER = range(5)  # ECeilingPanel
PANEL_THICKNESS = 0.015


def add_tipped_panel(bm, x0, y0, z, edge, raise_m, uv_layer):
    """A 2x2 ft panel resting on its pivot edge (0 W, 1 E, 2 S, 3 N) with the opposite edge lifted by raise_m:
    the same pose Unreal builds in ABRLevel0ChunkActor::DisplacedPanelOffset."""
    t = L0.TILE
    ang = math.asin(min(raise_m / t, 0.5))
    c, s_ = math.cos(ang), math.sin(ang)

    def pose(px, py, pz):
        # distance from the pivot edge, measured into the panel, becomes horizontal run + lift
        if edge == 0:
            d = px - x0
            return (x0 + d * c - pz * s_, py, z + d * s_ + pz * c)
        if edge == 1:
            d = x0 + t - px
            return (x0 + t - d * c + pz * s_, py, z + d * s_ + pz * c)
        if edge == 2:
            d = py - y0
            return (px, y0 + d * c - pz * s_, z + d * s_ + pz * c)
        d = y0 + t - py
        return (px, y0 + t - d * c + pz * s_, z + d * s_ + pz * c)

    corners = [(x0, y0), (x0 + t, y0), (x0 + t, y0 + t), (x0, y0 + t)]
    lo = [bm.verts.new(pose(x, y, 0.0)) for x, y in corners]
    hi = [bm.verts.new(pose(x, y, PANEL_THICKNESS)) for x, y in corners]
    faces = [bm.faces.new(list(reversed(lo)))]  # underside, facing down
    for k in range(4):
        a, b = k, (k + 1) % 4
        faces.append(bm.faces.new([lo[a], lo[b], hi[b], hi[a]]))  # edges catch light from the troffers
    for f in faces:
        for loop in f.loops:
            loop[uv_layer].uv = (loop.vert.co.x, loop.vert.co.y)
    return faces


def layout_edges(layout):
    n = layout["chunkCells"]
    cell = layout["cellSizeMm"] / 1000.0
    chunks = layout["chunks"]
    v_edges, h_edges = set(), set()
    for c in chunks:
        for x, y, length, along_x in c["walls"]:
            if along_x:
                h_edges.update((x + i, y) for i in range(length))
            else:
                v_edges.update((x, y + i) for i in range(length))
    bounds = (min(c["cx"] for c in chunks) * n, min(c["cy"] for c in chunks) * n,
              (max(c["cx"] for c in chunks) + 1) * n, (max(c["cy"] for c in chunks) + 1) * n)
    return bounds, v_edges, h_edges, cell


def build(layout, args, cam_xy=None):
    mats = L0.level0_materials()
    n = layout["chunkCells"]
    cell = layout["cellSizeMm"] / 1000.0
    height = layout["ceilingHeightMm"] / 1000.0
    t = layout["wallThicknessMm"] / 1000.0
    chunks = layout["chunks"]
    cx0 = min(c["cx"] for c in chunks)
    cy0 = min(c["cy"] for c in chunks)
    cx1 = max(c["cx"] for c in chunks) + 1
    cy1 = max(c["cy"] for c in chunks) + 1
    gx0, gy0, gx1, gy1 = cx0 * n, cy0 * n, cx1 * n, cy1 * n

    # Floor
    bm, uv = L0.new_bmesh()
    L0.add_quad(bm, gx0 * cell, gy0 * cell, gx1 * cell, gy1 * cell, 0.0, uv)
    L0.mesh_object("Floor", bm, mats["carpet"])

    # Walls, corner posts, pillars (one mesh, wallpaper material, box projection)
    bm, uv = L0.new_bmesh()
    v_edges, h_edges = set(), set()
    for c in chunks:
        for x, y, length, along_x in c["walls"]:
            if along_x:
                L0.add_box(bm, x * cell, y * cell - t / 2, 0, (x + length) * cell, y * cell + t / 2, height, uv, skip_bottom=True, skip_top=True)
                h_edges.update((x + i, y) for i in range(length))
            else:
                L0.add_box(bm, x * cell - t / 2, y * cell, 0, x * cell + t / 2, (y + length) * cell, height, uv, skip_bottom=True, skip_top=True)
                v_edges.update((x, y + i) for i in range(length))
        for x, y in c["posts"]:
            p = L0.POST_T / 2
            L0.add_box(bm, x * cell - p, y * cell - p, 0, x * cell + p, y * cell + p, height, uv, skip_bottom=True, skip_top=True)
        for x, y in c["pillars"]:
            p = L0.PILLAR_T / 2
            L0.add_box(bm, x * cell - p, y * cell - p, 0, x * cell + p, y * cell + p, height, uv, skip_bottom=True, skip_top=True)
    L0.mesh_object("Walls", bm, mats["wall"])

    # Dust line along the wall bases (same footprints as the wall mesh).
    rects = []
    for c in chunks:
        for x, y, length, along_x in c["walls"]:
            if along_x:
                rects.append((x * cell, y * cell - t / 2, (x + length) * cell, y * cell + t / 2))
            else:
                rects.append((x * cell - t / 2, y * cell, x * cell + t / 2, (y + length) * cell))
        for x, y in c["posts"]:
            rects.append((x * cell - L0.POST_T / 2, y * cell - L0.POST_T / 2, x * cell + L0.POST_T / 2, y * cell + L0.POST_T / 2))
        for x, y in c["pillars"]:
            rects.append((x * cell - L0.PILLAR_T / 2, y * cell - L0.PILLAR_T / 2, x * cell + L0.PILLAR_T / 2, y * cell + L0.PILLAR_T / 2))
    if args.edge_grime > 0.0:
        L0.add_edge_grime(mats["carpet"], (gx0 * cell, gy0 * cell, gx1 * cell, gy1 * cell), rects, amount=args.edge_grime)

    # Ceiling tiles (per tile, so missing tiles are real holes), stains as a face attribute.
    bm, uv = L0.new_bmesh()
    stain_layer = bm.faces.layers.float.new("stain")
    lens_cells = {LIGHT: [], FLICKER: [], DEAD: []}
    for c in chunks:
        ox, oy = c["cx"] * n, c["cy"] * n
        panels = c["panels"]  # decided by the core (ECeilingPanel), identical to what Unreal builds
        poses = {(lx, ly, sub): (edge, raise_mm) for lx, ly, sub, edge, raise_mm in c.get("displaced", [])}
        for i, tile in enumerate(c["ceiling"]):
            lx, ly = i % n, i // n
            gx, gy = ox + lx, oy + ly
            for sub in range(4):
                kind = int(panels[i * 4 + sub])
                if kind in (PANEL_MISSING, PANEL_TROFFER):
                    continue
                tx, ty = sub // 2, sub % 2
                x0 = gx * cell + tx * L0.TILE
                y0 = gy * cell + ty * L0.TILE
                if kind == PANEL_DISPLACED:
                    edge, raise_mm = poses[(lx, ly, sub)]
                    faces = add_tipped_panel(bm, x0, y0, height, edge, raise_mm / 1000.0, uv)
                else:
                    faces = [L0.add_quad(bm, x0, y0, x0 + L0.TILE, y0 + L0.TILE, height, uv, facing_down=True)]
                for f in faces:
                    f[stain_layer] = 1.0 if kind == PANEL_STAINED else 0.0
            if tile in lens_cells:
                lens_cells[tile].append((gx, gy))
    L0.mesh_object("CeilingTiles", bm, mats["ceiling"])

    # Plenum above the grid: what you see through a missing tile.
    bm, uv = L0.new_bmesh()
    L0.add_quad(bm, gx0 * cell, gy0 * cell, gx1 * cell, gy1 * cell, height + 0.45, uv, facing_down=True)
    L0.mesh_object("Plenum", bm, mats["plenum"])

    # Suspended-ceiling T-bar grid
    bm, uv = L0.new_bmesh()
    z0, z1 = height - L0.TBAR_D, height
    tiles_x = int(round((gx1 - gx0) * cell / L0.TILE))
    tiles_y = int(round((gy1 - gy0) * cell / L0.TILE))
    for k in range(tiles_x + 1):
        x = gx0 * cell + k * L0.TILE
        L0.add_box(bm, x - L0.TBAR_W / 2, gy0 * cell, z0, x + L0.TBAR_W / 2, gy1 * cell, z1, uv, skip_top=True)
    for k in range(tiles_y + 1):
        y = gy0 * cell + k * L0.TILE
        L0.add_box(bm, gx0 * cell, y - L0.TBAR_W / 2, z0, gx1 * cell, y + L0.TBAR_W / 2, z1, uv, skip_top=True)
    L0.mesh_object("CeilingGrid", bm, mats["metal"])

    # Troffers: lens quads + one area lamp each (flicker = dimmer/cooler, dead = off).
    lamp_count = 0
    hb, huv = L0.new_bmesh()
    fw, rz = L0.TROFFER_FRAME, L0.TROFFER_RECESS
    for kind, cells in lens_cells.items():
        bm, uv = L0.new_bmesh()
        for gx, gy in cells:
            # Recessed 2x4 troffer: steel frame flush with the grid, diffuser recessed above it.
            fx0, fy0, fx1, fy1 = gx * cell, gy * cell, gx * cell + L0.TILE, gy * cell + cell
            lx0, ly0, lx1, ly1 = fx0 + fw, fy0 + fw, fx1 - fw, fy1 - fw
            for a in [(fx0, fy0, fx1, ly0), (fx0, ly1, fx1, fy1), (fx0, ly0, lx0, ly1), (lx1, ly0, fx1, ly1)]:
                L0.add_quad(hb, *a, height - 0.002, huv, facing_down=True)
            L0.add_box(hb, lx0, ly0, height - rz, lx1, ly1, height, huv, skip_bottom=True, skip_top=True)
            f = L0.add_quad(bm, lx0, ly0, lx1, ly1, height - rz, uv, facing_down=True)
            for loop in f.loops:
                co = loop.vert.co
                loop[uv].uv = ((co.x - lx0) / (lx1 - lx0), (co.y - ly0) / (ly1 - ly0))
            if kind == DEAD:
                continue
            if cam_xy and math.hypot(fx0 + L0.TILE / 2 - cam_xy[0], fy0 + cell / 2 - cam_xy[1]) > args.lamp_radius:
                continue  # far lamps contribute almost nothing behind walls; the lens still renders
            light = bpy.data.lights.new(f"Troffer_{gx}_{gy}", "AREA")
            light.shape = "RECTANGLE"
            light.size = lx1 - lx0
            light.size_y = ly1 - ly0
            light.energy = args.power * (0.25 if kind == FLICKER else 1.0)
            light.color = (1.0, 0.96, 0.88) if kind == LIGHT else (0.85, 0.92, 1.0)
            obj = bpy.data.objects.new(light.name, light)
            obj.location = ((lx0 + lx1) / 2, (ly0 + ly1) / 2, height - rz - 0.002)
            bpy.context.scene.collection.objects.link(obj)
            lamp_count += 1
        mat = {LIGHT: mats["lens"], FLICKER: mats["lens_flicker"], DEAD: mats["lens_dead"]}[kind]
        L0.mesh_object(f"TrofferLens_{kind}", bm, mat)
    L0.mesh_object("TrofferHousing", hb, mats["housing"])

    return (gx0, gy0, gx1, gy1), v_edges, h_edges, cell, lamp_count


def choose_camera(bounds, v_edges, h_edges, args):
    gx0, gy0, gx1, gy1 = bounds
    if args.at:
        return args.at[0], args.at[1], args.yaw if args.yaw is not None else 90.0  # exact shot, no search
    if args.cell:
        cx, cy = args.cell
    else:
        cx, cy = (gx0 + gx1) // 2, (gy0 + gy1) // 2
    best = None
    for dy in range(-6, 7):
        for dx in range(-6, 7):
            x, y = cx + dx, cy + dy
            for d, (sx, sy) in enumerate([(1, 0), (0, 1), (-1, 0), (0, -1)]):
                run, px, py = 0, x, y
                while run < 30:
                    nx, ny = px + sx, py + sy
                    blocked = ((sx == 1 and (nx, py) in v_edges) or (sx == -1 and (px, py) in v_edges)
                               or (sy == 1 and (px, ny) in h_edges) or (sy == -1 and (px, py) in h_edges))
                    if blocked or not (gx0 <= nx < gx1 and gy0 <= ny < gy1):
                        break
                    px, py, run = nx, ny, run + 1
                # Level 0 reads best as a medium-depth view with walls close by on the sides:
                # reward a 6..10 cell view and nearby side walls, penalise huge open halls.
                side = 0
                for k in range(1, min(run, 6) + 1):
                    qx, qy = x + sx * k, y + sy * k
                    if sx:
                        side += ((qx, qy) in h_edges) + ((qx, qy + 1) in h_edges)
                    else:
                        side += ((qx, qy) in v_edges) + ((qx + 1, qy) in v_edges)
                score = -abs(run - 8) + 0.6 * min(side, 6) - 0.05 * (abs(dx) + abs(dy))
                if best is None or score > best[0]:
                    best = (score, x, y, d)
    _, x, y, d = best
    if args.yaw is not None:
        return x, y, args.yaw
    # Turn slightly (14 deg) towards the more open side: a wall right next to the lens fills half the frame.
    sx, sy = [(1, 0), (0, 1), (-1, 0), (0, -1)][d]
    lx, ly = -sy, sx  # left of the view direction

    def wall_towards(qx, qy, dx, dy):
        if dx == 1:
            return (qx + 1, qy) in v_edges
        if dx == -1:
            return (qx, qy) in v_edges
        if dy == 1:
            return (qx, qy + 1) in h_edges
        return (qx, qy) in h_edges

    left = sum(wall_towards(x + sx * k, y + sy * k, lx, ly) for k in range(0, 3))
    right = sum(wall_towards(x + sx * k, y + sy * k, -lx, -ly) for k in range(0, 3))
    return x, y, d * 90.0 + (14.0 if left <= right else -14.0)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("--layout", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--samples", type=int, default=96)
    ap.add_argument("--width", type=int, default=1280)
    ap.add_argument("--height", type=int, default=720)
    ap.add_argument("--cell", type=int, nargs=2, help="search for a good view around this cell")
    ap.add_argument("--at", type=int, nargs=2, help="put the camera exactly in this cell (use with --yaw)")
    ap.add_argument("--yaw", type=float)
    ap.add_argument("--pitch", type=float, default=-3.0)
    ap.add_argument("--eye", type=float, default=1.62)
    ap.add_argument("--power", type=float, default=22.0, help="area lamp power per 2x4 troffer (W, Blender units)")
    ap.add_argument("--exposure", type=float, default=-0.4)
    ap.add_argument("--lamp-radius", type=float, default=20.0, help="only troffers within this distance (m) get a lamp")
    ap.add_argument("--edge-grime", type=float, default=0.6, help="dust line along wall bases (0 = off)")
    ap.add_argument("--save-blend")
    args = ap.parse_args(argv)

    scene = L0.reset_scene()
    with open(args.layout) as f:
        layout = json.load(f)
    bounds, v_edges, h_edges, cell = layout_edges(layout)
    x, y, yaw = choose_camera(bounds, v_edges, h_edges, args)
    _, _, _, _, lamps = build(layout, args, cam_xy=((x + 0.5) * cell, (y + 0.5) * cell))
    cam_data = bpy.data.cameras.new("Camera")
    cam_data.sensor_width = 36.0
    cam_data.lens = 18.0  # 90 degree horizontal FOV, a typical PC shooter default
    cam = bpy.data.objects.new("Camera", cam_data)
    cam.location = ((x + 0.5) * cell, (y + 0.5) * cell, args.eye)
    cam.rotation_euler = (math.radians(90.0 + args.pitch), 0.0, math.radians(yaw - 90.0))
    scene.collection.objects.link(cam)
    scene.camera = cam

    world = bpy.data.worlds.new("World")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.0
    scene.world = world

    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = args.samples
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.max_bounces = 8
    scene.cycles.diffuse_bounces = 6
    scene.cycles.use_denoising = True
    try:
        scene.cycles.denoiser = "OPENIMAGEDENOISE"
    except TypeError:
        pass
    scene.render.resolution_x = args.width
    scene.render.resolution_y = args.height
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.exposure = args.exposure
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = os.path.abspath(args.out)
    print(f"camera cell=({x},{y}) yaw={yaw:.1f}  lamps={lamps}  objects={len(scene.objects)}")
    if args.save_blend:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(args.save_blend))
    bpy.ops.render.render(write_still=True)
    print("wrote", args.out)


if __name__ == "__main__":
    main()
