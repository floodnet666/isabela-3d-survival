import os
import math
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix

FBX_PATH = r"C:\Users\thiag\Downloads\Assets-to-games\robot\full robot body A pose.fbx"
TEX_DIR = r"C:\Users\thiag\Downloads\Assets-to-games\robot\textures"
OUT_GLB = r"D:\Godot\isabela_scene_test\assets\SK_Robot_Tall\SK_Robot_Tall.glb"
TEX_CACHE = r"D:\Godot\isabela_scene_test\blend_sources\robot_tall_tex_cache"


def is_under(obj, name):
    cur = obj
    while cur:
        if cur.name == name:
            return True
        cur = cur.parent
    return False


def load_resized_image(filename, max_size=512, colorspace="sRGB"):
    os.makedirs(TEX_CACHE, exist_ok=True)
    stem = os.path.splitext(filename)[0].replace(" ", "_")
    cached_path = os.path.join(TEX_CACHE, f"{stem}_{max_size}.png")
    if os.path.exists(cached_path):
        img = bpy.data.images.load(cached_path, check_existing=True)
        img.colorspace_settings.name = colorspace
        return img

    src_path = os.path.join(TEX_DIR, filename)
    img = bpy.data.images.load(src_path, check_existing=False)
    w, h = img.size[0], img.size[1]
    if max(w, h) > max_size:
        scale = max_size / float(max(w, h))
        img.scale(max(16, int(round(w * scale))), max(16, int(round(h * scale))))
    img.filepath_raw = cached_path
    img.file_format = 'PNG'
    img.save()
    bpy.data.images.remove(img)
    out = bpy.data.images.load(cached_path, check_existing=True)
    out.colorspace_settings.name = colorspace
    return out


def height_to_normal_image(filename, max_size=512, strength=2.2):
    os.makedirs(TEX_CACHE, exist_ok=True)
    stem = os.path.splitext(filename)[0].replace(" ", "_")
    cached_path = os.path.join(TEX_CACHE, f"{stem}_normal_{max_size}.png")
    if os.path.exists(cached_path):
        img = bpy.data.images.load(cached_path, check_existing=True)
        img.colorspace_settings.name = "Non-Color"
        return img

    src_img = load_resized_image(filename, max_size=max_size, colorspace="Non-Color")
    w, h = src_img.size[0], src_img.size[1]
    arr = np.array(src_img.pixels[:], dtype=np.float32).reshape((h, w, 4))
    gray = 0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]

    dx = (np.roll(gray, -1, axis=1) - np.roll(gray, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(gray, -1, axis=0) - np.roll(gray, 1, axis=0)) * 0.5 * strength
    nx = -dx
    ny = -dy
    nz = np.ones_like(gray)
    norm = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-8
    nx /= norm
    ny /= norm
    nz /= norm

    out_arr = np.zeros((h, w, 4), dtype=np.float32)
    out_arr[:, :, 0] = nx * 0.5 + 0.5
    out_arr[:, :, 1] = ny * 0.5 + 0.5
    out_arr[:, :, 2] = nz * 0.5 + 0.5
    out_arr[:, :, 3] = 1.0

    n_img = bpy.data.images.new(f"{stem}_normal", width=w, height=h, alpha=False)
    n_img.pixels.foreach_set(out_arr.ravel())
    n_img.filepath_raw = cached_path
    n_img.file_format = 'PNG'
    n_img.save()
    bpy.data.images.remove(n_img)
    out = bpy.data.images.load(cached_path, check_existing=True)
    out.colorspace_settings.name = "Non-Color"
    return out


def make_pbr_mat(name, base_color=(0.5, 0.5, 0.5, 1.0), metallic=0.0, roughness=0.5,
                 albedo_img=None, rough_img=None, normal_img=None,
                 emission_color=None, emission_strength=0.0, double_sided=False,
                 tint_mix=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    mat.use_backface_culling = not double_sided
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    bsdf.inputs["Base Color"].default_value = base_color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness

    if albedo_img is not None:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = albedo_img
        if tint_mix > 0.0:
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = 'RGBA'
            mix.blend_type = 'MULTIPLY'
            mix.inputs["Factor"].default_value = tint_mix
            mix.inputs["B"].default_value = base_color
            nt.links.new(tex.outputs["Color"], mix.inputs["A"])
            nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
        else:
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

    if rough_img is not None:
        rtex = nt.nodes.new("ShaderNodeTexImage")
        rtex.image = rough_img
        nt.links.new(rtex.outputs["Color"], bsdf.inputs["Roughness"])

    if normal_img is not None:
        ntex = nt.nodes.new("ShaderNodeTexImage")
        ntex.image = normal_img
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = 0.85
        nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    if emission_color is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = emission_color
        bsdf.inputs["Emission Strength"].default_value = emission_strength

    return mat


def build_materials():
    iron_col = load_resized_image("Brushed_iron_02_2K_Base_Color.png", 512, "sRGB")
    iron_rgh = load_resized_image("Brushed_iron_02_2K_Roughness.png", 512, "Non-Color")
    iron_nrm = height_to_normal_image("Brushed_iron_02_2K_Height.png", 512, 1.8)

    weave_col = load_resized_image("Metal_weave_01_2K_Base_Color.png", 512, "sRGB")
    weave_rgh = load_resized_image("Metal_weave_01_2K_Roughness.png", 512, "Non-Color")
    weave_nrm = height_to_normal_image("Metal_weave_01_2K_Height.png", 512, 2.2)

    strip_col = load_resized_image("Striped_metal_wall_01_2K_Base_Color.png", 512, "sRGB")
    strip_rgh = load_resized_image("Striped_metal_wall_01_2K_Roughness.png", 512, "Non-Color")
    strip_nrm = height_to_normal_image("Striped_metal_wall_01_2K_Height.png", 512, 2.0)

    carbon_col = load_resized_image("56488.jpg", 512, "sRGB")
    carbon_nrm = height_to_normal_image("56488 bump.jpg", 512, 2.2)

    caut1_col = load_resized_image("cautoin 1.jpg", 512, "sRGB")
    caut1_nrm = height_to_normal_image("cautoin 1bump.jpg", 512, 1.6)

    caut2_col = load_resized_image("cautoin 2.jpg", 512, "sRGB")
    caut2_nrm = height_to_normal_image("cautoin 2 bump.jpg", 512, 1.6)

    logo_col = load_resized_image("logo new.jpg", 512, "sRGB")
    logo_nrm = height_to_normal_image("logo new bump.jpg", 512, 1.6)

    cloth_nrm = height_to_normal_image("сетка.jpg", 512, 0.9)

    return {
        "steel": make_pbr_mat("Mat_Steel_Brushed", (0.50, 0.54, 0.59, 1.0), 0.86, 0.36,
                              albedo_img=iron_col, rough_img=iron_rgh, normal_img=iron_nrm, tint_mix=0.88),
        "light_steel": make_pbr_mat("Mat_Light_Steel", (0.76, 0.80, 0.84, 1.0), 0.88, 0.30,
                                    albedo_img=iron_col, rough_img=iron_rgh, normal_img=iron_nrm, tint_mix=0.55),
        "matte": make_pbr_mat("Mat_Matte_Armor", (0.085, 0.095, 0.115, 1.0), 0.28, 0.58),
        "carbon": make_pbr_mat("Mat_Carbon_Fiber", (0.85, 0.85, 0.88, 1.0), 0.22, 0.36,
                               albedo_img=carbon_col, normal_img=carbon_nrm, tint_mix=0.25),
        "weave": make_pbr_mat("Mat_Metal_Weave", (0.28, 0.31, 0.35, 1.0), 0.68, 0.44,
                              albedo_img=weave_col, rough_img=weave_rgh, normal_img=weave_nrm, tint_mix=0.78),
        "striped": make_pbr_mat("Mat_Striped_Metal", (0.65, 0.68, 0.72, 1.0), 0.75, 0.40,
                                albedo_img=strip_col, rough_img=strip_rgh, normal_img=strip_nrm, tint_mix=0.40),
        "rubber": make_pbr_mat("Mat_Rubber_Dark", (0.055, 0.06, 0.07, 1.0), 0.0, 0.80),
        "red_rubber": make_pbr_mat("Mat_Red_Rubber", (0.52, 0.07, 0.07, 1.0), 0.0, 0.58),
        "cloth": make_pbr_mat("Mat_Tactical_Cloth", (0.055, 0.06, 0.075, 1.0), 0.0, 0.90,
                              normal_img=cloth_nrm, double_sided=True),
        "blue": make_pbr_mat("Mat_Accent_Blue", (0.10, 0.42, 0.90, 1.0), 0.48, 0.32),
        "orange": make_pbr_mat("Mat_Accent_Orange", (0.94, 0.36, 0.05, 1.0), 0.35, 0.35),
        "red": make_pbr_mat("Mat_Accent_Red", (0.78, 0.09, 0.09, 1.0), 0.35, 0.36),
        "glass": make_pbr_mat("Mat_Visor_Glass", (0.03, 0.08, 0.13, 1.0), 0.18, 0.08),
        "caution1": make_pbr_mat("Mat_Caution_Panel", (1.0, 1.0, 1.0, 1.0), 0.25, 0.42,
                                 albedo_img=caut1_col, normal_img=caut1_nrm),
        "caution2": make_pbr_mat("Mat_Caution_Hazard", (1.0, 1.0, 1.0, 1.0), 0.25, 0.40,
                                 albedo_img=caut2_col, normal_img=caut2_nrm),
        "logo": make_pbr_mat("Mat_Logo_Badge", (1.0, 1.0, 1.0, 1.0), 0.22, 0.38,
                             albedo_img=logo_col, normal_img=logo_nrm),
        "emissive": make_pbr_mat("Mat_Energy_Cyan", (0.18, 0.88, 1.0, 1.0), 0.1, 0.18,
                                 emission_color=(0.18, 0.88, 1.0, 1.0), emission_strength=3.6),
    }


def classify_material(obj_name):
    n = obj_name.lower()
    if n in ("eye_2", "wnutri_laser") or n.startswith("wnutri_swet") or n.startswith("wnutri_sweczenie"):
        return "emissive"
    if n == "steklo_golova":
        return "glass"
    if n == "kryshka_1_texture_golova":
        return "caution1"
    if n == "spetial_laser_texture_laser":
        return "caution2"
    if n in ("logo_new_golova", "for_logo_arm"):
        return "logo"
    if n.startswith("tkan_"):
        return "cloth"
    if n.startswith("carbon_"):
        return "carbon"
    if n.startswith("light_steel") or n.startswith("light_metal"):
        return "light_steel"
    if n.startswith("metal_perepletenie") or n.startswith("wneshnie_") or n.startswith("wnutri_trub"):
        return "weave"
    if n.startswith("metal_poloskami") or n.startswith("poloskami_") or n.startswith("wnutri_1"):
        return "striped"
    if n.startswith("red_rezina"):
        return "red_rubber"
    if n.startswith("rezina_"):
        return "rubber"
    if n.startswith("blue_"):
        return "blue"
    if n.startswith("orange_"):
        return "orange"
    if n.startswith("red_"):
        return "red"
    if n.startswith("mate_"):
        return "matte"
    return "steel"


def get_limb_tag(obj):
    if is_under(obj, "golowa") or is_under(obj, "head") or is_under(obj, "glaza"):
        return "head"
    if is_under(obj, "sheja"):
        return "neck"
    if is_under(obj, "body"):
        return "body"
    if is_under(obj, "left_arm"):
        if is_under(obj, "wrist") or is_under(obj, "fingers"):
            return "hand.L"
        if is_under(obj, "predplecie"):
            return "forearm.L"
        return "upper_arm.L"
    if is_under(obj, "right_arm"):
        if is_under(obj, "wrist_2") or is_under(obj, "fingers_2"):
            return "hand.R"
        if is_under(obj, "predplecie_2") or is_under(obj, "houlders"):
            return "forearm.R"
        return "upper_arm.R"
    if is_under(obj, "left_leg"):
        if is_under(obj, "feet"):
            return "foot.L"
        if is_under(obj, "golen"):
            return "shin.L"
        return "thigh.L"
    if is_under(obj, "right_leg"):
        if is_under(obj, "feet_2"):
            return "foot.R"
        if is_under(obj, "golen_2"):
            return "shin.R"
        return "thigh.R"
    return "spine"


def apply_box_uv(obj, scale=2.5):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    uv_layer = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            p = loop.vert.co
            if az >= ax and az >= ay:
                uv = (p.x * scale, p.y * scale)
            elif ax >= ay and ax >= az:
                uv = (p.y * scale, p.z * scale)
            else:
                uv = (p.x * scale, p.z * scale)
            loop[uv_layer].uv = uv
    bm.to_mesh(obj.data)
    obj.data.update()
    bm.free()


def optimize_mesh_obj(obj, mat_key, target_polys):
    cur = len(obj.data.polygons)
    if cur <= target_polys or cur <= 16:
        return

    n = obj.name.lower()
    # Preserve exact UVs and thin rib/piston silhouettes (no voxel remesh on cloth, decals, ribs, upper arms)
    no_voxel = (
        mat_key in ("caution1", "caution2", "logo", "carbon", "cloth", "glass", "emissive")
        or "telo" in n
        or "ruka" in n
    )
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)

    if not no_voxel and cur >= 10000:
        max_dim = max(obj.dimensions.x, obj.dimensions.y, obj.dimensions.z, 0.05)
        if max_dim < 3.0:
            vox = max(0.0040, min(0.0085, max_dim / 72.0))
            rm = obj.modifiers.new(name="Remesh", type='REMESH')
            rm.mode = 'VOXEL'
            rm.voxel_size = vox
            rm.adaptivity = 0.003
            rm.use_smooth_shade = True
            bpy.ops.object.modifier_apply(modifier=rm.name)
            apply_box_uv(obj, scale=2.5)
            cur = len(obj.data.polygons)
    elif cur >= 12000:
        # Weld tiny micro-bevels + Planar dissolve before Collapse to keep sharp ribs & cloth drapes intact
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        if "tkan" not in n:
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.004)
        bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=0.001)
        bm.to_mesh(obj.data)
        obj.data.update()
        bm.free()

        pm = obj.modifiers.new(name="Planar", type='DECIMATE')
        pm.decimate_type = 'DISSOLVE'
        pm.angle_limit = math.radians(4.0 if "tkan" in n else 10.0)
        bpy.ops.object.modifier_apply(modifier=pm.name)

        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bm.to_mesh(obj.data)
        obj.data.update()
        bm.free()
        cur = len(obj.data.polygons)

    if cur > target_polys:
        ratio = max(0.01, float(target_polys) / float(cur))
        cm = obj.modifiers.new(name="Collapse", type='DECIMATE')
        cm.decimate_type = 'COLLAPSE'
        cm.ratio = ratio
        cm.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=cm.name)

    obj.select_set(False)


def target_poly_budget(obj_name, cur_polys):
    n = obj_name.lower()
    if cur_polys <= 220:
        return cur_polys
    if any(k in n for k in ("palec", "palce", "palca", "bochki", "zamena_lag")):
        return min(cur_polys, 56)
    if n in ("eye_2", "steklo_golova", "logo_new_golova", "for_logo_arm", "spetial_laser_texture_laser"):
        return cur_polys
    if n == "kryshka_1_texture_golova":
        return min(cur_polys, 800)
    if n in ("tkan_chest", "tkan_waist"):
        return min(cur_polys, 3400)
    if "telo" in n and cur_polys > 50000:
        return min(cur_polys, 6000)
    if "golowa" in n and cur_polys > 40000:
        return min(cur_polys, 2200)
    if "golen" in n and cur_polys > 20000:
        return min(cur_polys, 1500)
    if cur_polys > 40000:
        return min(cur_polys, 1800)
    if cur_polys > 8000:
        return min(cur_polys, 850)
    if cur_polys > 1500:
        return min(cur_polys, 360)
    return min(cur_polys, max(140, int(cur_polys * 0.45)))


def build_armature():
    arm_data = bpy.data.armatures.new("Armature_Droid_Tall")
    arm_obj = bpy.data.objects.new("Armature_Droid_Tall", arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='EDIT')

    eb = arm_data.edit_bones

    def add_bone(name, head, tail, parent=None, connect=False, roll_vec=Vector((0, 1, 0))):
        b = eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent:
            b.parent = parent
            b.use_connect = connect
        b.align_roll(roll_vec)
        return b

    root = add_bone("root", (0, 0, 0), (0, 0, 0.14))
    pelvis = add_bone("pelvis", (0, 0, 1.00), (0, 0, 1.12), root)
    spine = add_bone("spine", (0, 0, 1.12), (0, 0, 1.38), pelvis, connect=True)
    chest = add_bone("chest", (0, 0, 1.38), (0, 0, 1.60), spine, connect=True)
    neck = add_bone("neck", (0, 0, 1.60), (0, 0.01, 1.70), chest, connect=True)
    add_bone("head", (0, 0.01, 1.70), (0, 0.02, 1.94), neck, connect=True)

    # Keep upper_arm/forearm bone local X nearly world-X so _animate_arms() swings arms straight forward (clear of chest/head)
    clav_l = add_bone("clavicle.L", (0.08, 0.0, 1.56), (0.26, 0.0, 1.61), chest, roll_vec=Vector((0, 0, 1)))
    uarm_l = add_bone("upper_arm.L", (0.26, 0.0, 1.61), (0.29, 0.0, 1.34), clav_l, connect=True)
    farm_l = add_bone("forearm.L", (0.29, 0.0, 1.34), (0.31, -0.04, 1.03), uarm_l, connect=True)
    add_bone("hand.L", (0.31, -0.04, 1.03), (0.315, -0.05, 0.87), farm_l, connect=True)

    clav_r = add_bone("clavicle.R", (-0.08, 0.0, 1.56), (-0.26, 0.0, 1.61), chest, roll_vec=Vector((0, 0, 1)))
    uarm_r = add_bone("upper_arm.R", (-0.26, 0.0, 1.61), (-0.29, 0.0, 1.34), clav_r, connect=True)
    farm_r = add_bone("forearm.R", (-0.29, 0.0, 1.34), (-0.31, -0.04, 1.03), uarm_r, connect=True)
    add_bone("hand.R", (-0.31, -0.04, 1.03), (-0.315, -0.05, 0.87), farm_r, connect=True)

    thigh_l = add_bone("thigh.L", (0.165, 0.0, 1.01), (0.170, -0.02, 0.67), pelvis)
    shin_l = add_bone("shin.L", (0.170, -0.02, 0.67), (0.172, 0.0, 0.07), thigh_l, connect=True)
    add_bone("foot.L", (0.172, 0.0, 0.07), (0.172, -0.15, 0.01), shin_l, connect=True)

    thigh_r = add_bone("thigh.R", (-0.165, 0.0, 1.01), (-0.170, -0.02, 0.67), pelvis)
    shin_r = add_bone("shin.R", (-0.170, -0.02, 0.67), (-0.172, 0.0, 0.07), thigh_r, connect=True)
    add_bone("foot.R", (-0.172, 0.0, 0.07), (-0.172, -0.15, 0.01), shin_r, connect=True)

    bpy.ops.object.mode_set(mode='OBJECT')
    return arm_obj


def assign_bone_weights(obj, limb_tag):
    if limb_tag != "body":
        vg = obj.vertex_groups.get(limb_tag) or obj.vertex_groups.new(name=limb_tag)
        all_idx = [v.index for v in obj.data.vertices]
        if all_idx:
            vg.add(all_idx, 1.0, 'REPLACE')
        return

    vg_pelvis = obj.vertex_groups.new(name="pelvis")
    vg_spine = obj.vertex_groups.new(name="spine")
    vg_chest = obj.vertex_groups.new(name="chest")
    is_cloth = obj.name.lower().startswith("tkan_")

    for v in obj.data.vertices:
        z = v.co.z
        if is_cloth:
            if z >= 1.42:
                vg_chest.add([v.index], 1.0, 'REPLACE')
            elif z >= 1.15:
                t = (z - 1.15) / 0.27
                vg_chest.add([v.index], t, 'REPLACE')
                vg_spine.add([v.index], 1.0 - t, 'REPLACE')
            else:
                vg_pelvis.add([v.index], 1.0, 'REPLACE')
        else:
            if z >= 1.40:
                vg_chest.add([v.index], 1.0, 'REPLACE')
            elif z >= 1.12:
                t = (z - 1.12) / 0.28
                vg_chest.add([v.index], t * 0.65, 'REPLACE')
                vg_spine.add([v.index], 1.0 - t * 0.65, 'REPLACE')
            else:
                vg_pelvis.add([v.index], 1.0, 'REPLACE')


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=FBX_PATH)

    # 1. Remove sword (explicitly excluded), cameras, and lights (collect first so parent unlinking cannot orphan children)
    to_remove = [obj for obj in bpy.data.objects if is_under(obj, "sword") or obj.type in ('CAMERA', 'LIGHT')]
    for obj in to_remove:
        bpy.data.objects.remove(obj, do_unlink=True)

    # 2. Remove duplicated -Y symmetry half from left_leg and left_arm
    for obj in list(bpy.data.objects):
        if obj.type == 'MESH' and (is_under(obj, "left_leg") or is_under(obj, "left_arm")):
            bm = bmesh.new()
            bm.from_mesh(obj.data)
            mw = obj.matrix_world
            to_del = [v for v in bm.verts if (mw @ v.co).y < -0.0005]
            if to_del:
                bmesh.ops.delete(bm, geom=to_del, context='VERTS')
                bm.to_mesh(obj.data)
                obj.data.update()
            bm.free()

    # 3. Compute rotation (-90 Z -> -Y front / +Z Godot) & normalization to 1.98m
    rot_m = Matrix.Rotation(-math.pi * 0.5, 4, 'Z')
    mins = Vector((1e9, 1e9, 1e9))
    maxs = Vector((-1e9, -1e9, -1e9))
    meshes = [o for o in bpy.data.objects if o.type == 'MESH' and len(o.data.vertices) > 0]
    for obj in meshes:
        mw = rot_m @ obj.matrix_world
        for v in obj.data.vertices:
            wc = mw @ v.co
            mins.x = min(mins.x, wc.x); mins.y = min(mins.y, wc.y); mins.z = min(mins.z, wc.z)
            maxs.x = max(maxs.x, wc.x); maxs.y = max(maxs.y, wc.y); maxs.z = max(maxs.z, wc.z)

    scale = 1.98 / (maxs.z - mins.z)
    telo = bpy.data.objects.get("mate_telo")
    telo_mw = rot_m @ telo.matrix_world
    telo_xs = [(telo_mw @ v.co).x for v in telo.data.vertices]
    cx = (min(telo_xs) + max(telo_xs)) * 0.5
    feet_ys = []
    for fn in ("mate_stopa", "mate_stopa_2"):
        fo = bpy.data.objects.get(fn)
        if fo:
            fmw = rot_m @ fo.matrix_world
            for v in fo.data.vertices:
                feet_ys.append((fmw @ v.co).y)
    cy = (sum(feet_ys) / max(1, len(feet_ys))) + (0.06 / scale)
    cz = mins.z

    # Bake transforms to 1.98m world space first
    work_items = []
    for obj in meshes:
        limb_tag = get_limb_tag(obj)
        mat_key = classify_material(obj.name)
        mw = rot_m @ obj.matrix_world
        obj.parent = None
        obj.location = (0.0, 0.0, 0.0)
        obj.rotation_mode = 'XYZ'
        obj.rotation_euler = (0.0, 0.0, 0.0)
        obj.scale = (1.0, 1.0, 1.0)
        obj.matrix_world = Matrix.Identity(4)
        for v in obj.data.vertices:
            p = mw @ v.co
            v.co = Vector(((p.x - cx) * scale, (p.y - cy) * scale, (p.z - cz) * scale))
        obj.data.update()

        if obj.name.lower() == "tkan_telo":
            # Split chest drape and waist cloth so decimation preserves both!
            for sub_name, keep_top in (("tkan_chest", True), ("tkan_waist", False)):
                sub = obj.copy()
                sub.data = obj.data.copy()
                sub.name = sub_name
                bpy.context.scene.collection.objects.link(sub)
                bm = bmesh.new()
                bm.from_mesh(sub.data)
                del_v = [v for v in bm.verts if (v.co.z < 1.15 if keep_top else v.co.z >= 1.15)]
                bmesh.ops.delete(bm, geom=del_v, context='VERTS')
                bm.to_mesh(sub.data)
                sub.data.update()
                bm.free()
                work_items.append((sub, limb_tag, mat_key))
            bpy.data.objects.remove(obj, do_unlink=True)
        else:
            work_items.append((obj, limb_tag, mat_key))

    bpy.context.view_layer.update()

    # 4. Build materials, optimize, and assign bone weights
    mats = build_materials()
    total_polys = 0
    prepared = []
    for obj, limb_tag, mat_key in work_items:
        obj.data.materials.clear()
        obj.data.materials.append(mats[mat_key])
        t_poly = target_poly_budget(obj.name, len(obj.data.polygons))
        optimize_mesh_obj(obj, mat_key, t_poly)
        total_polys += len(obj.data.polygons)
        assign_bone_weights(obj, limb_tag)
        prepared.append(obj)

    print(f"Prepared {len(prepared)} meshes | Total polygons after optimization: {total_polys}", flush=True)

    # Remove leftover empties
    for obj in list(bpy.data.objects):
        if obj.type == 'EMPTY':
            bpy.data.objects.remove(obj, do_unlink=True)

    # 5. Join all meshes into single Skinned Mesh
    bpy.ops.object.select_all(action='DESELECT')
    for obj in prepared:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = prepared[0]
    bpy.ops.object.join()
    combined = bpy.context.view_layer.objects.active
    combined.name = "SK_Robot_Tall"
    combined.data.name = "SK_Robot_Tall_Mesh"

    # Crisp mechanical shading: smooth + split sharp mechanical edges > 40 deg
    bpy.ops.object.shade_smooth()
    es = combined.modifiers.new(name="EdgeSplit", type='EDGE_SPLIT')
    es.split_angle = math.radians(40.0)
    es.use_edge_angle = True
    bpy.ops.object.modifier_apply(modifier=es.name)

    # Validate mesh integrity before export
    combined.data.validate(verbose=False, clean_customdata=True)
    combined.data.update()

    # 6. Create Armature & bind
    arm = build_armature()
    combined.parent = arm
    mod = combined.modifiers.new(name="Armature", type='ARMATURE')
    mod.object = arm

    # 7. Export GLB
    os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    arm.select_set(True)
    combined.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
        export_format='GLB',
        use_selection=True,
        export_yup=True,
        export_materials='EXPORT',
        export_texcoords=True,
        export_normals=True,
        export_skins=True,
        export_def_bones=True,
        export_lights=False,
        export_cameras=False,
    )
    print(f"Exported GLB to {OUT_GLB} (final polys={len(combined.data.polygons)})", flush=True)

    # 8. Render EEVEE previews (front, 3/4, back, close-up head/arm)
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.resolution_x = 800
    scene.render.resolution_y = 800
    world = bpy.data.worlds.new("PreviewWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.14, 0.16, 0.20, 1.0)
        bg.inputs[1].default_value = 0.8
    scene.world = world

    for lname, loc, energy, color in [
        ("KeyLight", (2.5, -3.0, 2.8), 180.0, (1.0, 0.97, 0.92)),
        ("FillLight", (-2.8, -2.0, 1.8), 90.0, (0.78, 0.88, 1.0)),
        ("RimLight", (0.5, 3.0, 2.5), 140.0, (0.65, 0.90, 1.0)),
    ]:
        ldata = bpy.data.lights.new(lname, type='AREA')
        ldata.energy = energy
        ldata.color = color
        ldata.size = 2.0
        lobj = bpy.data.objects.new(lname, ldata)
        lobj.location = loc
        lobj.rotation_euler = (Vector((0, 0, 1.05)) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        scene.collection.objects.link(lobj)

    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.lens = 45.0
    cam_obj = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    views = [
        ("front", (0.0, -3.2, 1.05), (0.0, 0.0, 1.00)),
        ("3q", (1.8, -2.6, 1.25), (0.0, 0.0, 1.00)),
        ("back", (0.0, 3.2, 1.10), (0.0, 0.0, 1.00)),
        ("head_arm", (-0.85, -1.35, 1.55), (-0.10, 0.0, 1.48)),
    ]
    scratch = r"C:\Users\thiag\.gemini\antigravity\brain\c4db7f19-5b55-4c28-84ee-b01ad6fd7784\scratch"
    for tag, loc, target in views:
        cam_obj.location = loc
        cam_obj.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        scene.render.filepath = os.path.join(scratch, f"robot_tall_{tag}.png")
        bpy.ops.render.render(write_still=True)
    print("Rendered EEVEE verification views.", flush=True)


if __name__ == "__main__":
    main()
