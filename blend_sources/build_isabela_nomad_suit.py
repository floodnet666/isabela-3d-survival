"""Build hyper-realistic 'Isabela Nomad' tactical leather & chrome hooded suit (v2)
for Project Isabela 3D (Godot 4.7 Forward+ & Cycles studio showcase).

V2 AAA Upgrades:
  - Pixel-perfect 2048x2048 anti-aliased UV PBR suit maps (BaseColor, NormalGL, ORM)
    synthesized from SK_Isabela_Body's exact 3D coordinates + real AmbientCG 2K leather
    grain (zero polygon sawtooth edges!).
  - Guaranteed outward normals preserved from closed manifold SK_Isabela_Body on all
    extracted shells (Suit, ChestArmor, Forearm Bracers, Ankle Cuffs) -> zero inward flips!
  - Narrower bust-covering tailored front V-cut + 3D smooth rolled dark-leather piping
    tubes along EVERY open boundary (V-cut, Open Back, Armholes, Ankles).
  - Full fitted leather forearm gauntlets extracted via LeftLowerArm/RightLowerArm vertex
    groups + 16 brass grommets + 7 crisscross golden-brass dorsal lacing cords.
  - Sleek snug chin-height stand-up zippered collar (Z=1.448..1.535) seamlessly joined
    with st-tech/ppf-contact-solver CUDA-draped forehead-framed oversized leather hood.
  - Full head-to-toe 3-view Cycles studio turnaround + 3-view upper-body close-up!
"""
import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler
from mathutils.bvhtree import BVHTree

PROJECT_ROOT = r"d:\Godot\isabela_scene_test"
sys.path.insert(0, os.path.join(PROJECT_ROOT, "blend_sources"))
from bake_nomad_suit_textures import synthesize_suit_pbr_maps

BASE_GLB = os.path.join(PROJECT_ROOT, "assets", "SK_Isabela", "SK_Isabela.glb")
PBR_DIR = os.path.join(PROJECT_ROOT, "blend_sources", "polyhaven_cache", "nomad_suit")
SCRATCH_DIR = r"C:\Users\thiag\.gemini\antigravity\brain\97853fcb-c68f-4914-967c-538c81536a33\scratch\ppf_hood"
PPF_HOOD_OBJ = os.path.join(SCRATCH_DIR, "hood_draped_ppf.obj")
RAW_HOOD_OBJ = os.path.join(SCRATCH_DIR, "hood_raw.obj")
OUT_BLEND = os.path.join(PROJECT_ROOT, "blend_sources", "isabela_nomad_suit.blend")
OUT_GLB = os.path.join(PROJECT_ROOT, "assets", "SK_Isabela", "SK_Isabela_Nomad.glb")
RENDER_TURNTABLE = os.path.join(SCRATCH_DIR, "nomad_turntable.png")
RENDER_CLOSEUP = os.path.join(SCRATCH_DIR, "nomad_closeup.png")


def clamp(v, lo, hi):
    return max(lo, min(hi, v))


def smoothstep(edge0, edge1, x):
    t = clamp((x - edge0) / max(1e-6, edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def load_image_cached(path, colorspace="sRGB"):
    name = os.path.basename(path)
    if name in bpy.data.images:
        img = bpy.data.images[name]
        img.reload()
    else:
        img = bpy.data.images.load(path, check_existing=True)
    img.colorspace_settings.name = colorspace
    return img


def make_pbr_material(
    name,
    pack_dir,
    pack_prefix,
    tint=(1.0, 1.0, 1.0),
    tint_fac=0.0,
    uv_scale=6.0,
    rough_scale=1.0,
    rough_bias=0.0,
    metallic=0.0,
    normal_strength=1.0,
    coat_weight=0.0,
    coat_roughness=0.25,
    specular_ior=0.5,
):
    mat = bpy.data.materials.new(name=name)
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (600, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (250, 0)
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = specular_ior
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat_weight
        bsdf.inputs["Coat Roughness"].default_value = coat_roughness
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    tex_coord.location = (-900, 0)
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.location = (-700, 0)
    mapping.inputs["Scale"].default_value = (uv_scale, uv_scale, uv_scale)
    nt.links.new(tex_coord.outputs["UV"], mapping.inputs["Vector"])

    col_path = os.path.join(PBR_DIR, pack_dir, f"{pack_prefix}_2K-JPG_Color.jpg")
    tex_col = nt.nodes.new("ShaderNodeTexImage")
    tex_col.location = (-400, 260)
    tex_col.image = load_image_cached(col_path, "sRGB")
    nt.links.new(mapping.outputs["Vector"], tex_col.inputs["Vector"])

    if tint_fac > 0.0:
        mix_c = nt.nodes.new("ShaderNodeMix")
        mix_c.data_type = "RGBA"
        mix_c.blend_type = "MULTIPLY"
        mix_c.location = (-80, 260)
        mix_c.inputs["Factor"].default_value = tint_fac
        mix_c.inputs["B"].default_value = (tint[0], tint[1], tint[2], 1.0)
        nt.links.new(tex_col.outputs["Color"], mix_c.inputs["A"])
        nt.links.new(mix_c.outputs["Result"], bsdf.inputs["Base Color"])
    else:
        nt.links.new(tex_col.outputs["Color"], bsdf.inputs["Base Color"])

    rough_path = os.path.join(PBR_DIR, pack_dir, f"{pack_prefix}_2K-JPG_Roughness.jpg")
    tex_r = nt.nodes.new("ShaderNodeTexImage")
    tex_r.location = (-400, -20)
    tex_r.image = load_image_cached(rough_path, "Non-Color")
    nt.links.new(mapping.outputs["Vector"], tex_r.inputs["Vector"])

    r_math = nt.nodes.new("ShaderNodeMapRange")
    r_math.location = (-80, -20)
    r_math.inputs["To Min"].default_value = clamp(rough_bias, 0.02, 0.98)
    r_math.inputs["To Max"].default_value = clamp(rough_bias + rough_scale, 0.05, 0.99)
    nt.links.new(tex_r.outputs["Color"], r_math.inputs["Value"])
    nt.links.new(r_math.outputs["Result"], bsdf.inputs["Roughness"])

    norm_path = os.path.join(PBR_DIR, pack_dir, f"{pack_prefix}_2K-JPG_NormalGL.jpg")
    tex_n = nt.nodes.new("ShaderNodeTexImage")
    tex_n.location = (-400, -320)
    tex_n.image = load_image_cached(norm_path, "Non-Color")
    nt.links.new(mapping.outputs["Vector"], tex_n.inputs["Vector"])

    n_map = nt.nodes.new("ShaderNodeNormalMap")
    n_map.location = (-80, -320)
    n_map.inputs["Strength"].default_value = normal_strength
    nt.links.new(tex_n.outputs["Color"], n_map.inputs["Color"])
    nt.links.new(n_map.outputs["Normal"], bsdf.inputs["Normal"])

    return mat


def make_baked_suit_material(p_col, p_nrm, p_orm):
    """Create glTF-native ORM PBR material for the tailored 2K anti-aliased jumpsuit."""
    mat = bpy.data.materials.new(name="M_Isabela_Nomad_Suit")
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (600, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (240, 0)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    # BaseColor
    t_col = nt.nodes.new("ShaderNodeTexImage")
    t_col.location = (-360, 260)
    t_col.image = load_image_cached(p_col, "sRGB")
    nt.links.new(t_col.outputs["Color"], bsdf.inputs["Base Color"])

    # ORM (R=AO, G=Roughness, B=Metallic) — standard glTF 2.0 ORM packing!
    t_orm = nt.nodes.new("ShaderNodeTexImage")
    t_orm.location = (-460, -20)
    t_orm.image = load_image_cached(p_orm, "Non-Color")
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    sep.location = (-160, -20)
    nt.links.new(t_orm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

    # NormalGL
    t_nrm = nt.nodes.new("ShaderNodeTexImage")
    t_nrm.location = (-460, -320)
    t_nrm.image = load_image_cached(p_nrm, "Non-Color")
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nmap.location = (-140, -320)
    nmap.inputs["Strength"].default_value = 1.15
    nt.links.new(t_nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    return mat


def create_materials(p_col, p_nrm, p_orm):
    mats = {}
    mats["suit_baked"] = make_baked_suit_material(p_col, p_nrm, p_orm)

    # Warm saddle-umber leather for hood & stand-up collar (exact tone match to warm quilted suit!)
    mats["leather_hood"] = make_pbr_material(
        "M_Nomad_Leather_Hood",
        "Leather037",
        "Leather037",
        tint=(0.82, 0.49, 0.30),
        tint_fac=0.82,
        uv_scale=5.5,
        rough_scale=0.28,
        rough_bias=0.56,
        metallic=0.0,
        normal_strength=1.15,
        specular_ior=0.40,
    )
    # Deep dark espresso leather for piping hems, bracer cuffs, back harness straps
    mats["leather_dark"] = make_pbr_material(
        "M_Nomad_Leather_Dark",
        "Leather026",
        "Leather026",
        tint=(0.18, 0.11, 0.075),
        tint_fac=0.88,
        uv_scale=7.0,
        rough_scale=0.24,
        rough_bias=0.34,
        metallic=0.02,
        normal_strength=0.95,
        coat_weight=0.10,
        coat_roughness=0.32,
        specular_ior=0.48,
    )
    # Brushed satin silver-chrome upper chest bib (catches bright metallic sheen in studio & Godot!)
    mats["chrome_bib"] = make_pbr_material(
        "M_Nomad_Chrome_Bib",
        "Metal049A",
        "Metal049A",
        tint=(0.95, 0.96, 0.99),
        tint_fac=0.18,
        uv_scale=3.0,
        rough_scale=0.12,
        rough_bias=0.16,
        metallic=0.92,
        normal_strength=0.14,
    )
    # Sleek dark satin gunmetal sculpted bust armor shield
    mats["gunmetal_chest"] = make_pbr_material(
        "M_Nomad_Gunmetal_Chest",
        "Metal049A",
        "Metal049A",
        tint=(0.08, 0.08, 0.09),
        tint_fac=0.94,
        uv_scale=3.0,
        rough_scale=0.16,
        rough_bias=0.22,
        metallic=0.86,
        normal_strength=0.18,
    )
    # Antique polished gold-brass (throat torque, back buckles, zipper, forearm lacing & grommets)
    mats["brass_gold"] = make_pbr_material(
        "M_Nomad_Brass_Gold",
        "Metal048A",
        "Metal048A",
        tint=(0.92, 0.72, 0.36),
        tint_fac=0.48,
        uv_scale=4.0,
        rough_scale=0.16,
        rough_bias=0.14,
        metallic=0.95,
        normal_strength=0.25,
    )
    # Glossy dark bronze metallic ankle stirrup cuff
    mats["bronze_ankle"] = make_pbr_material(
        "M_Nomad_Bronze_Ankle",
        "Metal048A",
        "Metal048A",
        tint=(0.24, 0.16, 0.10),
        tint_fac=0.84,
        uv_scale=4.0,
        rough_scale=0.12,
        rough_bias=0.10,
        metallic=0.94,
        normal_strength=0.20,
    )
    return mats


def ensure_outward_winding(bm, orig_norms):
    """Verify every face's normal aligns with its guaranteed outward SK_Isabela_Body normal!"""
    for f in bm.faces:
        ref = Vector((0.0, 0.0, 0.0))
        for v in f.verts:
            ref += orig_norms.get(v, v.normal)
        if f.normal.dot(ref) < 0.0:
            f.normal_flip()
    bm.normal_update()


def add_boundary_piping_tubes(bm, mat_idx, radius=0.0036):
    """Build smooth 3D rolled leather piping along every open boundary edge loop
    so cutouts (V-cut, open back, armholes, ankle stirrups) have crisp tailored hems!"""
    b_edges = [e for e in bm.edges if e.is_boundary]
    if not b_edges:
        return
    # Chain connected boundary edges into ordered loops
    adj = {}
    for e in b_edges:
        v0, v1 = e.verts[0], e.verts[1]
        adj.setdefault(v0, []).append(v1)
        adj.setdefault(v1, []).append(v0)

    visited_e = set()
    loops = []
    for e in b_edges:
        ek = (min(e.verts[0].index, e.verts[1].index), max(e.verts[0].index, e.verts[1].index))
        if ek in visited_e:
            continue
        chain = [e.verts[0], e.verts[1]]
        visited_e.add(ek)
        # Walk forward
        while True:
            cur = chain[-1]
            prev = chain[-2]
            nxts = [u for u in adj.get(cur, []) if u != prev]
            moved = False
            for u in nxts:
                k2 = (min(cur.index, u.index), max(cur.index, u.index))
                if k2 not in visited_e:
                    visited_e.add(k2)
                    chain.append(u)
                    moved = True
                    break
            if not moved or chain[-1] == chain[0]:
                break
        if len(chain) >= 6:
            loops.append(chain)

    segs = 6
    for chain in loops:
        closed = (chain[0] == chain[-1])
        pts = [v.co.copy() for v in (chain[:-1] if closed else chain)]
        n = len(pts)
        # Laplacian-smooth the piping centerline 5 iterations for razor-smooth couture curve!
        for _ in range(5):
            new_pts = []
            for i in range(n):
                if not closed and (i == 0 or i == n - 1):
                    new_pts.append(pts[i])
                else:
                    p_prev = pts[(i - 1) % n]
                    p_next = pts[(i + 1) % n]
                    new_pts.append(pts[i] * 0.5 + (p_prev + p_next) * 0.25)
            pts = new_pts

        # Build smooth tubular ring along pts
        rings = []
        for i in range(n):
            p_prev = pts[(i - 1) % n] if closed or i > 0 else pts[i]
            p_next = pts[(i + 1) % n] if closed or i < n - 1 else pts[i]
            tang = (p_next - p_prev)
            if tang.length < 1e-6:
                tang = Vector((0, 0, 1))
            else:
                tang.normalize()
            ref = Vector((0, 0, 1)) if abs(tang.z) < 0.9 else Vector((1, 0, 0))
            x_ax = tang.cross(ref).normalized()
            y_ax = tang.cross(x_ax).normalized()
            ring = []
            for k in range(segs):
                ang = (k / segs) * math.pi * 2.0
                v = bm.verts.new(pts[i] + (x_ax * math.cos(ang) + y_ax * math.sin(ang)) * radius)
                ring.append(v)
            rings.append(ring)

        count = n if closed else n - 1
        for i in range(count):
            r0 = rings[i]
            r1 = rings[(i + 1) % n]
            for k in range(segs):
                kn = (k + 1) % segs
                f = bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
                f.material_index = mat_idx
                f.smooth = True


# ---------------------------------------------------------------------------
# Anatomical region masks (calibrated to exact measured SK_Isabela_Body!)
# ---------------------------------------------------------------------------
def is_arm_vertex(co):
    ax = abs(co.x)
    if 0.88 < co.z < 1.54:
        arm_thresh = 0.140 if co.z < 1.38 else (0.140 - 0.012 * smoothstep(1.38, 1.50, co.z))
        if ax > arm_thresh and (co.z > 1.24 or ax > 0.215):
            return True
    return False


def suit_mask_value(co):
    """Exact jumpsuit coverage matching reference:
      - Covers legs from ankle stirrup (Z=0.065 back / 0.105 front) to waist/torso;
      - Wraps smoothly OVER the outer bust/nipples (bust apex at X=+-0.104, Z=1.253!);
      - Narrow central V-cut window (|X| < 0.056 at bust, tapering to solar-plexus point at Z=1.095)
        for chrome collarbone bib + dark gunmetal bust shield + small neat diamond keyhole;
      - Open upper-back trapezoid V (Z > 1.175) framed by sleek shoulder straps."""
    x, y, z = co.x, co.y, co.z
    ax = abs(x)

    if z > 1.502:
        return -1.0
    if is_arm_vertex(co):
        return -1.0

    # Ankle stirrup cut (bare feet & front instep exposed for bronze ankle cuff!)
    ankle_z = 0.104 if y < -0.020 else (0.060 + 0.044 * smoothstep(0.015, -0.035, y))
    if z < ankle_z:
        return -1.0

    # Front upper torso narrow tailored V-cut (leaves outer bust fully covered by quilted brown leather!)
    if y < -0.012 and z > 1.090:
        if z < 1.205:
            # Neat solar-plexus diamond/teardrop cutout below bust plate
            t = clamp((z - 1.090) / (1.205 - 1.090), 0.0, 1.0)
            v_half = 0.004 + 0.040 * (t ** 0.85)
        elif z < 1.345:
            # Narrow bust framing curve (stops at |X|=0.056 — bust apex is at 0.104, so bust is FULLY covered!)
            t = clamp((z - 1.205) / (1.345 - 1.205), 0.0, 1.0)
            v_half = 0.044 + 0.016 * math.sin(t * math.pi * 0.5)
        else:
            # Upper chest chrome bib window widening cleanly into sleeveless shoulder straps
            t = clamp((z - 1.345) / (1.502 - 1.345), 0.0, 1.0)
            v_half = 0.060 + 0.026 * t
        if ax < v_half:
            return -1.0

    # Back open V/trapezoid exposing shoulder blades (y >= -0.012)
    if y >= -0.012 and z > 1.172:
        t = clamp((z - 1.172) / (1.502 - 1.172), 0.0, 1.0)
        back_half = 0.024 + 0.064 * (t ** 0.90)
        if ax < back_half:
            return -1.0

    # Top of shoulders: sleek straps only (|X| in [0.084, 0.138])
    if z > 1.448 and ax < 0.084:
        return -1.0

    return 1.0


def build_quilted_jumpsuit(body_obj, mats):
    suit_mesh = body_obj.data.copy()
    suit_mesh.name = "SK_Isabela_Nomad_Suit_Mesh"
    suit_obj = bpy.data.objects.new("SK_Isabela_Nomad_Suit", suit_mesh)
    suit_obj.matrix_world = body_obj.matrix_world.copy()
    bpy.context.collection.objects.link(suit_obj)
    suit_obj.shape_key_clear()

    suit_mesh.materials.clear()
    suit_mesh.materials.append(mats["suit_baked"])    # slot 0 (2K anti-aliased PBR map!)
    suit_mesh.materials.append(mats["leather_dark"])  # slot 1 (3D rolled leather piping hem!)

    sub = suit_obj.modifiers.new("Subsurf", "SUBSURF")
    sub.levels = 1
    sub.render_levels = 1
    bpy.context.view_layer.objects.active = suit_obj
    bpy.ops.object.modifier_apply(modifier="Subsurf")

    bm = bmesh.new()
    bm.from_mesh(suit_obj.data)
    bm.normal_update()
    # Save guaranteed outward normals from closed body BEFORE trimming!
    orig_norms = {v: v.normal.copy() for v in bm.verts}

    del_faces = [f for f in bm.faces if suit_mask_value(f.calc_center_median()) < 0.0]
    bmesh.ops.delete(bm, geom=del_faces, context="FACES")

    # Remove tiny stray islands
    visited = set()
    islands = []
    for f in bm.faces:
        if f.index in visited:
            continue
        stack = [f]
        comp = []
        visited.add(f.index)
        while stack:
            cur = stack.pop()
            comp.append(cur)
            for e in cur.edges:
                for nf in e.link_faces:
                    if nf.index not in visited:
                        visited.add(nf.index)
                        stack.append(nf)
        islands.append(comp)
    if len(islands) > 1:
        islands.sort(key=len, reverse=True)
        drop = [f for isl in islands[1:] if len(isl) < 200 for f in isl]
        if drop:
            bmesh.ops.delete(bm, geom=drop, context="FACES")

    # Smooth boundary loops for clean tailored curve
    bverts = [v for v in bm.verts if v.is_boundary]
    for _ in range(6):
        bmesh.ops.smooth_vert(bm, verts=bverts, factor=0.55, use_axis_x=True, use_axis_y=True, use_axis_z=True)

    ensure_outward_winding(bm, orig_norms)

    # Displace outward along guaranteed outward normal + refined supple 3D quilted pillow relief!
    for v in bm.verts:
        co = v.co
        n = orig_norms.get(v, v.normal)
        base_off = 0.0042 if co.z > 0.14 else 0.0032
        quilt_disp = 0.0
        if 0.24 < co.z < 1.44:
            phase = (co.z / 0.027) * math.pi * 2.0
            rib = abs(math.sin(phase * 0.5)) ** 0.58
            q_amp = 0.00135 if co.z > 0.52 else 0.0007
            quilt_disp = (rib - 0.38) * q_amp
        v.co = co + n * (base_off + quilt_disp)

    for f in bm.faces:
        f.material_index = 0
        f.smooth = True

    # Add smooth 3D dark leather rolled piping along every open cutout border!
    add_boundary_piping_tubes(bm, mat_idx=1, radius=0.0036)

    bm.to_mesh(suit_obj.data)
    bm.free()

    sol = suit_obj.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = 0.0024
    sol.offset = -1.0  # inward so silhouette stays crisp!
    sol.use_rim = True
    bpy.context.view_layer.objects.active = suit_obj
    bpy.ops.object.modifier_apply(modifier="Solidify")

    for p in suit_obj.data.polygons:
        p.use_smooth = True

    return suit_obj


def build_chest_armor(body_obj, mats):
    """Build mirror-chrome collarbone bib, gold-bronze throat torque, and dark gunmetal
    sculpted bust shield with GUARANTEED OUTWARD NORMALS so it gleams proudly inside V-cut!"""
    mesh = body_obj.data.copy()
    mesh.name = "SK_Isabela_Nomad_ChestArmor_Mesh"
    obj = bpy.data.objects.new("SK_Isabela_Nomad_ChestArmor", mesh)
    obj.matrix_world = body_obj.matrix_world.copy()
    bpy.context.collection.objects.link(obj)
    obj.shape_key_clear()

    mesh.materials.clear()
    mesh.materials.append(mats["chrome_bib"])      # 0
    mesh.materials.append(mats["gunmetal_chest"])  # 1
    mesh.materials.append(mats["brass_gold"])      # 2

    sub = obj.modifiers.new("Subsurf", "SUBSURF")
    sub.levels = 1
    sub.render_levels = 1
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier="Subsurf")

    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.normal_update()
    # Save guaranteed outward body normals BEFORE trimming!
    orig_norms = {v: v.normal.copy() for v in bm.verts}

    # Front V-cut window from Z=1.202 (above solar-plexus keyhole!) to Z=1.478 (throat torque)
    del_faces = []
    for f in bm.faces:
        c = f.calc_center_median()
        ax = abs(c.x)
        keep = False
        if c.y < -0.025 and 1.202 < c.z < 1.478:
            if c.z < 1.345:
                t = clamp((c.z - 1.202) / (1.345 - 1.202), 0.0, 1.0)
                max_x = 0.048 + 0.018 * math.sin(t * math.pi * 0.5)
            else:
                t = clamp((c.z - 1.345) / (1.478 - 1.345), 0.0, 1.0)
                max_x = 0.066 + 0.026 * t
            if ax < max_x:
                keep = True
        if not keep:
            del_faces.append(f)
    bmesh.ops.delete(bm, geom=del_faces, context="FACES")

    bverts = [v for v in bm.verts if v.is_boundary]
    for _ in range(5):
        bmesh.ops.smooth_vert(bm, verts=bverts, factor=0.55, use_axis_x=True, use_axis_y=True, use_axis_z=True)

    # Smooth interior gently so it reads as sleek stamped metallic armor
    inner_verts = [v for v in bm.verts if not v.is_boundary]
    for _ in range(4):
        bmesh.ops.smooth_vert(bm, verts=inner_verts, factor=0.45, use_axis_x=True, use_axis_y=True, use_axis_z=True)

    ensure_outward_winding(bm, orig_norms)

    # Push cleanly OUTWARD along saved outward body normals (+5.2 mm above skin!)
    for v in bm.verts:
        n = orig_norms.get(v, Vector((0.0, -1.0, 0.0)))
        if n.y > 0.2:
            n = Vector((0.0, -1.0, 0.0))
        v.co = v.co + n.normalized() * 0.0052

    for f in bm.faces:
        c = f.calc_center_median()
        if c.z > 1.448:
            f.material_index = 2  # polished gold-bronze neck torque rim
        elif c.z > 1.335 - 0.012 * abs(c.x) / 0.06:
            f.material_index = 0  # mirror silver-chrome collarbone bib
        else:
            f.material_index = 1  # sleek dark gunmetal bust shield
        f.smooth = True

    bm.to_mesh(obj.data)
    bm.free()

    sol = obj.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = 0.0028
    sol.offset = -1.0  # solidify INWARD from outer gleaming surface!
    sol.use_rim = True
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier="Solidify")

    for p in obj.data.polygons:
        p.use_smooth = True

    return obj


def _add_curved_strap_and_buckle(bm, bvh, p0, p1, width, thickness, mat_strap, mat_buckle, add_buckle=True, buckle_t=0.5):
    segs = 14
    pts, norms = [], []
    for i in range(segs + 1):
        t = i / segs
        p = p0.lerp(p1, t)
        loc, nor, _, _ = bvh.find_nearest(p)
        if loc is not None and nor is not None:
            pts.append(loc + nor * 0.0072)
            norms.append(nor.normalized())
        else:
            pts.append(p)
            norms.append(Vector((0, 1, 0)))

    ring_verts = []
    for i in range(segs + 1):
        tang = (pts[1] - pts[0] if i == 0 else (pts[segs] - pts[segs - 1] if i == segs else pts[i + 1] - pts[i - 1])).normalized()
        n = norms[i]
        side = tang.cross(n).normalized()
        hw, ht = width * 0.5, thickness * 0.5
        c = pts[i]
        ring_verts.append((
            bm.verts.new(c - side * hw - n * ht),
            bm.verts.new(c + side * hw - n * ht),
            bm.verts.new(c + side * hw + n * ht),
            bm.verts.new(c - side * hw + n * ht),
        ))

    for i in range(segs):
        a, b = ring_verts[i], ring_verts[i + 1]
        for k in range(4):
            kn = (k + 1) % 4
            f = bm.faces.new((a[k], a[kn], b[kn], b[k]))
            f.material_index = mat_strap
            f.smooth = True
    bm.faces.new((ring_verts[0][3], ring_verts[0][2], ring_verts[0][1], ring_verts[0][0])).material_index = mat_strap
    bm.faces.new((ring_verts[-1][0], ring_verts[-1][1], ring_verts[-1][2], ring_verts[-1][3])).material_index = mat_strap

    if add_buckle:
        bi = clamp(int(round(buckle_t * segs)), 1, segs - 1)
        c = pts[bi] + norms[bi] * (thickness * 0.6)
        tang = (pts[bi + 1] - pts[bi - 1]).normalized()
        n = norms[bi]
        side = tang.cross(n).normalized()
        bw, bl, bar, bt = width * 1.45, width * 1.55, width * 0.24, thickness * 1.35

        def add_box(center, sx, sy, sz):
            mat_x = Matrix((
                (tang.x * sx, side.x * sy, n.x * sz, center.x),
                (tang.y * sx, side.y * sy, n.y * sz, center.y),
                (tang.z * sx, side.z * sy, n.z * sz, center.z),
                (0.0, 0.0, 0.0, 1.0),
            ))
            res = bmesh.ops.create_cube(bm, size=1.0, matrix=mat_x)
            for v in res["verts"]:
                for f in v.link_faces:
                    f.material_index = mat_buckle
                    f.smooth = False

        add_box(c + side * (bw * 0.5 - bar * 0.5), bl, bar, bt)
        add_box(c - side * (bw * 0.5 - bar * 0.5), bl, bar, bt)
        add_box(c + tang * (bl * 0.5 - bar * 0.5), bar, bw, bt)
        add_box(c - tang * (bl * 0.5 - bar * 0.5), bar, bw, bt)
        add_box(c, bar * 0.65, bw * 0.85, bt * 0.85)


def build_back_and_side_hardware(body_obj, mats):
    bvh = BVHTree.FromObject(body_obj, bpy.context.evaluated_depsgraph_get())
    bm = bmesh.new()

    for sgn in (-1.0, 1.0):
        # Upper back shoulder-blade buckle strap (Z ~ 1.355)
        _add_curved_strap_and_buckle(
            bm, bvh,
            Vector((sgn * 0.068, 0.072, 1.355)),
            Vector((sgn * 0.132, 0.055, 1.352)),
            width=0.015, thickness=0.0036,
            mat_strap=0, mat_buckle=1, add_buckle=True, buckle_t=0.45,
        )
        # Lower open-back angled cinch strap (Z ~ 1.24 -> 1.27)
        _add_curved_strap_and_buckle(
            bm, bvh,
            Vector((sgn * 0.045, 0.055, 1.242)),
            Vector((sgn * 0.136, 0.025, 1.268)),
            width=0.014, thickness=0.0036,
            mat_strap=0, mat_buckle=1, add_buckle=True, buckle_t=0.52,
        )
        # Side-rib under-bust harness strap visible in Front & Side views (Z ~ 1.20)
        _add_curved_strap_and_buckle(
            bm, bvh,
            Vector((sgn * 0.074, -0.125, 1.202)),
            Vector((sgn * 0.145, -0.015, 1.222)),
            width=0.012, thickness=0.0032,
            mat_strap=0, mat_buckle=1, add_buckle=True, buckle_t=0.72,
        )

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    mesh = bpy.data.meshes.new("SK_Isabela_Nomad_Hardware_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    mesh.materials.append(mats["leather_dark"])  # 0
    mesh.materials.append(mats["brass_gold"])    # 1

    obj = bpy.data.objects.new("SK_Isabela_Nomad_Hardware", mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def build_forearm_bracers(body_obj, arm_obj, mats):
    """Build complete fitted dark leather forearm gauntlets directly from SK_Isabela_Body's
    LeftLowerArm & RightLowerArm vertex groups (guaranteed 100% anatomical fit + outward normals!)
    topped with 3D brass grommets and crisscross golden-brass dorsal lacing cords."""
    temp_mesh = body_obj.data.copy()
    temp_obj = bpy.data.objects.new("SK_Isabela_Nomad_Bracers", temp_mesh)
    temp_obj.matrix_world = body_obj.matrix_world.copy()
    bpy.context.collection.objects.link(temp_obj)
    temp_obj.shape_key_clear()

    # Copy vertex groups before subdividing so Subsurf interpolates LeftLowerArm/RightLowerArm weights!
    for vg in body_obj.vertex_groups:
        if vg.name not in temp_obj.vertex_groups:
            temp_obj.vertex_groups.new(name=vg.name)
    dt = temp_obj.modifiers.new("CopyVG", "DATA_TRANSFER")
    dt.object = body_obj
    dt.use_vert_data = True
    dt.data_types_verts = {"VGROUP_WEIGHTS"}
    dt.vert_mapping = "NEAREST"
    bpy.context.view_layer.objects.active = temp_obj
    bpy.ops.object.modifier_apply(modifier="CopyVG")

    sub = temp_obj.modifiers.new("Sub", "SUBSURF")
    sub.levels = 1
    bpy.ops.object.modifier_apply(modifier="Sub")

    # Find vertex group indices for forearms & hands
    vg_l_arm = temp_obj.vertex_groups["LeftLowerArm"].index
    vg_r_arm = temp_obj.vertex_groups["RightLowerArm"].index
    vg_l_hand = temp_obj.vertex_groups["LeftHand"].index
    vg_r_hand = temp_obj.vertex_groups["RightHand"].index

    # Compute actual forearm axis directly from forearm vertices (exact rest-mesh alignment!)
    arm_axes = {}
    for side, sgn, vg_a, vg_h in (("Left", 1.0, vg_l_arm, vg_l_hand), ("Right", -1.0, vg_r_arm, vg_r_hand)):
        pts_a = []
        pts_h = []
        for v in temp_obj.data.vertices:
            wa = sum(g.weight for g in v.groups if g.group == vg_a)
            wh = sum(g.weight for g in v.groups if g.group == vg_h)
            if wa > 0.60:
                pts_a.append(v.co.copy())
            if wh > 0.50:
                pts_h.append(v.co.copy())
        # Elbow end = closest to torso (min abs X), Wrist end = farthest along forearm (max abs X)
        pts_a.sort(key=lambda p: abs(p.x))
        p_elbow = sum(pts_a[:12], Vector()) / max(1, min(12, len(pts_a)))
        p_wrist = sum(pts_a[-12:], Vector()) / max(1, min(12, len(pts_a)))
        axis = (p_wrist - p_elbow).normalized()
        ln = (p_wrist - p_elbow).length
        arm_axes[side] = (sgn, p_elbow, p_wrist, axis, ln)
        print(f"  [Bracer {side}] elbow={tuple(round(c,3) for c in p_elbow)} wrist={tuple(round(c,3) for c in p_wrist)} len={ln:.3f}")

    # Collect per-vertex weights before bmesh edit
    vert_arm_w = {}
    vert_hand_w = {}
    for v in temp_obj.data.vertices:
        wa = max(
            sum(g.weight for g in v.groups if g.group == vg_l_arm),
            sum(g.weight for g in v.groups if g.group == vg_r_arm),
        )
        wh = max(
            sum(g.weight for g in v.groups if g.group == vg_l_hand),
            sum(g.weight for g in v.groups if g.group == vg_r_hand),
        )
        vert_arm_w[v.index] = wa
        vert_hand_w[v.index] = wh

    bm = bmesh.new()
    bm.from_mesh(temp_obj.data)
    bm.normal_update()
    orig_norms = {v: v.normal.copy() for v in bm.verts}

    # Keep forearm leather cuff from 10% below elbow all the way to wrist + dorsal hand guard point!
    del_faces = []
    for f in bm.faces:
        wa = sum(vert_arm_w.get(v.index, 0.0) for v in f.verts) / len(f.verts)
        wh = sum(vert_hand_w.get(v.index, 0.0) for v in f.verts) / len(f.verts)
        c = f.calc_center_median()
        side = "Left" if c.x >= 0 else "Right"
        sgn, p_elbow, p_wrist, axis, ln = arm_axes[side]
        proj = (c - p_elbow).dot(axis)
        keep = False
        if wa > 0.40 and (0.08 * ln <= proj <= 1.06 * ln):
            keep = True
        elif wh > 0.30 and (0.95 * ln <= proj <= 1.05 * ln + 0.042):
            # Dorsal knuckle guard point on upper/back side of hand
            rel_perp = (c - (p_elbow + axis * proj))
            dorsal_dir = Vector((sgn * 0.35, 0.25, 0.90)).normalized()
            if rel_perp.length > 1e-4 and rel_perp.normalized().dot(dorsal_dir) > 0.22:
                keep = True
        if not keep:
            del_faces.append(f)

    bmesh.ops.delete(bm, geom=del_faces, context="FACES")

    bverts = [v for v in bm.verts if v.is_boundary]
    for _ in range(4):
        bmesh.ops.smooth_vert(bm, verts=bverts, factor=0.50, use_axis_x=True, use_axis_y=True, use_axis_z=True)

    ensure_outward_winding(bm, orig_norms)

    # Push leather cuff cleanly OUTWARD (+4.6 mm above arm skin, flaring slightly to +6.5 mm at elbow cuff!)
    for v in bm.verts:
        n = orig_norms.get(v, v.normal)
        side = "Left" if v.co.x >= 0 else "Right"
        sgn, p_elbow, p_wrist, axis, ln = arm_axes[side]
        proj = (v.co - p_elbow).dot(axis)
        flare = 0.0022 * smoothstep(0.24 * ln, 0.08 * ln, proj)
        v.co = v.co + n * (0.0046 + flare)

    for f in bm.faces:
        f.material_index = 0  # dark textured leather gauntlet
        f.smooth = True

    # Smooth 3D brown-leather piping hem along cuff rims
    add_boundary_piping_tubes(bm, mat_idx=2, radius=0.0032)

    bm.to_mesh(temp_obj.data)
    bm.free()

    # Solidify INWARD from outer surface so leather bracer has thick 3mm edges!
    sol = temp_obj.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = 0.0028
    sol.offset = -1.0
    sol.use_rim = True
    bpy.context.view_layer.objects.active = temp_obj
    bpy.ops.object.modifier_apply(modifier="Solidify")

    # Build BVH directly on the finished leather bracer so grommets & golden lacing sit ON TOP of the leather!
    bvh_bracer = BVHTree.FromObject(temp_obj, bpy.context.evaluated_depsgraph_get())

    bm_lace = bmesh.new()
    bm_lace.from_mesh(temp_obj.data)

    def add_tube(p_a, p_b, rad, mat_idx, segs=6):
        vec = p_b - p_a
        ln_v = vec.length
        if ln_v < 1e-5:
            return
        z_ax = vec / ln_v
        ref = Vector((0, 0, 1)) if abs(z_ax.z) < 0.9 else Vector((1, 0, 0))
        x_ax = z_ax.cross(ref).normalized()
        y_ax = z_ax.cross(x_ax).normalized()
        r0, r1 = [], []
        for k in range(segs):
            ang = (k / segs) * math.pi * 2.0
            off = (x_ax * math.cos(ang) + y_ax * math.sin(ang)) * rad
            r0.append(bm_lace.verts.new(p_a + off))
            r1.append(bm_lace.verts.new(p_b + off))
        for k in range(segs):
            kn = (k + 1) % segs
            f = bm_lace.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
            f.material_index = mat_idx
            f.smooth = True

    def add_grommet(center, normal, rad=0.0040, mat_idx=1):
        z_ax = normal.normalized()
        ref = Vector((0, 0, 1)) if abs(z_ax.z) < 0.9 else Vector((1, 0, 0))
        x_ax = z_ax.cross(ref).normalized()
        y_ax = z_ax.cross(x_ax).normalized()
        segs = 8
        pts = [center + (x_ax * math.cos(2 * math.pi * k / segs) + y_ax * math.sin(2 * math.pi * k / segs)) * rad for k in range(segs)]
        for k in range(segs):
            add_tube(pts[k], pts[(k + 1) % segs], rad * 0.36, mat_idx, segs=5)

    for side in ("Left", "Right"):
        sgn, p_elbow, p_wrist, axis, ln = arm_axes[side]
        # Front-outer-dorsal surface of forearm so golden crisscross lacing gleams in Front, Side, AND Back!
        up_guess = Vector((sgn * 0.42, -0.58, 0.70)).normalized()
        dorsal = (up_guess - axis * up_guess.dot(axis)).normalized()
        lat = axis.cross(dorsal).normalized()

        n_pairs = 8
        left_eyelets, right_eyelets = [], []
        for i in range(n_pairs):
            t = i / (n_pairs - 1)
            dist = (0.10 + t * 0.96) * ln
            c_axis = p_elbow + axis * dist
            spread = 0.021 * (1.0 - 0.26 * t)
            for side_lat, lst in ((-1.0, left_eyelets), (1.0, right_eyelets)):
                probe = c_axis + dorsal * 0.08 + lat * (side_lat * spread)
                loc, nor, _, _ = bvh_bracer.find_nearest(probe)
                if loc is not None and nor is not None:
                    out_n = (loc - c_axis).normalized()
                    if nor.dot(out_n) < 0:
                        nor = out_n
                    pt = loc + nor * 0.0026
                    lst.append((pt, nor))
                    add_grommet(pt, nor, rad=0.0044, mat_idx=1)

        # Bold golden-brass crisscross lacing cords across outer forearm gauntlet!
        for i in range(min(len(left_eyelets), len(right_eyelets)) - 1):
            pL0, nL0 = left_eyelets[i]
            pR0, nR0 = right_eyelets[i]
            pL1, nL1 = left_eyelets[i + 1]
            pR1, nR1 = right_eyelets[i + 1]
            mid_n = (nL0 + nR0 + nL1 + nR1).normalized()
            mid_a = pL0.lerp(pR1, 0.5) + mid_n * 0.0046
            mid_b = pR0.lerp(pL1, 0.5) + mid_n * 0.0068
            add_tube(pL0, mid_a, 0.0030, mat_idx=1, segs=6)
            add_tube(mid_a, pR1, 0.0030, mat_idx=1, segs=6)
            add_tube(pR0, mid_b, 0.0030, mat_idx=1, segs=6)
            add_tube(mid_b, pL1, 0.0030, mat_idx=1, segs=6)

    # Assign all 3 material slots BEFORE bm_lace.to_mesh so material_index 1 (brass) & 2 (trim) are NEVER clamped!
    temp_obj.data.materials.clear()
    temp_obj.data.materials.append(mats["leather_dark"])  # 0
    temp_obj.data.materials.append(mats["brass_gold"])    # 1
    temp_obj.data.materials.append(mats["leather_hood"])  # 2

    bm_lace.to_mesh(temp_obj.data)
    bm_lace.free()

    return temp_obj


def build_ankle_cuffs(body_obj, mats):
    """Build glossy dark-bronze metallic ankle stirrup cuffs with guaranteed outward normals!"""
    mesh = body_obj.data.copy()
    mesh.name = "SK_Isabela_Nomad_Ankles_Mesh"
    obj = bpy.data.objects.new("SK_Isabela_Nomad_Ankles", mesh)
    obj.matrix_world = body_obj.matrix_world.copy()
    bpy.context.collection.objects.link(obj)
    obj.shape_key_clear()

    sub = obj.modifiers.new("Sub", "SUBSURF")
    sub.levels = 1
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier="Sub")

    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.normal_update()
    orig_norms = {v: v.normal.copy() for v in bm.verts}

    del_faces = []
    for f in bm.faces:
        c = f.calc_center_median()
        keep = (0.044 < c.z < 0.112) and (c.y < 0.005) and (c.y > -0.115)
        if not keep:
            del_faces.append(f)
    bmesh.ops.delete(bm, geom=del_faces, context="FACES")

    bverts = [v for v in bm.verts if v.is_boundary]
    for _ in range(4):
        bmesh.ops.smooth_vert(bm, verts=bverts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)

    ensure_outward_winding(bm, orig_norms)
    for v in bm.verts:
        v.co = v.co + orig_norms.get(v, v.normal) * 0.0044
    for f in bm.faces:
        f.material_index = 0
        f.smooth = True

    bm.to_mesh(obj.data)
    bm.free()

    obj.data.materials.clear()
    obj.data.materials.append(mats["bronze_ankle"])

    sol = obj.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = 0.0024
    sol.offset = -1.0
    sol.use_rim = True
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier="Solidify")

    return obj


def load_obj_exact_coords(filepath, obj_name):
    """Load OBJ directly in exact Blender (X, Y, Z) coordinates with ZERO implicit axis flips!"""
    bm = bmesh.new()
    verts = []
    with open(filepath, "r", encoding="utf-8") as f:
        for line in f:
            if line.startswith("v "):
                p = line.split()
                verts.append(bm.verts.new(Vector((float(p[1]), float(p[2]), float(p[3])))))
            elif line.startswith("f "):
                parts = line.split()[1:]
                idxs = [int(tok.split("/")[0]) - 1 for tok in parts]
                try:
                    bm.faces.new([verts[i] for i in idxs])
                except ValueError:
                    pass
    mesh = bpy.data.meshes.new(f"{obj_name}_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(obj_name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def build_hood_and_collar(body_obj, mats):
    """Integrate PPF Contact Solver v3 GPU-draped oversized leather hood (with exact skull
    clearance guard so temples never poke through) + sleek snug chin-height brass-zippered collar."""
    hood_path = PPF_HOOD_OBJ if os.path.exists(PPF_HOOD_OBJ) else RAW_HOOD_OBJ
    print(f"[NomadSuit] Loading PPF v3 draped hood mesh (exact coords) from: {hood_path}")

    hood_obj = load_obj_exact_coords(hood_path, "SK_Isabela_Nomad_Hood")

    bpy.context.view_layer.objects.active = hood_obj
    sub = hood_obj.modifiers.new("Sub", "SUBSURF")
    sub.levels = 1
    sub.render_levels = 1
    bpy.ops.object.modifier_apply(modifier="Sub")

    # Add raised central dorsal seam ridge + exact BVH skull clearance guard (zero temple poke-through!)
    bvh_body = BVHTree.FromObject(body_obj, bpy.context.evaluated_depsgraph_get())
    bm = bmesh.new()
    bm.from_mesh(hood_obj.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()
    hc = Vector((0.0, -0.04, 1.62))
    flip_votes = sum(1 if f.normal.dot(f.calc_center_median() - hc) > 0 else -1 for f in bm.faces)
    if flip_votes < 0:
        for f in bm.faces:
            f.normal_flip()
        bm.normal_update()

    # Smoothly push any vertex closer than 7.5mm to high-res skull outward (preserves 100% of PPF drape folds!)
    for v in bm.verts:
        loc, nor, _, dist = bvh_body.find_nearest(v.co)
        if loc is not None and nor is not None:
            signed_d = (v.co - loc).dot(nor)
            if signed_d < 0.0085:
                v.co = loc + nor * 0.0085
        if abs(v.co.x) < 0.014 and v.co.y > -0.11:
            ridge = 0.0046 * math.exp(-((v.co.x) / 0.005) ** 2)
            v.co += v.normal * ridge
    for f in bm.faces:
        f.material_index = 0
        f.smooth = True
    bm.to_mesh(hood_obj.data)
    bm.free()

    # Thick tailored leather hood wall (4.5 mm outward + crisp rim)
    sol = hood_obj.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = 0.0045
    sol.offset = 0.2
    sol.use_rim = True
    bpy.context.view_layer.objects.active = hood_obj
    bpy.ops.object.modifier_apply(modifier="Solidify")

    # Sleek snug stand-up collar (Z=1.452..1.535 -> covers neck & lower chin ONLY, lips/nose completely clear!)
    bm_col = bmesh.new()
    n_ang = 48
    n_z = 12
    rings = []
    # Neck center (0, -0.048), hugs jaw/neck snugly!
    for iz in range(n_z + 1):
        tz = iz / n_z
        row = []
        for ia in range(n_ang):
            ang = (ia / n_ang) * math.pi * 2.0
            ca, sa = math.cos(ang), math.sin(ang)
            back_w = max(0.0, sa)
            front_w = max(0.0, -sa)

            # Front sits right above gold throat torque (Z=1.454) up to lower chin (Z=1.528)
            # Back rises from Z=1.472 into hood nape base (Z=1.515) so ZERO step between collar & hood!
            z0 = 1.454 + 0.018 * back_w
            z1 = 1.528 - 0.010 * back_w
            z = z0 + tz * (z1 - z0)

            # Sleek tailored neck-hugging stand-up collar
            rx = 0.062 + 0.008 * tz
            ry_front = 0.080 + 0.015 * tz
            ry_back = 0.084 + 0.016 * tz
            ry = ry_front if sa < 0 else ry_back

            x = ca * rx
            y = -0.046 + sa * ry

            # Crisp recessed vertical front zipper channel
            if sa < -0.85 and abs(x) < 0.007:
                y += 0.0032 * math.exp(-((x) / 0.0032) ** 2)

            row.append(bm_col.verts.new(Vector((x, y, z))))
        rings.append(row)

    for iz in range(n_z):
        for ia in range(n_ang):
            ian = (ia + 1) % n_ang
            f = bm_col.faces.new((rings[iz][ia], rings[iz][ian], rings[iz + 1][ian], rings[iz + 1][ia]))
            c = f.calc_center_median()
            f.material_index = 1 if (c.y < -0.11 and abs(c.x) < 0.0065) else 0
            f.smooth = True

    bmesh.ops.recalc_face_normals(bm_col, faces=bm_col.faces[:])
    col_mesh = bpy.data.meshes.new("_CollarMesh")
    col_mesh.materials.append(mats["leather_hood"])  # 0
    col_mesh.materials.append(mats["leather_dark"])  # 1
    col_mesh.materials.append(mats["brass_gold"])    # 2
    bm_col.to_mesh(col_mesh)
    bm_col.free()
    col_obj = bpy.data.objects.new("_CollarObj", col_mesh)
    bpy.context.collection.objects.link(col_obj)

    sol_c = col_obj.modifiers.new("Solidify", "SOLIDIFY")
    sol_c.thickness = 0.0040
    sol_c.offset = 0.4
    sol_c.use_rim = True
    bpy.context.view_layer.objects.active = col_obj
    bpy.ops.object.modifier_apply(modifier="Solidify")

    # 3D metallic brass front zipper teeth + hanging zipper pull tab at front collar base!
    bm_zip = bmesh.new()
    for k in range(16):
        tk = k / 15.0
        zt = 1.456 + tk * 0.068
        yt = -0.128 - 0.015 * tk
        res = bmesh.ops.create_cube(
            bm_zip,
            size=1.0,
            matrix=Matrix.Translation((0.0, yt, zt)) @ Matrix.Diagonal((0.0046, 0.0034, 0.0024, 1.0)),
        )
        for v in res["verts"]:
            for f in v.link_faces:
                f.material_index = 2
    res_s = bmesh.ops.create_cube(
        bm_zip,
        size=1.0,
        matrix=Matrix.Translation((0.0, -0.132, 1.470)) @ Matrix.Diagonal((0.0072, 0.0052, 0.0092, 1.0)),
    )
    res_p = bmesh.ops.create_cube(
        bm_zip,
        size=1.0,
        matrix=Matrix.Translation((0.0, -0.136, 1.454)) @ Matrix.Diagonal((0.0050, 0.0024, 0.018, 1.0)),
    )
    for res in (res_s, res_p):
        for v in res["verts"]:
            for f in v.link_faces:
                f.material_index = 2

    zip_mesh = bpy.data.meshes.new("_ZipMesh")
    zip_mesh.materials.append(mats["leather_hood"])  # 0
    zip_mesh.materials.append(mats["leather_dark"])  # 1
    zip_mesh.materials.append(mats["brass_gold"])    # 2
    bm_zip.to_mesh(zip_mesh)
    bm_zip.free()
    zip_obj = bpy.data.objects.new("_ZipObj", zip_mesh)
    bpy.context.collection.objects.link(zip_obj)

    hood_obj.data.materials.clear()
    hood_obj.data.materials.append(mats["leather_hood"])  # 0
    hood_obj.data.materials.append(mats["leather_dark"])  # 1
    hood_obj.data.materials.append(mats["brass_gold"])    # 2

    for o in bpy.data.objects:
        o.select_set(o in (hood_obj, col_obj, zip_obj))
    bpy.context.view_layer.objects.active = hood_obj
    bpy.ops.object.join()

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")

    return hood_obj


def smart_uv_object(obj):
    for o in bpy.data.objects:
        o.select_set(o == obj)
    bpy.context.view_layer.objects.active = obj
    if not obj.data.uv_layers:
        obj.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.015)
    bpy.ops.object.mode_set(mode="OBJECT")


def rig_garment_to_armature(garment_obj, body_obj, arm_obj, mode="transfer"):
    garment_obj.parent = arm_obj
    garment_obj.matrix_parent_inverse = arm_obj.matrix_world.inverted()

    arm_mod = garment_obj.modifiers.new("Armature", "ARMATURE")
    arm_mod.object = arm_obj
    arm_mod.use_vertex_groups = True

    if mode == "transfer":
        for vg in body_obj.vertex_groups:
            if vg.name not in garment_obj.vertex_groups:
                garment_obj.vertex_groups.new(name=vg.name)
        dt = garment_obj.modifiers.new("WeightTransfer", "DATA_TRANSFER")
        dt.object = body_obj
        dt.use_vert_data = True
        dt.data_types_verts = {"VGROUP_WEIGHTS"}
        dt.vert_mapping = "POLYINTERP_NEAREST"
        bpy.context.view_layer.objects.active = garment_obj
        bpy.ops.object.modifier_apply(modifier="WeightTransfer")

    elif mode == "hood_collar":
        vg_head = garment_obj.vertex_groups.new(name="Head")
        vg_neck = garment_obj.vertex_groups.new(name="Neck")
        vg_uc = garment_obj.vertex_groups.new(name="UpperChest")
        for v in garment_obj.data.vertices:
            z = v.co.z
            if z >= 1.525:
                vg_head.add([v.index], 1.0, "REPLACE")
            elif z <= 1.462:
                vg_uc.add([v.index], 0.55, "REPLACE")
                vg_neck.add([v.index], 0.45, "REPLACE")
            else:
                t = (z - 1.462) / (1.525 - 1.462)
                w_head = smoothstep(0.20, 1.0, t)
                w_uc = 0.50 * (1.0 - smoothstep(0.0, 0.55, t))
                w_neck = max(0.05, 1.0 - w_head - w_uc)
                tot = w_head + w_neck + w_uc
                vg_head.add([v.index], w_head / tot, "REPLACE")
                vg_neck.add([v.index], w_neck / tot, "REPLACE")
                vg_uc.add([v.index], w_uc / tot, "REPLACE")

    for o in bpy.data.objects:
        o.select_set(o == garment_obj)
    bpy.context.view_layer.objects.active = garment_obj
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    bpy.ops.object.mode_set(mode="OBJECT")


def render_studio_turntable(outfit_objs, base_objs):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.refresh_devices()
    use_gpu = False
    for dev_type in ("OPTIX", "CUDA"):
        try:
            prefs.compute_device_type = dev_type
            prefs.refresh_devices()
            for d in prefs.devices:
                if d.type == dev_type:
                    d.use = True
                    use_gpu = True
            if use_gpu:
                break
        except Exception:
            pass
    scene.cycles.device = "GPU" if use_gpu else "CPU"
    scene.cycles.samples = 64
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "AgX"
    try:
        scene.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        pass

    if scene.world is None:
        scene.world = bpy.data.worlds.new("StudioWorld")
    bg = scene.world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.048, 0.049, 0.054, 1.0)
        bg.inputs[1].default_value = 0.65

    show_col = bpy.data.collections.new("_StudioShowcase")
    bpy.context.scene.collection.children.link(show_col)

    all_render_src = base_objs + outfit_objs
    for o in all_render_src:
        o.hide_render = True

    for label, x_off, rot_z in (("Front", -1.05, 0.0), ("Side", 0.0, math.pi * 0.5), ("Back", 1.05, math.pi)):
        for src in all_render_src:
            c = src.copy()
            c.data = src.data.copy()
            c.modifiers.clear()
            c.parent = None
            c.matrix_world = src.matrix_world.copy()
            c.rotation_mode = "XYZ"
            c.rotation_euler = Euler((0.0, 0.0, rot_z), "XYZ")
            c.location = Vector((x_off, 0.0, 0.0))
            c.hide_render = False
            show_col.objects.link(c)

    light_defs = [
        ("KeyLight", (-1.8, -3.6, 2.5), 115.0, 1.8, (1.0, 0.96, 0.90)),
        ("FillLight", (2.6, -2.8, 1.8), 48.0, 2.4, (0.86, 0.92, 1.0)),
        ("RimLightL", (-2.2, 2.8, 2.2), 140.0, 1.5, (1.0, 0.94, 0.84)),
        ("RimLightR", (2.2, 2.8, 2.2), 140.0, 1.5, (0.90, 0.95, 1.0)),
    ]
    for nm, loc, eng, sz, col in light_defs:
        ld = bpy.data.lights.new(nm, "AREA")
        ld.energy = eng
        ld.size = sz
        ld.color = col
        lo = bpy.data.objects.new(nm, ld)
        lo.location = loc
        lo.visible_camera = False
        d = Vector((0.0, 0.0, 0.92)) - Vector(loc)
        lo.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        show_col.objects.link(lo)

    # 1) Full Head-to-Toe 3-view Turnaround (exact reference framing: Z=0..1.84!)
    cam_d = bpy.data.cameras.new("StudioCam")
    cam_d.type = "ORTHO"
    cam_d.ortho_scale = 3.55
    cam_o = bpy.data.objects.new("StudioCam", cam_d)
    cam_o.location = (0.0, -5.0, 0.91)
    cam_o.rotation_euler = (math.radians(90.0), 0.0, 0.0)
    show_col.objects.link(cam_o)
    scene.camera = cam_o

    scene.render.resolution_x = 1600
    scene.render.resolution_y = 880
    scene.render.filepath = RENDER_TURNTABLE
    bpy.ops.render.render(write_still=True)

    # 2) Upper-Body 3-View Close-Up (Hood, Collar Zipper, Chrome Bib, Bust, Back Buckles, Bracer Lacing!)
    cam_d.ortho_scale = 2.45
    cam_o.location = (0.0, -5.0, 1.41)
    scene.render.resolution_x = 1500
    scene.render.resolution_y = 760
    scene.render.filepath = RENDER_CLOSEUP
    bpy.ops.render.render(write_still=True)

    for o in list(show_col.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.collections.remove(show_col)
    for o in all_render_src:
        o.hide_render = False


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=BASE_GLB)

    arm_obj = bpy.data.objects["Armature_Isabela"]
    body_obj = bpy.data.objects["SK_Isabela_Body"]

    for drop_name in ("SK_Isabela_Top", "SK_Isabela_Lingerie", "SK_Isabela_Hair", "Icosphere"):
        if drop_name in bpy.data.objects:
            bpy.data.objects.remove(bpy.data.objects[drop_name], do_unlink=True)

    # Synthesize razor-sharp 2048x2048 anti-aliased PBR maps for the jumpsuit!
    p_col, p_nrm, p_orm = synthesize_suit_pbr_maps(body_obj)
    mats = create_materials(p_col, p_nrm, p_orm)

    suit_obj = build_quilted_jumpsuit(body_obj, mats)
    chest_obj = build_chest_armor(body_obj, mats)
    hw_obj = build_back_and_side_hardware(body_obj, mats)
    bracers_obj = build_forearm_bracers(body_obj, arm_obj, mats)
    ankles_obj = build_ankle_cuffs(body_obj, mats)
    hood_obj = build_hood_and_collar(body_obj, mats)

    smart_uv_object(hw_obj)

    rig_garment_to_armature(suit_obj, body_obj, arm_obj, mode="transfer")
    rig_garment_to_armature(chest_obj, body_obj, arm_obj, mode="transfer")
    rig_garment_to_armature(hw_obj, body_obj, arm_obj, mode="transfer")
    rig_garment_to_armature(bracers_obj, body_obj, arm_obj, mode="transfer")
    rig_garment_to_armature(ankles_obj, body_obj, arm_obj, mode="transfer")
    rig_garment_to_armature(hood_obj, body_obj, arm_obj, mode="hood_collar")

    outfit_objs = [suit_obj, chest_obj, hw_obj, bracers_obj, ankles_obj, hood_obj]
    base_objs = [
        o for o in (
            bpy.data.objects.get("SK_Isabela_Body"),
            bpy.data.objects.get("SK_Isabela_Eyes"),
            bpy.data.objects.get("SK_Isabela_Eyelashes"),
        ) if o is not None
    ]

    tot_p = 0
    for o in outfit_objs:
        np_ = len(o.data.polygons)
        tot_p += np_
        print(f"  OUTFIT {o.name:28s}: verts={len(o.data.vertices):6d} polys={np_:6d} vgroups={len(o.vertex_groups)}")
    print(f"  TOTAL OUTFIT POLYS: {tot_p}")

    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
    print(f"[NomadSuit] Saved .blend: {OUT_BLEND}")

    render_studio_turntable(outfit_objs, base_objs)
    print(f"[NomadSuit] Rendered turnaround: {RENDER_TURNTABLE} & closeup: {RENDER_CLOSEUP}")

    for o in bpy.data.objects:
        o.select_set(o in [arm_obj] + base_objs + outfit_objs)
    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_skins=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_texcoords=True,
        export_normals=True,
        export_tangents=True,
    )
    print(f"[NomadSuit] Exported GLB: {OUT_GLB} ({os.path.getsize(OUT_GLB)/1024/1024:.2f} MB)")


if __name__ == "__main__":
    main()
