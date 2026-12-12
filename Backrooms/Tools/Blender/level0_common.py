"""Shared Blender helpers for the Level 0 kit export and the look-development preview.

Works with Blender 4.2+ / 5.x (tested headless with the 'bpy' 5.3.1 module).
All dimensions are metres. Real-world reference sizes:
  cell        1.2192 m (4 ft)          ceiling tile  0.6096 m (2 ft)
  ceiling     2.74 m                   wall          0.12 m thick
  troffer     0.6096 x 1.2192 m (2x4 ft recessed fluorescent fixture)
"""
import math
import os

import bpy
import bmesh

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TEX = os.path.join(ROOT, "Art", "Generated", "Textures")

CELL = 1.2192
TILE = 0.6096
CEILING_H = 2.74
WALL_T = 0.12
POST_T = WALL_T + 0.004   # slightly proud of the wall faces: avoids coplanar z-fighting
PILLAR_T = 0.42
TBAR_W = 0.024
TBAR_D = 0.012
TROFFER_FRAME = 0.028   # painted steel frame width around the diffuser
TROFFER_RECESS = 0.035  # diffuser sits this far above the ceiling plane


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    return scene


# ------------------------------------------------------------------ geometry
def add_box(bm, x0, y0, z0, x1, y1, z1, uv_layer, skip_bottom=False, skip_top=False):
    """Axis-aligned box with planar UVs in metres on each face (real-world texel density)."""
    v = [bm.verts.new(p) for p in [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
                                   (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]]
    faces = []
    if not skip_bottom:
        faces.append(((v[0], v[3], v[2], v[1]), "z"))
    if not skip_top:
        faces.append(((v[4], v[5], v[6], v[7]), "z"))
    faces += [((v[0], v[1], v[5], v[4]), "y"), ((v[2], v[3], v[7], v[6]), "y"),
              ((v[1], v[2], v[6], v[5]), "x"), ((v[3], v[0], v[4], v[7]), "x")]
    for verts, axis in faces:
        f = bm.faces.new(verts)
        for loop in f.loops:
            co = loop.vert.co
            if axis == "z":
                loop[uv_layer].uv = (co.x, co.y)
            elif axis == "y":
                loop[uv_layer].uv = (co.x, co.z)
            else:
                loop[uv_layer].uv = (co.y, co.z)
    return faces


def add_quad(bm, x0, y0, x1, y1, z, uv_layer, facing_down=False):
    vs = [bm.verts.new((x0, y0, z)), bm.verts.new((x1, y0, z)), bm.verts.new((x1, y1, z)), bm.verts.new((x0, y1, z))]
    f = bm.faces.new(list(reversed(vs)) if facing_down else vs)
    for loop in f.loops:
        loop[uv_layer].uv = (loop.vert.co.x, loop.vert.co.y)
    return f


def mesh_object(name, bm, material=None, collection=None):
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    (collection or bpy.context.scene.collection).objects.link(obj)
    if material is not None:
        if isinstance(material, (list, tuple)):
            for m in material:
                me.materials.append(m)
        else:
            me.materials.append(material)
    return obj


def new_bmesh():
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    return bm, uv


# ------------------------------------------------------------------ materials
def _img(nodes, name, colorspace="sRGB", projection="FLAT"):
    path = os.path.join(TEX, name)
    if not os.path.exists(path):
        raise FileNotFoundError(f"{path} missing - run Tools/Textures/generate_level0_textures.py first")
    n = nodes.new("ShaderNodeTexImage")
    n.image = bpy.data.images.load(path, check_existing=True)
    n.image.colorspace_settings.name = colorspace
    n.projection = projection
    if projection == "BOX":
        n.projection_blend = 0.15
    return n


def _principled(mat):
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return nt, bsdf


def _sparse_patches(N, L, tc, scale, lo, hi, detail=4.0):
    """0..1 mask of sparse, irregular blotches: thresholded fractal noise (lo/hi pick how sparse)."""
    noise = N.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = scale
    noise.inputs["Detail"].default_value = detail
    noise.inputs["Roughness"].default_value = 0.62
    L.new(tc.outputs["Object"], noise.inputs["Vector"])
    rng = N.new("ShaderNodeMapRange")
    rng.inputs["From Min"].default_value = lo
    rng.inputs["From Max"].default_value = hi
    L.new(noise.outputs["Fac"], rng.inputs["Value"])
    return rng.outputs["Result"]


def _multiply_color(N, L, color_out, factor_socket, rgb):
    mix = N.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    L.new(factor_socket, mix.inputs["Factor"])
    L.new(color_out, mix.inputs["A"])
    mix.inputs["B"].default_value = (*rgb, 1.0)
    return mix.outputs["Result"]


def pbr_material(name, prefix, size_m, box=False, normal_strength=1.0, tint=(1, 1, 1), macro=0.12, stain_attr=None,
                 grime=0.0, bevel=0.0, seep=0.0, damp=0.0):
    """PBR material driven by object-space coordinates (= world metres for objects at the origin).

    size_m: physical size covered by one texture repeat. macro: strength of large-scale variation
    (anti-tiling, 2 m period) applied to albedo and roughness.
    """
    mat = bpy.data.materials.new(name)
    nt, bsdf = _principled(mat)
    N, L = nt.nodes, nt.links

    tc = N.new("ShaderNodeTexCoord")
    scale = N.new("ShaderNodeVectorMath")
    scale.operation = "SCALE"
    scale.inputs["Scale"].default_value = 1.0 / size_m
    L.new(tc.outputs["Object"], scale.inputs[0])
    vec = scale.outputs["Vector"]
    proj = "BOX" if box else "FLAT"

    base = _img(N, f"T_{prefix}_BaseColor.png", "sRGB", proj)
    rough = _img(N, f"T_{prefix}_Roughness.png", "Non-Color", proj)
    nrm = _img(N, f"T_{prefix}_Normal_GL.png", "Non-Color", proj)
    for n in (base, rough, nrm):
        L.new(vec, n.inputs["Vector"])

    # Macro variation (independent of the detail repeat) to hide tiling.
    mscale = N.new("ShaderNodeVectorMath")
    mscale.operation = "SCALE"
    mscale.inputs["Scale"].default_value = 1.0 / 2.0
    L.new(tc.outputs["Object"], mscale.inputs[0])
    mtex = _img(N, "T_Macro_Variation.png", "Non-Color", proj)
    L.new(mscale.outputs["Vector"], mtex.inputs["Vector"])
    sep = N.new("ShaderNodeSeparateColor")
    L.new(mtex.outputs["Color"], sep.inputs["Color"])
    mfac = N.new("ShaderNodeMapRange")
    mfac.inputs["To Min"].default_value = 1.0 - macro
    mfac.inputs["To Max"].default_value = 1.0 + macro * 0.5
    L.new(sep.outputs["Red"], mfac.inputs["Value"])

    tint_node = N.new("ShaderNodeMix")
    tint_node.data_type = "RGBA"
    tint_node.blend_type = "MULTIPLY"
    tint_node.inputs["Factor"].default_value = 1.0
    L.new(base.outputs["Color"], tint_node.inputs["A"])
    tint_node.inputs["B"].default_value = (*tint, 1.0)

    albedo = N.new("ShaderNodeVectorMath")
    albedo.operation = "SCALE"
    L.new(tint_node.outputs["Result"], albedo.inputs[0])
    L.new(mfac.outputs["Result"], albedo.inputs["Scale"])
    color_out = albedo.outputs["Vector"]

    if stain_attr:
        # Per-face water stains (ceiling tiles): brownish darkening shaped by noise.
        attr = N.new("ShaderNodeAttribute")
        attr.attribute_name = stain_attr
        attr.attribute_type = "GEOMETRY"
        noise = N.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 3.0
        noise.inputs["Detail"].default_value = 6.0
        L.new(tc.outputs["Object"], noise.inputs["Vector"])
        ramp = N.new("ShaderNodeMapRange")
        ramp.inputs["From Min"].default_value = 0.45
        ramp.inputs["From Max"].default_value = 0.65
        L.new(noise.outputs["Fac"], ramp.inputs["Value"])
        mask = N.new("ShaderNodeMath")
        mask.operation = "MULTIPLY"
        L.new(ramp.outputs["Result"], mask.inputs[0])
        L.new(attr.outputs["Fac"], mask.inputs[1])
        stain = N.new("ShaderNodeMix")
        stain.data_type = "RGBA"
        stain.blend_type = "MULTIPLY"
        L.new(mask.outputs["Value"], stain.inputs["Factor"])
        L.new(color_out, stain.inputs["A"])
        stain.inputs["B"].default_value = (0.55, 0.42, 0.25, 1.0)
        color_out = stain.outputs["Result"]

    if grime:
        # Wall base grime: the bottom ~15 cm of real office walls is darker (shoes, vacuum, dust),
        # broken up by noise so it never reads as a painted stripe. Mirrors GrimeAmount in M_L0_Surface (Unreal).
        sz = N.new("ShaderNodeSeparateXYZ")
        L.new(tc.outputs["Object"], sz.inputs["Vector"])
        gnoise = N.new("ShaderNodeTexNoise")
        gnoise.inputs["Scale"].default_value = 2.2
        gnoise.inputs["Detail"].default_value = 8.0
        L.new(tc.outputs["Object"], gnoise.inputs["Vector"])
        hjit = N.new("ShaderNodeMath")
        hjit.operation = "MULTIPLY_ADD"
        L.new(gnoise.outputs["Fac"], hjit.inputs[0])
        hjit.inputs[1].default_value = 0.16
        hjit.inputs[2].default_value = 0.04
        gr = N.new("ShaderNodeMapRange")
        gr.inputs["From Min"].default_value = 0.0
        gr.inputs["To Min"].default_value = 1.0
        gr.inputs["To Max"].default_value = 0.0
        L.new(sz.outputs["Z"], gr.inputs["Value"])
        L.new(hjit.outputs["Value"], gr.inputs["From Max"])
        gmix = N.new("ShaderNodeMix")
        gmix.data_type = "RGBA"
        gmix.blend_type = "MULTIPLY"
        gfac = N.new("ShaderNodeMath")
        gfac.operation = "MULTIPLY"
        gfac.inputs[1].default_value = grime
        L.new(gr.outputs["Result"], gfac.inputs[0])
        L.new(gfac.outputs["Value"], gmix.inputs["Factor"])
        L.new(color_out, gmix.inputs["A"])
        gmix.inputs["B"].default_value = (0.62, 0.55, 0.42, 1.0)
        color_out = gmix.outputs["Result"]

    if seep:
        # Moisture marks below the ceiling: water from a leaking plenum shows up first along the top of the
        # walls as sparse, warm-brown blotches that fade downwards. Mirrors SeepAmount in M_L0_Surface.
        sz2 = N.new("ShaderNodeSeparateXYZ")
        L.new(tc.outputs["Object"], sz2.inputs["Vector"])
        band = N.new("ShaderNodeMapRange")
        band.inputs["From Min"].default_value = CEILING_H - 0.95
        band.inputs["From Max"].default_value = CEILING_H
        band.interpolation_type = "SMOOTHSTEP"
        L.new(sz2.outputs["Z"], band.inputs["Value"])
        patches = _sparse_patches(N, L, tc, 1.7, 0.50, 0.58, detail=6.0)
        m = N.new("ShaderNodeMath")
        m.operation = "MULTIPLY"
        L.new(band.outputs["Result"], m.inputs[0])
        L.new(patches, m.inputs[1])
        amt = N.new("ShaderNodeMath")
        amt.operation = "MULTIPLY"
        amt.inputs[1].default_value = seep
        L.new(m.outputs["Value"], amt.inputs[0])
        color_out = _multiply_color(N, L, color_out, amt.outputs["Value"], (0.70, 0.55, 0.34))

    if damp:
        # Large, faint damp patches in the carpet: slightly darker and warmer, never a hard edge.
        patches = _sparse_patches(N, L, tc, 0.45, 0.50, 0.64, detail=4.0)
        amt = N.new("ShaderNodeMath")
        amt.operation = "MULTIPLY"
        amt.inputs[1].default_value = damp
        L.new(patches, amt.inputs[0])
        color_out = _multiply_color(N, L, color_out, amt.outputs["Value"], (0.74, 0.68, 0.56))

    L.new(color_out, bsdf.inputs["Base Color"])
    L.new(rough.outputs["Color"], bsdf.inputs["Roughness"])
    nmap = N.new("ShaderNodeNormalMap")
    nmap.inputs["Strength"].default_value = normal_strength
    L.new(nrm.outputs["Color"], nmap.inputs["Color"])
    if bevel > 0.0:
        # Rounded edges in the shader: real drywall corners are never knife sharp, and the thin
        # highlight they catch is one of the strongest "this is a photo" cues.
        bev = N.new("ShaderNodeBevel")
        bev.samples = 6
        bev.inputs["Radius"].default_value = bevel
        L.new(nmap.outputs["Normal"], bev.inputs["Normal"])
        L.new(bev.outputs["Normal"], bsdf.inputs["Normal"])
    else:
        L.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Metallic"].default_value = 0.0
    return mat


def wall_distance_mask(bounds_m, rects_m, res_m=0.03, full_m=0.08, fade_m=0.22):
    """Dust-line mask for the carpet: 1 within full_m of any wall/post/pillar footprint, fading to 0 at fade_m.

    bounds_m: (x0, y0, x1, y1) of the floor. rects_m: wall footprints (x0, y0, x1, y1). Returns (w, h, pixels)
    with pixels as a flat RGBA float list, row-major from (x0, y0). The distance is octagonal (alternating 4- and
    8-neighbour dilation), close enough to Euclidean for a 22 cm band. Mirrors the distance-field probe in
    M_L0_Surface (Unreal), which fades from 8 cm to 22 cm.
    """
    import numpy as np

    x0, y0, x1, y1 = bounds_m
    w = int(math.ceil((x1 - x0) / res_m))
    h = int(math.ceil((y1 - y0) / res_m))
    occ = np.zeros((h, w), dtype=bool)
    for rx0, ry0, rx1, ry1 in rects_m:
        i0 = max(int((rx0 - x0) / res_m), 0)
        i1 = min(int(math.ceil((rx1 - x0) / res_m)), w)
        j0 = max(int((ry0 - y0) / res_m), 0)
        j1 = min(int(math.ceil((ry1 - y0) / res_m)), h)
        if i0 < i1 and j0 < j1:
            occ[j0:j1, i0:i1] = True
    steps = int(math.ceil(fade_m / res_m))
    dist = np.where(occ, 0, steps + 1).astype(np.int16)
    cur = occ.copy()
    for k in range(1, steps + 1):
        nxt = cur.copy()
        nxt[1:, :] |= cur[:-1, :]
        nxt[:-1, :] |= cur[1:, :]
        nxt[:, 1:] |= cur[:, :-1]
        nxt[:, :-1] |= cur[:, 1:]
        if k % 2 == 0:  # diagonals every other step: octagonal metric
            nxt[1:, 1:] |= cur[:-1, :-1]
            nxt[1:, :-1] |= cur[:-1, 1:]
            nxt[:-1, 1:] |= cur[1:, :-1]
            nxt[:-1, :-1] |= cur[1:, 1:]
        dist[nxt & ~cur] = k
        cur = nxt
    d = dist.astype(np.float32) * res_m
    t = np.clip((fade_m - d) / (fade_m - full_m), 0.0, 1.0)
    t = t * t * (3.0 - 2.0 * t)  # smoothstep
    rgba = np.empty((h, w, 4), dtype=np.float32)
    rgba[..., 0] = rgba[..., 1] = rgba[..., 2] = t
    rgba[..., 3] = 1.0
    return w, h, rgba.ravel()


def add_edge_grime(mat, bounds_m, rects_m, amount=0.6, rgb=(0.55, 0.47, 0.36)):
    """Darkens the carpet's Base Color along wall bases using wall_distance_mask (carpet UVs are world metres)."""
    w, h, pixels = wall_distance_mask(bounds_m, rects_m)
    img = bpy.data.images.new("T_L0_EdgeGrime_Mask", w, h, alpha=False, float_buffer=False)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(pixels)
    img.pack()

    nt = mat.node_tree
    N, L = nt.nodes, nt.links
    bsdf = next(n for n in N if n.type == "BSDF_PRINCIPLED")
    link = next(l for l in nt.links if l.to_node == bsdf and l.to_socket.name == "Base Color")
    color_out = link.from_socket
    nt.links.remove(link)

    x0, y0, x1, y1 = bounds_m
    uv = N.new("ShaderNodeUVMap")
    mapping = N.new("ShaderNodeMapping")
    mapping.inputs["Location"].default_value = (-x0 / (x1 - x0), -y0 / (y1 - y0), 0.0)
    mapping.inputs["Scale"].default_value = (1.0 / (x1 - x0), 1.0 / (y1 - y0), 1.0)
    L.new(uv.outputs["UV"], mapping.inputs["Vector"])
    tex = N.new("ShaderNodeTexImage")
    tex.image = img
    tex.extension = "EXTEND"
    tex.interpolation = "Linear"
    L.new(mapping.outputs["Vector"], tex.inputs["Vector"])

    # Break the band up so it reads as dust, not as a painted border.
    tc = N.new("ShaderNodeTexCoord")
    patches = _sparse_patches(N, L, tc, 6.0, 0.30, 0.70, detail=6.0)
    vary = N.new("ShaderNodeMapRange")
    vary.inputs["To Min"].default_value = 0.6
    L.new(patches, vary.inputs["Value"])
    fac = N.new("ShaderNodeMath")
    fac.operation = "MULTIPLY"
    L.new(tex.outputs["Color"], fac.inputs[0])
    L.new(vary.outputs["Result"], fac.inputs[1])
    fac2 = N.new("ShaderNodeMath")
    fac2.operation = "MULTIPLY"
    fac2.inputs[1].default_value = amount
    L.new(fac.outputs["Value"], fac2.inputs[0])
    L.new(_multiply_color(N, L, color_out, fac2.outputs["Value"], rgb), bsdf.inputs["Base Color"])


def simple_material(name, color, roughness, metallic=0.0):
    mat = bpy.data.materials.new(name)
    _, bsdf = _principled(mat)
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    return mat


def emissive_lens_material(name, color, strength, camera_only=True, falloff=True):
    """Diffuser lens. When camera_only, the lens is only visible to camera rays and the area lamp
    does the actual lighting: avoids double counting and keeps the render noise low."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    N, L = nt.nodes, nt.links
    out = N.new("ShaderNodeOutputMaterial")
    emit = N.new("ShaderNodeEmission")
    emit.inputs["Color"].default_value = (*color, 1.0)
    emit.inputs["Strength"].default_value = strength
    if falloff:
        # Prismatic diffusers are brightest over the tubes and fall off towards the frame.
        # Lens quads carry 0..1 UVs; d = distance to the nearest edge in UV space.
        uvn = N.new("ShaderNodeUVMap")
        sep = N.new("ShaderNodeSeparateXYZ")
        L.new(uvn.outputs["UV"], sep.inputs["Vector"])
        def edge(axis):
            a = N.new("ShaderNodeMath"); a.operation = "PINGPONG"; a.inputs[1].default_value = 0.5
            L.new(sep.outputs[axis], a.inputs[0])
            return a.outputs["Value"]
        mn = N.new("ShaderNodeMath"); mn.operation = "MINIMUM"
        L.new(edge("X"), mn.inputs[0]); L.new(edge("Y"), mn.inputs[1])
        rng = N.new("ShaderNodeMapRange")
        rng.inputs["From Min"].default_value = 0.0
        rng.inputs["From Max"].default_value = 0.22
        rng.inputs["To Min"].default_value = 0.35
        rng.inputs["To Max"].default_value = 1.0
        L.new(mn.outputs["Value"], rng.inputs["Value"])
        st = N.new("ShaderNodeMath"); st.operation = "MULTIPLY"; st.inputs[1].default_value = strength
        L.new(rng.outputs["Result"], st.inputs[0])
        L.new(st.outputs["Value"], emit.inputs["Strength"])
    if not camera_only:
        L.new(emit.outputs["Emission"], out.inputs["Surface"])
        return mat
    diffuse = N.new("ShaderNodeBsdfDiffuse")
    diffuse.inputs["Color"].default_value = (0.8, 0.8, 0.78, 1.0)
    lp = N.new("ShaderNodeLightPath")
    mix = N.new("ShaderNodeMixShader")
    L.new(lp.outputs["Is Camera Ray"], mix.inputs["Fac"])
    L.new(diffuse.outputs["BSDF"], mix.inputs[1])
    L.new(emit.outputs["Emission"], mix.inputs[2])
    L.new(mix.outputs["Shader"], out.inputs["Surface"])
    return mat


def level0_materials():
    return {
        # Final colour targets are tuned here, not baked into the textures.
        "wall": pbr_material("M_L0_Wallpaper", "L0_Wallpaper", 0.53, box=True, normal_strength=1.0, tint=(1.0, 0.97, 0.88), macro=0.10,
                             grime=0.35, bevel=0.006, seep=0.75),
        "carpet": pbr_material("M_L0_Carpet", "L0_Carpet", 0.60, normal_strength=1.4, tint=(1.06, 1.0, 0.80), macro=0.16,
                               damp=0.55),
        "ceiling": pbr_material("M_L0_CeilingTile", "L0_CeilingTile", TILE, normal_strength=0.8, macro=0.06, stain_attr="stain"),
        "metal": simple_material("M_L0_PaintedMetal", (0.80, 0.79, 0.74), 0.38),
        "housing": simple_material("M_L0_TrofferHousing", (0.86, 0.85, 0.81), 0.32),
        "plenum": simple_material("M_L0_Plenum", (0.03, 0.03, 0.03), 0.9),
        "lens": emissive_lens_material("M_L0_TrofferLens", (1.0, 0.965, 0.88), 11.0),
        "lens_flicker": emissive_lens_material("M_L0_TrofferLensFlicker", (0.85, 0.92, 1.0), 2.0),
        "lens_dead": simple_material("M_L0_TrofferLensDead", (0.42, 0.42, 0.40), 0.3),
    }
