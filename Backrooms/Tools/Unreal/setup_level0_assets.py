"""Creates every Unreal asset Level 0 needs from the reproducible sources in Art/Generated.

Run inside the Unreal Editor (Python Editor Script Plugin enabled, which UE5 ships with):
  Tools > Execute Python Script... > Tools/Unreal/setup_level0_assets.py
or headless:
  UnrealEditor-Cmd.exe Backrooms.uproject -run=pythonscript -script="<abs path>/Tools/Unreal/setup_level0_assets.py"

Inputs (generate them first, see docs/ASSETS.md):
  Art/Generated/Textures/T_L0_*.png      python Tools/Textures/generate_level0_textures.py
  Art/Generated/Kit/SM_L0_*.fbx          python Tools/Blender/export_level0_kit.py

Outputs:
  /Game/Level0/Textures/*                 imported with the right colour space / compression
  /Game/Level0/Materials/M_L0_Surface     master material (world-aligned or UV, grime, stains, macro variation)
  /Game/Level0/Materials/M_L0_Diffuser    emissive troffer diffuser (per-instance flicker dimming)
  /Game/Level0/Materials/MI_L0_*          instances per surface
  /Game/Level0/Meshes/SM_L0_*             kit meshes (+ troffer variants for flickering and dead tubes)
  /Game/Level0/DA_Level0Kit               UBRLevel0Kit data asset, loaded by ABRLevel0WorldManager
  /Game/Maps/L_Level0_Test                empty map: the game mode generates Level 0 itself

The script is idempotent: re-running it re-imports sources and rebuilds the materials in place.

STATUS: written against the documented UE 5.4-5.6 Python API but NOT yet run (no Unreal Engine in the
environment it was written in). Expect small API-name fixes on first run; each step logs what it does.
"""
import os

import unreal

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TEX_DIR = os.path.join(ROOT, "Art", "Generated", "Textures")
KIT_DIR = os.path.join(ROOT, "Art", "Generated", "Kit")

BASE = "/Game/Level0"
TEX_PATH = BASE + "/Textures"
MAT_PATH = BASE + "/Materials"
MESH_PATH = BASE + "/Meshes"
MAP_PATH = "/Game/Maps/L_Level0_Test"

asset_tools = unreal.AssetToolsHelpers.get_asset_tools()
EAL = unreal.EditorAssetLibrary
MEL = unreal.MaterialEditingLibrary


def log(msg):
    unreal.log("[Level0 setup] " + msg)


# ---------------------------------------------------------------------------------------------- import
def import_files(files, dest, options=None):
    tasks = []
    for f in files:
        t = unreal.AssetImportTask()
        t.set_editor_property("filename", f)
        t.set_editor_property("destination_path", dest)
        t.set_editor_property("replace_existing", True)
        t.set_editor_property("automated", True)
        t.set_editor_property("save", False)
        if options is not None:
            t.set_editor_property("options", options)
        tasks.append(t)
    asset_tools.import_asset_tasks(tasks)
    out = {}
    for t in tasks:
        for p in t.get_editor_property("imported_object_paths"):
            asset = unreal.load_asset(p)
            if asset:
                out[asset.get_name()] = asset
    return out


def import_textures():
    if not os.path.isdir(TEX_DIR):
        raise RuntimeError(f"missing {TEX_DIR}: run Tools/Textures/generate_level0_textures.py first")
    wanted = [f for f in sorted(os.listdir(TEX_DIR))
              if f.endswith(".png") and not f.endswith("_Normal_GL.png") and "_Height" not in f and "_Roughness" not in f]
    textures = import_files([os.path.join(TEX_DIR, f) for f in wanted], TEX_PATH)
    for name, tex in textures.items():
        if name.endswith("_Normal_DX"):
            tex.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_NORMALMAP)
            tex.set_editor_property("srgb", False)
        elif name.endswith("_ORM") or name.startswith("T_Macro"):
            tex.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_MASKS)
            tex.set_editor_property("srgb", False)
        EAL.save_loaded_asset(tex)
    log(f"textures: {sorted(textures)}")
    return textures


def import_meshes():
    if not os.path.isdir(KIT_DIR):
        raise RuntimeError(f"missing {KIT_DIR}: run Tools/Blender/export_level0_kit.py first")
    ui = unreal.FbxImportUI()
    ui.set_editor_property("import_mesh", True)
    ui.set_editor_property("import_as_skeletal", False)
    ui.set_editor_property("import_materials", False)
    ui.set_editor_property("import_textures", False)
    ui.set_editor_property("import_animations", False)
    ui.set_editor_property("mesh_type_to_import", unreal.FBXImportType.FBXIT_STATIC_MESH)
    sm = ui.get_editor_property("static_mesh_import_data")
    sm.set_editor_property("combine_meshes", True)
    sm.set_editor_property("auto_generate_collision", True)   # simple box collision for walls / pillars / floor
    sm.set_editor_property("generate_lightmap_u_vs", False)   # fully dynamic lighting (Lumen)
    sm.set_editor_property("import_uniform_scale", 1.0)
    files = [os.path.join(KIT_DIR, f) for f in sorted(os.listdir(KIT_DIR)) if f.endswith(".fbx")]
    meshes = import_files(files, MESH_PATH, ui)
    log(f"meshes: {sorted(meshes)}")
    return meshes


# ---------------------------------------------------------------------------------------------- materials
def recreate_material(name):
    path = f"{MAT_PATH}/{name}"
    if EAL.does_asset_exist(path):
        mat = unreal.load_asset(path)
        MEL.delete_all_material_expressions(mat)
        return mat
    return asset_tools.create_asset(name, MAT_PATH, unreal.Material, unreal.MaterialFactoryNew())


class Graph:
    """Small helper around MaterialEditingLibrary: lays nodes out in columns, connects by output/input name."""

    def __init__(self, mat):
        self.mat = mat
        self.y = {}

    def node(self, cls, col, **props):
        y = self.y.get(col, 0)
        self.y[col] = y + 150
        e = MEL.create_material_expression(self.mat, cls, -320 * col, y)
        for k, v in props.items():
            e.set_editor_property(k, v)
        return e

    def custom_data(self, col, index, default):
        """PerInstanceCustomData with a constant default (the default property name changed between versions)."""
        e = self.node(unreal.MaterialExpressionPerInstanceCustomData, col, data_index=index)
        for prop in ("const_default_value", "default_value"):
            try:
                e.set_editor_property(prop, default)
                return e
            except Exception:  # noqa: BLE001 - property missing in this engine version
                continue
        unreal.log_warning(f"[Level0 setup] could not set PerInstanceCustomData default to {default}; check {self.mat.get_name()}")
        return e

    def scalar(self, col, name, value):
        return self.node(unreal.MaterialExpressionScalarParameter, col, parameter_name=name, default_value=value)

    def vector(self, col, name, rgba):
        return self.node(unreal.MaterialExpressionVectorParameter, col, parameter_name=name,
                         default_value=unreal.LinearColor(*rgba))

    def const3(self, col, rgb):
        return self.node(unreal.MaterialExpressionConstant3Vector, col, constant=unreal.LinearColor(rgb[0], rgb[1], rgb[2], 1.0))

    def op(self, cls, col, a, b, a_out="", b_out=""):
        e = self.node(cls, col)
        MEL.connect_material_expressions(a, a_out, e, "A")
        MEL.connect_material_expressions(b, b_out, e, "B")
        return e

    def lerp(self, col, a, b, alpha, a_out="", b_out="", alpha_out=""):
        e = self.node(unreal.MaterialExpressionLinearInterpolate, col)
        MEL.connect_material_expressions(a, a_out, e, "A")
        MEL.connect_material_expressions(b, b_out, e, "B")
        MEL.connect_material_expressions(alpha, alpha_out, e, "Alpha")
        return e

    def unary(self, cls, col, src, src_out="", **props):
        e = self.node(cls, col, **props)
        MEL.connect_material_expressions(src, src_out, e, "")
        return e

    def mask(self, col, src, r=False, g=False, b=False, src_out=""):
        return self.unary(unreal.MaterialExpressionComponentMask, col, src, src_out, r=r, g=g, b=b, a=False)

    def sample(self, col, name, tex, uv, sampler):
        e = self.node(unreal.MaterialExpressionTextureSampleParameter2D, col, parameter_name=name, texture=tex,
                      sampler_type=sampler)
        MEL.connect_material_expressions(uv, "", e, "UVs")
        return e


def macro_lo_hi_mask(g, macro_r):
    """0.6..1.0 from the macro mask: breaks a procedural band up without ever removing it completely."""
    return g.op(unreal.MaterialExpressionAdd, 1, g.op(unreal.MaterialExpressionMultiply, 2, macro_r,
                g.node(unreal.MaterialExpressionConstant, 3, r=0.4)), g.node(unreal.MaterialExpressionConstant, 3, r=0.6))


def build_surface_material(textures):
    """Master opaque material for every Level 0 surface.

    UVs: either mesh UV0 (ceiling tiles, troffer frames: placed at scale 1) or world-aligned planar projection
    (walls, carpet: the kit stretches those boxes, so mesh UVs would smear). Walls pick the X/Z or Y/Z plane
    from the world normal; floors use X/Y.
    """
    mat = recreate_material("M_L0_Surface")
    g = Graph(mat)
    wp = g.node(unreal.MaterialExpressionWorldPosition, 8)
    tile = g.scalar(8, "TileSizeCm", 60.0)
    nrm = g.node(unreal.MaterialExpressionVertexNormalWS, 8)

    xy = g.mask(7, wp, r=True, g=True)
    xz = g.mask(7, wp, r=True, b=True)
    yz = g.mask(7, wp, g=True, b=True)
    ny = g.unary(unreal.MaterialExpressionAbs, 7, g.mask(7, nrm, g=True))
    wall_plane = g.lerp(6, yz, xz, g.unary(unreal.MaterialExpressionRound, 6, ny))
    # Texture V runs downwards: flip Z so wallpaper stripes and stains hang the right way up.
    flip = g.node(unreal.MaterialExpressionConstant2Vector, 6, r=1.0, g=-1.0)
    wall_uv = g.op(unreal.MaterialExpressionMultiply, 5, wall_plane, flip)
    horizontal = g.node(unreal.MaterialExpressionStaticSwitchParameter, 5, parameter_name="HorizontalProjection",
                        default_value=False)
    MEL.connect_material_expressions(xy, "", horizontal, "True")
    MEL.connect_material_expressions(wall_uv, "", horizontal, "False")
    world_uv = g.op(unreal.MaterialExpressionDivide, 4, horizontal, tile)

    uv0 = g.node(unreal.MaterialExpressionTextureCoordinate, 4)
    use_world = g.node(unreal.MaterialExpressionStaticSwitchParameter, 3, parameter_name="WorldAligned", default_value=True)
    MEL.connect_material_expressions(world_uv, "", use_world, "True")
    MEL.connect_material_expressions(uv0, "", use_world, "False")

    base = g.sample(2, "BaseColor", textures.get("T_L0_Wallpaper_BaseColor"), use_world, unreal.MaterialSamplerType.SAMPLERTYPE_COLOR)
    normal = g.sample(2, "Normal", textures.get("T_L0_Wallpaper_Normal_DX"), use_world, unreal.MaterialSamplerType.SAMPLERTYPE_NORMAL)
    orm = g.sample(2, "ORM", textures.get("T_L0_Wallpaper_ORM"), use_world, unreal.MaterialSamplerType.SAMPLERTYPE_MASKS)

    # Macro variation: a very large, low-contrast world-space mask breaks tiling at distance.
    macro_uv = g.op(unreal.MaterialExpressionDivide, 4, horizontal, g.scalar(4, "MacroSizeCm", 200.0))
    macro = g.sample(3, "Macro", textures.get("T_Macro_Variation"), macro_uv, unreal.MaterialSamplerType.SAMPLERTYPE_MASKS)
    macro_r = g.mask(2, macro, r=True)
    macro_amt = g.scalar(2, "MacroAmount", 0.12)
    macro_lo = g.op(unreal.MaterialExpressionSubtract, 1, g.node(unreal.MaterialExpressionConstant, 2, r=1.0), macro_amt)
    macro_hi = g.op(unreal.MaterialExpressionAdd, 1, g.node(unreal.MaterialExpressionConstant, 2, r=1.0), macro_amt)
    macro_mul = g.lerp(1, macro_lo, macro_hi, macro_r)

    tinted = g.op(unreal.MaterialExpressionMultiply, 1, base, g.vector(2, "Tint", (1.0, 1.0, 1.0, 1.0)), a_out="RGB", b_out="RGB")
    col = g.op(unreal.MaterialExpressionMultiply, 0, tinted, macro_mul)

    # Wall-base grime: darker, browner band in the lowest ~35 cm, broken up by the macro mask.
    z = g.mask(3, wp, b=True)
    band = g.unary(unreal.MaterialExpressionSaturate, 2, g.op(unreal.MaterialExpressionDivide, 2, z, g.scalar(3, "GrimeHeightCm", 35.0)))
    inv_band = g.op(unreal.MaterialExpressionSubtract, 1, g.node(unreal.MaterialExpressionConstant, 2, r=1.0), band)
    grime_amt = g.op(unreal.MaterialExpressionMultiply, 1, g.op(unreal.MaterialExpressionMultiply, 1, inv_band, g.scalar(2, "GrimeAmount", 0.0)), macro_r)
    grimed = g.lerp(0, col, g.op(unreal.MaterialExpressionMultiply, 0, col, g.const3(1, (0.62, 0.55, 0.42))), grime_amt)

    # Ceiling stains: ABRLevel0ChunkActor writes 1.0 into per-instance custom data 0 for stained tiles.
    stain_flag = g.custom_data(1, 0, 0.0)
    stain_amt = g.op(unreal.MaterialExpressionMultiply, 0, stain_flag, g.op(unreal.MaterialExpressionMultiply, 1, macro_r, g.scalar(1, "StainAmount", 0.0)))
    stained = g.lerp(0, grimed, g.op(unreal.MaterialExpressionMultiply, 0, grimed, g.const3(1, (0.72, 0.58, 0.32))), stain_amt)

    # Moisture marks below the ceiling and damp carpet patches (mirror Tools/Blender/level0_common.py):
    # sparse blotches = the macro texture sampled at a smaller scale and thresholded.
    blotch_uv = g.op(unreal.MaterialExpressionDivide, 4, horizontal, g.scalar(4, "BlotchSizeCm", 60.0))
    blotch_tex = g.node(unreal.MaterialExpressionTextureSample, 3, texture=textures.get("T_Macro_Variation"),
                        sampler_type=unreal.MaterialSamplerType.SAMPLERTYPE_MASKS)
    MEL.connect_material_expressions(blotch_uv, "", blotch_tex, "UVs")
    blotch = g.unary(unreal.MaterialExpressionSaturate, 2, g.op(unreal.MaterialExpressionDivide, 2,
                     g.op(unreal.MaterialExpressionSubtract, 2, blotch_tex, g.node(unreal.MaterialExpressionConstant, 3, r=0.5), a_out="R"),
                     g.node(unreal.MaterialExpressionConstant, 3, r=0.08)))
    seep_band_cm = g.scalar(3, "SeepBandCm", 95.0)
    seep_from = g.op(unreal.MaterialExpressionSubtract, 2, g.scalar(3, "CeilingHeightCm", 274.0), seep_band_cm)
    seep_band = g.unary(unreal.MaterialExpressionSaturate, 1, g.op(unreal.MaterialExpressionDivide, 1,
                        g.op(unreal.MaterialExpressionSubtract, 2, z, seep_from), seep_band_cm))
    seep_amt = g.op(unreal.MaterialExpressionMultiply, 0, g.op(unreal.MaterialExpressionMultiply, 1, seep_band, blotch),
                    g.scalar(1, "SeepAmount", 0.0))
    seeped = g.lerp(0, stained, g.op(unreal.MaterialExpressionMultiply, 0, stained, g.const3(1, (0.70, 0.55, 0.34))), seep_amt)
    damp_amt = g.op(unreal.MaterialExpressionMultiply, 0, blotch, g.scalar(1, "DampAmount", 0.0))
    damped = g.lerp(0, seeped, g.op(unreal.MaterialExpressionMultiply, 0, seeped, g.const3(1, (0.74, 0.68, 0.56))), damp_amt)

    # Dust line along the base of the walls (carpet only; mirrors add_edge_grime in Tools/Blender/level0_common.py).
    # The global distance field is probed 30 cm above the carpet: far from walls the nearest surface is the floor
    # itself (~30 cm), next to a wall it is the wall. The 8 cm margin absorbs distance-field error on the thin,
    # heavily scaled floor slab. Behind a static switch so walls and ceilings do not pay for the lookup.
    probe = g.op(unreal.MaterialExpressionAdd, 4, wp, g.node(unreal.MaterialExpressionConstant3Vector, 5,
                 constant=unreal.LinearColor(0.0, 0.0, 30.0, 1.0)))
    dist = g.node(unreal.MaterialExpressionDistanceToNearestSurface, 3)
    MEL.connect_material_expressions(probe, "", dist, "Position")
    edge = g.unary(unreal.MaterialExpressionSaturate, 2, g.op(unreal.MaterialExpressionDivide, 2,
                   g.op(unreal.MaterialExpressionSubtract, 2, g.node(unreal.MaterialExpressionConstant, 3, r=22.0), dist),
                   g.scalar(3, "EdgeGrimeWidthCm", 14.0)))
    edge_amt = g.op(unreal.MaterialExpressionMultiply, 1, g.op(unreal.MaterialExpressionMultiply, 1, edge, macro_lo_hi_mask(g, macro_r)),
                    g.scalar(2, "EdgeGrimeAmount", 0.0))
    edged = g.lerp(0, damped, g.op(unreal.MaterialExpressionMultiply, 0, damped, g.const3(1, (0.55, 0.47, 0.36))), edge_amt)
    use_edge = g.node(unreal.MaterialExpressionStaticSwitchParameter, 0, parameter_name="EdgeGrime", default_value=False)
    MEL.connect_material_expressions(edged, "", use_edge, "True")
    MEL.connect_material_expressions(damped, "", use_edge, "False")
    final_col = use_edge

    flat = g.const3(1, (0.0, 0.0, 1.0))
    final_n = g.lerp(0, flat, normal, g.scalar(1, "NormalStrength", 1.0), b_out="RGB")

    MEL.connect_material_property(final_col, "", unreal.MaterialProperty.MP_BASE_COLOR)
    MEL.connect_material_property(final_n, "", unreal.MaterialProperty.MP_NORMAL)
    MEL.connect_material_property(g.op(unreal.MaterialExpressionMultiply, 0, orm, g.scalar(1, "RoughnessScale", 1.0), a_out="G"), "",
                                  unreal.MaterialProperty.MP_ROUGHNESS)
    MEL.connect_material_property(orm, "R", unreal.MaterialProperty.MP_AMBIENT_OCCLUSION)
    MEL.connect_material_property(g.op(unreal.MaterialExpressionMultiply, 0, orm, g.scalar(1, "MetallicScale", 0.0), a_out="B"), "",
                                  unreal.MaterialProperty.MP_METALLIC)
    mat.set_editor_property("used_with_instanced_static_meshes", True)
    MEL.recompile_material(mat)
    EAL.save_loaded_asset(mat)
    log("built M_L0_Surface")
    return mat


def build_flat_material():
    """Untextured painted surfaces (T-bar grid, troffer frames, plenum)."""
    mat = recreate_material("M_L0_Flat")
    g = Graph(mat)
    MEL.connect_material_property(g.vector(1, "Color", (0.8, 0.8, 0.8, 1.0)), "RGB", unreal.MaterialProperty.MP_BASE_COLOR)
    MEL.connect_material_property(g.scalar(1, "Roughness", 0.4), "", unreal.MaterialProperty.MP_ROUGHNESS)
    mat.set_editor_property("used_with_instanced_static_meshes", True)
    MEL.recompile_material(mat)
    EAL.save_loaded_asset(mat)
    return mat


def build_diffuser_material():
    """Prismatic diffuser of a fluorescent troffer.

    Emissive is in nits (the project extends the default luminance range): a 2x4 ft troffer at ~4200 lm
    over ~0.66 m^2 is roughly 2000 cd/m^2. Edges fall off to 35 % like a real diffuser lit by tubes in the
    middle. Per-instance custom data 0 (default 1) dims flickering tubes in sync with their rect light.
    """
    mat = recreate_material("M_L0_Diffuser")
    g = Graph(mat)
    uv = g.node(unreal.MaterialExpressionTextureCoordinate, 6)
    u = g.mask(5, uv, r=True)
    v = g.mask(5, uv, g=True)
    one = g.node(unreal.MaterialExpressionConstant, 5, r=1.0)
    edge_u = g.op(unreal.MaterialExpressionMin, 4, u, g.op(unreal.MaterialExpressionSubtract, 4, one, u))
    edge_v = g.op(unreal.MaterialExpressionMin, 4, v, g.op(unreal.MaterialExpressionSubtract, 4, one, v))
    edge = g.op(unreal.MaterialExpressionMin, 3, edge_u, edge_v)
    ramp = g.unary(unreal.MaterialExpressionSaturate, 3, g.op(unreal.MaterialExpressionDivide, 3, edge, g.scalar(4, "EdgeWidth", 0.22)))
    falloff = g.lerp(2, g.node(unreal.MaterialExpressionConstant, 3, r=0.35), one, ramp)
    flicker = g.custom_data(2, 0, 1.0)  # steady lenses have no custom data and get the default
    lum = g.op(unreal.MaterialExpressionMultiply, 1, g.scalar(2, "Luminance", 2000.0), flicker)
    color = g.op(unreal.MaterialExpressionMultiply, 1, g.vector(2, "LightColor", (1.0, 0.965, 0.88, 1.0)), falloff, a_out="RGB")
    # (falloff is a scalar, so float3 * float1 is well defined)
    emissive = g.op(unreal.MaterialExpressionMultiply, 0, color, lum)
    MEL.connect_material_property(emissive, "", unreal.MaterialProperty.MP_EMISSIVE_COLOR)
    MEL.connect_material_property(g.vector(1, "DiffuserColor", (0.85, 0.85, 0.82, 1.0)), "RGB", unreal.MaterialProperty.MP_BASE_COLOR)
    MEL.connect_material_property(g.node(unreal.MaterialExpressionConstant, 1, r=0.35), "", unreal.MaterialProperty.MP_ROUGHNESS)
    mat.set_editor_property("used_with_instanced_static_meshes", True)
    MEL.recompile_material(mat)
    EAL.save_loaded_asset(mat)
    return mat


def make_instance(name, parent, scalars=None, vectors=None, textures=None, switches=None):
    path = f"{MAT_PATH}/{name}"
    mi = unreal.load_asset(path) if EAL.does_asset_exist(path) else asset_tools.create_asset(
        name, MAT_PATH, unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
    MEL.set_material_instance_parent(mi, parent)
    for k, v in (scalars or {}).items():
        MEL.set_material_instance_scalar_parameter_value(mi, k, v)
    for k, v in (vectors or {}).items():
        MEL.set_material_instance_vector_parameter_value(mi, k, unreal.LinearColor(*v))
    for k, v in (textures or {}).items():
        if v is not None:
            MEL.set_material_instance_texture_parameter_value(mi, k, v)
    for k, v in (switches or {}).items():
        MEL.set_material_instance_static_switch_parameter_value(mi, k, v)
    MEL.update_material_instance(mi)
    EAL.save_loaded_asset(mi)
    return mi


def surface_set(textures, prefix):
    return {"BaseColor": textures.get(f"T_{prefix}_BaseColor"), "Normal": textures.get(f"T_{prefix}_Normal_DX"),
            "ORM": textures.get(f"T_{prefix}_ORM"), "Macro": textures.get("T_Macro_Variation")}


def build_instances(textures, surface, flat, diffuser):
    # Values mirror Tools/Blender/level0_common.py level0_materials(), the look-dev reference.
    return {
        "Wall": make_instance("MI_L0_Wallpaper", surface, scalars={"TileSizeCm": 53.0, "MacroAmount": 0.10, "GrimeAmount": 0.35, "SeepAmount": 0.75},
                              vectors={"Tint": (1.0, 0.97, 0.88, 1.0)}, textures=surface_set(textures, "L0_Wallpaper"),
                              switches={"WorldAligned": True, "HorizontalProjection": False}),
        "Carpet": make_instance("MI_L0_Carpet", surface, scalars={"TileSizeCm": 60.0, "MacroAmount": 0.16, "NormalStrength": 1.0, "DampAmount": 0.55, "BlotchSizeCm": 220.0,
                                                                       "EdgeGrimeAmount": 0.6},
                                vectors={"Tint": (1.06, 1.0, 0.80, 1.0)}, textures=surface_set(textures, "L0_Carpet"),
                                switches={"WorldAligned": True, "HorizontalProjection": True, "EdgeGrime": True}),
        "Tile": make_instance("MI_L0_CeilingTile", surface, scalars={"MacroAmount": 0.06, "NormalStrength": 0.8, "StainAmount": 0.85},
                              textures=surface_set(textures, "L0_CeilingTile"),
                              switches={"WorldAligned": False, "HorizontalProjection": True}),
        "Metal": make_instance("MI_L0_PaintedMetal", flat, scalars={"Roughness": 0.38}, vectors={"Color": (0.80, 0.79, 0.74, 1.0)}),
        "Frame": make_instance("MI_L0_TrofferFrame", flat, scalars={"Roughness": 0.32}, vectors={"Color": (0.86, 0.85, 0.81, 1.0)}),
        "Plenum": make_instance("MI_L0_Plenum", flat, scalars={"Roughness": 0.9}, vectors={"Color": (0.03, 0.03, 0.03, 1.0)}),
        "Lens": make_instance("MI_L0_Diffuser", diffuser),
        "LensFlicker": make_instance("MI_L0_DiffuserFlicker", diffuser, scalars={"Luminance": 1200.0},
                                     vectors={"LightColor": (0.85, 0.92, 1.0, 1.0)}),
        "LensDead": make_instance("MI_L0_DiffuserDead", diffuser, scalars={"Luminance": 0.0},
                                  vectors={"DiffuserColor": (0.42, 0.42, 0.40, 1.0)}),
    }


# ---------------------------------------------------------------------------------------------- meshes + kit
def assign_slots(mesh, mats, overrides=None):
    """Assigns materials by the slot names written by export_level0_kit.py."""
    overrides = overrides or {}
    slots = mesh.get_editor_property("static_materials")
    for i, s in enumerate(slots):
        slot = str(s.get_editor_property("material_slot_name"))
        key = overrides.get(slot, slot)
        if key in mats:
            mesh.set_material(i, mats[key])
        else:
            unreal.log_warning(f"[Level0 setup] {mesh.get_name()}: no material for slot '{slot}'")
    EAL.save_loaded_asset(mesh)


def troffer_variant(src, name, mats, lens_key):
    path = f"{MESH_PATH}/{name}"
    # Re-runs keep the existing variant (the kit references it); only its materials are refreshed.
    dup = unreal.load_asset(path) if EAL.does_asset_exist(path) else EAL.duplicate_asset(src.get_path_name(), path)
    assign_slots(dup, mats, {"Lens": lens_key})
    return dup


def piece(mesh, native_cm):
    p = unreal.BRKitPiece()
    p.set_editor_property("mesh", mesh)
    p.set_editor_property("native_size", unreal.Vector(*native_cm))
    p.set_editor_property("pivot_at_center", False)
    return p


def build_kit(meshes, mats):
    for name in ["SM_L0_Wall", "SM_L0_CornerPost", "SM_L0_Pillar", "SM_L0_Floor", "SM_L0_CeilingTile",
                 "SM_L0_GridBar", "SM_L0_Plenum", "SM_L0_Troffer"]:
        if name not in meshes:
            raise RuntimeError(f"{name} was not imported")
        assign_slots(meshes[name], mats)
    flicker = troffer_variant(meshes["SM_L0_Troffer"], "SM_L0_Troffer_Flicker", mats, "LensFlicker")
    dead = troffer_variant(meshes["SM_L0_Troffer"], "SM_L0_Troffer_Dead", mats, "LensDead")

    path = BASE + "/DA_Level0Kit"
    if EAL.does_asset_exist(path):
        kit = unreal.load_asset(path)
    else:
        factory = unreal.DataAssetFactory()
        factory.set_editor_property("data_asset_class", unreal.BRLevel0Kit)
        kit = asset_tools.create_asset("DA_Level0Kit", BASE, unreal.BRLevel0Kit, factory)
    # Native sizes must match Tools/Blender/export_level0_kit.py (see Art/Generated/Kit/kit_manifest.json).
    kit.set_editor_property("wall", piece(meshes["SM_L0_Wall"], (121.92, 12.0, 274.0)))
    kit.set_editor_property("corner_post", piece(meshes["SM_L0_CornerPost"], (12.4, 12.4, 274.0)))
    kit.set_editor_property("pillar", piece(meshes["SM_L0_Pillar"], (42.0, 42.0, 274.0)))
    kit.set_editor_property("floor", piece(meshes["SM_L0_Floor"], (100.0, 100.0, 4.0)))
    kit.set_editor_property("ceiling_tile", piece(meshes["SM_L0_CeilingTile"], (60.96, 60.96, 1.5)))
    kit.set_editor_property("ceiling_grid_bar", piece(meshes["SM_L0_GridBar"], (100.0, 100.0, 1.2)))
    kit.set_editor_property("plenum", piece(meshes["SM_L0_Plenum"], (100.0, 100.0, 2.0)))
    kit.set_editor_property("troffer_lens", piece(meshes["SM_L0_Troffer"], (56.96, 117.92, 0.5)))
    kit.set_editor_property("troffer_lens_flicker", piece(flicker, (56.96, 117.92, 0.5)))
    kit.set_editor_property("troffer_lens_dead", piece(dead, (56.96, 117.92, 0.5)))
    EAL.save_loaded_asset(kit)
    log("built DA_Level0Kit")


def build_test_map():
    if EAL.does_asset_exist(MAP_PATH):
        log("map exists, left untouched: " + MAP_PATH)
        return
    les = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    les.new_level(MAP_PATH)
    les.save_current_level()
    log("created " + MAP_PATH + " (empty on purpose: ABRGameMode builds Level 0 at runtime)")


def main():
    with unreal.ScopedSlowTask(5, "Setting up Level 0 assets") as task:
        task.make_dialog(True)
        task.enter_progress_frame(1, "Importing textures")
        textures = import_textures()
        task.enter_progress_frame(1, "Importing kit meshes")
        meshes = import_meshes()
        task.enter_progress_frame(1, "Building materials")
        mats = build_instances(textures, build_surface_material(textures), build_flat_material(), build_diffuser_material())
        task.enter_progress_frame(1, "Building kit data asset")
        build_kit(meshes, mats)
        task.enter_progress_frame(1, "Creating test map")
        build_test_map()
    log("done")


try:
    main()
except Exception:  # noqa: BLE001 - report and still close the editor in unattended runs
    import traceback
    unreal.log_error("[Level0 setup] FAILED:\n" + traceback.format_exc())
finally:
    # Tools/Windows/Setup.ps1 runs this script in a fresh editor and waits for it to close.
    if os.environ.get("BACKROOMS_SETUP_QUIT") == "1":
        unreal.SystemLibrary.quit_editor()
