"""Exports the Level 0 modular kit as FBX for Unreal (one file per piece).

Conventions shared with ABRLevel0ChunkActor::FitBox and Tools/Unreal/setup_level0_assets.py:
  * pivot at the MIN corner of the piece's native box (bPivotAtCenter = false),
  * native box sizes below are the exact sizes the generator asks for, so pieces normally place at scale 1
    (walls, posts, pillars, tiles, troffers). Floor, plenum and grid bars are stretched: they are plain boxes
    and their Unreal materials are world-aligned, so stretching never distorts texture or geometry,
  * X = length, Y = width, Z = height, metres in Blender (Unreal converts to cm on import),
  * UV0 = planar UVs in metres (real-world texel density) for materials that use mesh UVs.

The material slot NAMES matter: the Unreal setup script assigns materials by slot name.

Usage:
  python Tools/Blender/export_level0_kit.py --out Art/Generated/Kit
  (bpy module, or: blender --background --python Tools/Blender/export_level0_kit.py -- --out ...)
"""
import argparse
import json
import os
import sys

import bpy  # noqa: I001  (bpy must be imported before bmesh in the standalone bpy module)
import bmesh  # noqa: F401

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import level0_common as L0  # noqa: E402

CM = 0.01


def slot(name):
    """Placeholder material: only the slot name travels to Unreal."""
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    return m


def bevelled_box(name, sx, sy, sz, bevel, mat_name):
    bm, uv = L0.new_bmesh()
    L0.add_box(bm, 0, 0, 0, sx, sy, sz, uv)
    obj = L0.mesh_object(name, bm, slot(mat_name))
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
        mod.harden_normals = True
    return obj


def plain_box(name, sx, sy, sz, mat_name):
    return bevelled_box(name, sx, sy, sz, 0.0, mat_name)


def ceiling_tile(name):
    """2x2 ft lay-in tile, 15 mm thick, with a small chamfer on the visible (bottom) edges."""
    s, t, ch = L0.TILE, 0.015, 0.004
    bm, uv = L0.new_bmesh()
    # Bottom face inset by the chamfer, then chamfer ring, then straight sides and top.
    b = [bm.verts.new(p) for p in [(ch, ch, 0), (s - ch, ch, 0), (s - ch, s - ch, 0), (ch, s - ch, 0)]]
    m = [bm.verts.new(p) for p in [(0, 0, ch), (s, 0, ch), (s, s, ch), (0, s, ch)]]
    top = [bm.verts.new(p) for p in [(0, 0, t), (s, 0, t), (s, s, t), (0, s, t)]]
    faces = [list(reversed(b))]
    for i in range(4):
        j = (i + 1) % 4
        faces.append([b[i], b[j], m[j], m[i]])
        faces.append([m[i], m[j], top[j], top[i]])
    faces.append(top)
    for f_verts in faces:
        f = bm.faces.new(f_verts)
        for loop in f.loops:
            loop[uv].uv = (loop.vert.co.x / s, loop.vert.co.y / s)  # 0..1 per tile: tile textures are authored per tile
    return L0.mesh_object(name, bm, slot("Tile"))


def troffer(name, lens_mat):
    """2x4 ft lay-in troffer: painted steel frame flush with the ceiling, diffuser recessed above it.

    Native box = the lens box the chunk builder asks for (56.96 x 117.92 x 0.5 cm, min corner at the
    ceiling-plane side). The housing deliberately extends above the box (into the plenum): FitBox only
    uses the native size for scale, which is 1 here.
    """
    sx, sy, sz = 0.5696, 1.1792, 0.005
    fw, rz = L0.TROFFER_FRAME, L0.TROFFER_RECESS
    bm, uv = L0.new_bmesh()
    # Frame: four bars around the opening, bottom at z=0.
    for x0, y0, x1, y1 in [(0, 0, sx, fw), (0, sy - fw, sx, sy), (0, fw, fw, sy - fw), (sx - fw, fw, sx, sy - fw)]:
        L0.add_box(bm, x0, y0, 0, x1, y1, sz, uv, skip_top=True)
    # Recess walls (inside the opening, from the frame up to the diffuser).
    z1 = sz + rz
    for x0, y0, x1, y1 in [(fw, fw, sx - fw, fw + 0.002), (fw, sy - fw - 0.002, sx - fw, sy - fw),
                           (fw, fw, fw + 0.002, sy - fw), (sx - fw - 0.002, fw, sx - fw, sy - fw)]:
        L0.add_box(bm, x0, y0, 0, x1, y1, z1, uv, skip_bottom=True)
    obj = L0.mesh_object(name, bm, [slot("Frame")])
    # Diffuser: separate object joined in so it gets its own slot; UVs 0..1 for the edge falloff.
    lb, luv = L0.new_bmesh()
    f = L0.add_quad(lb, fw, fw, sx - fw, sy - fw, z1, luv, facing_down=True)
    for loop in f.loops:
        loop[luv].uv = ((loop.vert.co.x - fw) / (sx - 2 * fw), (loop.vert.co.y - fw) / (sy - 2 * fw))
    lens = L0.mesh_object(name + "_Lens", lb, slot(lens_mat))
    bpy.ops.object.select_all(action="DESELECT")
    lens.select_set(True)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.join()
    return obj


PIECES = {
    # name: (builder, native size in cm for the Unreal kit asset)
    "SM_L0_Wall": (lambda: bevelled_box("SM_L0_Wall", L0.CELL, L0.WALL_T, L0.CEILING_H, 0.004, "Wall"),
                   (121.92, 12.0, 274.0)),
    "SM_L0_CornerPost": (lambda: bevelled_box("SM_L0_CornerPost", L0.POST_T, L0.POST_T, L0.CEILING_H, 0.004, "Wall"),
                         (12.4, 12.4, 274.0)),
    "SM_L0_Pillar": (lambda: bevelled_box("SM_L0_Pillar", L0.PILLAR_T, L0.PILLAR_T, L0.CEILING_H, 0.006, "Wall"),
                     (42.0, 42.0, 274.0)),
    "SM_L0_Floor": (lambda: plain_box("SM_L0_Floor", 1.0, 1.0, 0.04, "Carpet"), (100.0, 100.0, 4.0)),
    "SM_L0_CeilingTile": (lambda: ceiling_tile("SM_L0_CeilingTile"), (60.96, 60.96, 1.5)),
    "SM_L0_GridBar": (lambda: plain_box("SM_L0_GridBar", 1.0, 1.0, 0.012, "Metal"), (100.0, 100.0, 1.2)),
    "SM_L0_Plenum": (lambda: plain_box("SM_L0_Plenum", 1.0, 1.0, 0.02, "Plenum"), (100.0, 100.0, 2.0)),
    "SM_L0_Troffer": (lambda: troffer("SM_L0_Troffer", "Lens"), (56.96, 117.92, 0.5)),
}


def export_piece(name, builder, out_dir):
    L0.reset_scene()
    obj = builder()
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    path = os.path.join(out_dir, name + ".fbx")
    bpy.ops.export_scene.fbx(
        filepath=path, use_selection=True, apply_unit_scale=True, apply_scale_options="FBX_SCALE_UNITS",
        axis_forward="X", axis_up="Z", use_mesh_modifiers=True, mesh_smooth_type="FACE",
        add_leaf_bones=False, bake_anim=False, path_mode="STRIP")
    me = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    stats = {"tris": sum(len(p.vertices) - 2 for p in me.polygons), "slots": [m.name for m in obj.data.materials]}
    return path, stats


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(L0.ROOT, "Art", "Generated", "Kit"))
    # parse_known_args: under `blender --background --python this.py` (without "--") sys.argv still holds
    # Blender's own options, which must not abort the export.
    args, _unknown = ap.parse_known_args(argv)
    os.makedirs(args.out, exist_ok=True)
    manifest = {}
    for name, (builder, native_cm) in PIECES.items():
        path, stats = export_piece(name, builder, args.out)
        manifest[name] = {"file": os.path.basename(path), "nativeSizeCm": native_cm, **stats}
        print(f"wrote {path}  {stats['tris']} tris  slots={stats['slots']}")
    with open(os.path.join(args.out, "kit_manifest.json"), "w") as f:
        json.dump(manifest, f, indent=2)
    print("wrote", os.path.join(args.out, "kit_manifest.json"))


if __name__ == "__main__":
    main()
