"""Upgrade Isabela variant GLBs to the Master Rig v2 (84 base + 8 Breast/Butt spring bones).

Usage:
    blender --background --python blend_sources/upgrade_isabela_master_rig.py -- \
        assets/SK_Isabela/SK_Isabela_Leeloo.glb \
        assets/SK_Isabela/SK_Isabela_Nomad.glb

Never run on the protected legacy assets/SK_Isabela/SK_Isabela.glb.
"""

import math
import os
import sys
import bpy
from mathutils import Vector


SECONDARY_BONE_SPECS = [
    # (name, parent_name, head_xyz, tail_xyz)
    ("Breast_L", "UpperChest", (0.092, -0.052, 1.268), (0.102, -0.158, 1.254)),
    ("Breast_L_End", "Breast_L", (0.102, -0.158, 1.254), (0.105, -0.203, 1.248)),
    ("Breast_R", "UpperChest", (-0.092, -0.052, 1.268), (-0.102, -0.158, 1.254)),
    ("Breast_R_End", "Breast_R", (-0.102, -0.158, 1.254), (-0.105, -0.203, 1.248)),
    ("Butt_L", "Hips", (0.070, 0.005, 0.935), (0.075, 0.092, 0.925)),
    ("Butt_L_End", "Butt_L", (0.075, 0.092, 0.925), (0.077, 0.135, 0.920)),
    ("Butt_R", "Hips", (-0.070, 0.005, 0.935), (-0.075, 0.092, 0.925)),
    ("Butt_R_End", "Butt_R", (-0.075, 0.092, 0.925), (-0.077, 0.135, 0.920)),
]

# Soft-tissue anatomical influence zones in Blender Z-up space (facing -Y, +X = Left)
WEIGHT_ZONES = [
    {
        "bone": "Breast_L",
        "center": Vector((0.098, -0.132, 1.258)),
        "radii": Vector((0.068, 0.078, 0.066)),
        "max_weight": 0.48,
        "x_sign": 1,
        "min_abs_x": 0.015,
        "max_y": -0.045,
        "min_y": -0.250,
        "donors": ("UpperChest", "Chest", "Spine"),
        "skip_mesh_tokens": ("armor", "hardware", "hood", "hair", "eye", "lash", "ankle", "leg", "boot"),
    },
    {
        "bone": "Breast_R",
        "center": Vector((-0.098, -0.132, 1.258)),
        "radii": Vector((0.068, 0.078, 0.066)),
        "max_weight": 0.48,
        "x_sign": -1,
        "min_abs_x": 0.015,
        "max_y": -0.045,
        "min_y": -0.250,
        "donors": ("UpperChest", "Chest", "Spine"),
        "skip_mesh_tokens": ("armor", "hardware", "hood", "hair", "eye", "lash", "ankle", "leg", "boot"),
    },
    {
        "bone": "Butt_L",
        "center": Vector((0.078, 0.068, 0.922)),
        "radii": Vector((0.074, 0.078, 0.088)),
        "max_weight": 0.40,
        "x_sign": 1,
        "min_abs_x": 0.008,
        "max_y": 0.220,
        "min_y": -0.010,
        "donors": ("Hips", "LeftUpperLeg", "Spine"),
        "skip_mesh_tokens": ("armor", "hardware", "hood", "hair", "eye", "lash", "ankle", "top"),
    },
    {
        "bone": "Butt_R",
        "center": Vector((-0.078, 0.068, 0.922)),
        "radii": Vector((0.074, 0.078, 0.088)),
        "max_weight": 0.40,
        "x_sign": -1,
        "min_abs_x": 0.008,
        "max_y": 0.220,
        "min_y": -0.010,
        "donors": ("Hips", "RightUpperLeg", "Spine"),
        "skip_mesh_tokens": ("armor", "hardware", "hood", "hair", "eye", "lash", "ankle", "top"),
    },
]


def _smooth_falloff(dist_norm: float) -> float:
    if dist_norm >= 1.0:
        return 0.0
    c = 0.5 * (1.0 + math.cos(math.pi * dist_norm))
    return c ** 1.35


def _add_secondary_bones(arm_obj: bpy.types.Object) -> None:
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    ebones = arm_obj.data.edit_bones
    inv_mw = arm_obj.matrix_world.inverted()

    for bname, parent_name, head_xyz, tail_xyz in SECONDARY_BONE_SPECS:
        eb = ebones.get(bname)
        if eb is None:
            eb = ebones.new(bname)
        eb.head = inv_mw @ Vector(head_xyz)
        eb.tail = inv_mw @ Vector(tail_xyz)
        eb.roll = 0.0
        eb.use_connect = False
        eb.use_deform = True
        parent_eb = ebones.get(parent_name)
        if parent_eb is None:
            bpy.ops.object.mode_set(mode="OBJECT")
            raise RuntimeError(f"Parent bone '{parent_name}' not found in {arm_obj.name}")
        eb.parent = parent_eb

    bpy.ops.object.mode_set(mode="OBJECT")


def _paint_mesh_weights(mesh_obj: bpy.types.Object) -> int:
    name_low = mesh_obj.name.lower()
    if not any(m.type == "ARMATURE" for m in mesh_obj.modifiers):
        return 0

    # Ensure vertex groups exist for all 8 secondary bones so glTF skin keeps all 92 joints
    for bname, _, _, _ in SECONDARY_BONE_SPECS:
        if bname not in mesh_obj.vertex_groups:
            mesh_obj.vertex_groups.new(name=bname)

    mw = mesh_obj.matrix_world
    verts = mesh_obj.data.vertices
    affected_total = 0

    for zone in WEIGHT_ZONES:
        if any(tok in name_low for tok in zone["skip_mesh_tokens"]):
            continue
        dst_vg = mesh_obj.vertex_groups[zone["bone"]]
        donor_indices = {
            mesh_obj.vertex_groups[d].index
            for d in zone["donors"]
            if d in mesh_obj.vertex_groups
        }
        if not donor_indices:
            continue

        center = zone["center"]
        radii = zone["radii"]
        max_w = zone["max_weight"]
        x_sign = zone["x_sign"]
        min_abs_x = zone["min_abs_x"]
        min_y = zone["min_y"]
        max_y = zone["max_y"]

        for v in verts:
            wco = mw @ v.co
            if (wco.x * x_sign) < min_abs_x:
                continue
            if wco.y < min_y or wco.y > max_y:
                continue
            dx = (wco.x - center.x) / radii.x
            dy = (wco.y - center.y) / radii.y
            dz = (wco.z - center.z) / radii.z
            d2 = dx * dx + dy * dy + dz * dz
            if d2 >= 1.0:
                continue

            frac = _smooth_falloff(math.sqrt(d2)) * max_w
            if frac < 0.005:
                continue

            donor_sum = 0.0
            donor_weights = []
            for g in v.groups:
                if g.group in donor_indices and g.weight > 0.0:
                    donor_sum += g.weight
                    donor_weights.append((g.group, g.weight))
            if donor_sum <= 0.01:
                continue

            transfer = min(donor_sum * 0.90, donor_sum * frac)
            if transfer < 0.004:
                continue

            scale_down = (donor_sum - transfer) / donor_sum
            for g_idx, g_w in donor_weights:
                mesh_obj.vertex_groups[g_idx].add([v.index], g_w * scale_down, "REPLACE")
            dst_vg.add([v.index], transfer, "ADD")
            affected_total += 1

    return affected_total


def _cleanup_importer_helpers() -> None:
    col = bpy.data.collections.get("glTF_not_exported")
    if col is not None:
        for obj in list(col.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.collections.remove(col)
    for obj in list(bpy.data.objects):
        if obj.name.startswith("Icosphere") and obj.type == "MESH" and len(obj.modifiers) == 0:
            bpy.data.objects.remove(obj, do_unlink=True)


def upgrade_glb(glb_path: str) -> None:
    abs_path = os.path.abspath(glb_path)
    if os.path.basename(abs_path).lower() == "sk_isabela.glb":
        raise RuntimeError("Refusing to modify protected legacy SK_Isabela.glb")
    if not os.path.exists(abs_path):
        raise FileNotFoundError(abs_path)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=abs_path)
    _cleanup_importer_helpers()

    arm = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    if arm is None:
        raise RuntimeError(f"No Armature found in {abs_path}")

    _add_secondary_bones(arm)
    total_painted = 0
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            c = _paint_mesh_weights(obj)
            total_painted += c
            print(f"  [WEIGHTS] {obj.name}: {c} vertex assignments")

    print(f"[EXPORT] {abs_path} | bones={len(arm.data.bones)} | painted={total_painted}")
    bpy.ops.export_scene.gltf(
        filepath=abs_path,
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_tangents=True,
        export_materials="EXPORT",
        export_morph=True,
        export_morph_normal=True,
        export_skins=True,
        export_all_influences=False,
        export_def_bones=False,
        export_animations=False,
    )


def main() -> None:
    argv = sys.argv
    targets = argv[argv.index("--") + 1 :] if "--" in argv else []
    if not targets:
        raise SystemExit("Pass one or more .glb paths after '--'")
    for path in targets:
        upgrade_glb(path)


if __name__ == "__main__":
    main()
