"""Convert downloaded CS2 AWP and Halo Infinite Arc Charger GLBs to Godot-ready weapon assets.

Outputs:
  - assets/SM_Weapon_Sniper/SM_Weapon_Sniper.glb (with Scope, ScopeLens, Muzzle)
  - assets/SM_Weapon_LaserGun/SM_Weapon_LaserGun.glb (with Muzzle and emissive Glow)

Godot weapon convention:
  - Blender +Y forward -> Godot -Z forward
  - Blender +Z up      -> Godot +Y up
  - Pivot (0, 0, 0) at rear pistol/trigger grip center
"""

import math
import os
import bpy
import bmesh
from mathutils import Matrix, Vector

AWP_SRC = r"C:\Users\thiag\Downloads\Assets-to-games\armas\rifle__awp_weapon_model_cs2.glb"
ARC_SRC = r"C:\Users\thiag\Downloads\Assets-to-games\armas\armament_blaster__arc_charger_-_halo_infinite.glb"

AWP_OUT = r"d:\Godot\isabela_scene_test\assets\SM_Weapon_Sniper\SM_Weapon_Sniper.glb"
ARC_OUT = r"d:\Godot\isabela_scene_test\assets\SM_Weapon_LaserGun\SM_Weapon_LaserGun.glb"


def _bake_evaluated_meshes(exclude_prefixes=("Icosphere",)):
    """Bake all non-excluded mesh objects into fresh static world-space meshes and remove armatures/empties."""
    deps = bpy.context.evaluated_depsgraph_get()
    old_objs = list(bpy.data.objects)
    baked = []
    for o in old_objs:
        if o.type != "MESH":
            continue
        if any(o.name.startswith(p) for p in exclude_prefixes):
            continue
        eo = o.evaluated_get(deps)
        me = bpy.data.meshes.new_from_object(eo, preserve_all_data_layers=True, depsgraph=deps)
        # Apply world transform directly into vertices so object transform is identity
        me.transform(eo.matrix_world)
        me.name = o.name + "_Mesh"
        new_obj = bpy.data.objects.new(o.name, me)
        baked.append(new_obj)

    # Clear all old objects and link only baked meshes
    for o in old_objs:
        bpy.data.objects.remove(o, do_unlink=True)
    for o in baked:
        bpy.context.scene.collection.objects.link(o)
    return baked


def _transform_all(objs, mat: Matrix):
    for o in objs:
        o.data.transform(mat)
        o.data.update()


def _world_bounds(objs):
    pts = []
    for o in objs:
        pts.extend([v.co.copy() for v in o.data.vertices])
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return mn, mx


def convert_awp():
    print("\n================ CONVERTING CS2 AWP -> SM_Weapon_Sniper.glb ================")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=AWP_SRC)
    objs = _bake_evaluated_meshes()
    assert len(objs) == 1, f"Expected 1 mesh in AWP, got {[o.name for o in objs]}"
    body = objs[0]
    body.name = "SM_Weapon_Sniper"

    # Rotate 180 deg around Z so barrel (-Y) points +Y (Godot -Z), scale 0.86 (~1.17m)
    scale_f = 0.86
    m_rot_scale = Matrix.Scale(scale_f, 4) @ Matrix.Rotation(math.pi, 4, "Z")
    _transform_all([body], m_rot_scale)

    verts = [v.co for v in body.data.vertices]
    # Center X using barrel tip vertices (y > 0.72) so barrel & scope lie cleanly on X = 0
    barrel_vs = [v for v in verts if v.y > 0.72]
    barrel_x = sum(v.x for v in barrel_vs) / len(barrel_vs)
    barrel_z = sum(v.z for v in barrel_vs) / len(barrel_vs)
    muzzle_y = max(v.y for v in barrel_vs)

    # Locate thumbhole pistol grip center: just behind trigger guard (y in [-0.03, +0.02], lower half z < 0.06)
    mn, mx = _world_bounds([body])
    print(f"  AWP post-rot/scale bounds: min=({mn.x:+.3f},{mn.y:+.3f},{mn.z:+.3f}) max=({mx.x:+.3f},{mx.y:+.3f},{mx.z:+.3f})")
    print(f"  Barrel tip: x={barrel_x:+.4f}, y={muzzle_y:+.4f}, z={barrel_z:+.4f}")

    # In awp_side.png (total len 1.172m, mn.y=-0.281, mx.y=+0.890):
    # Thumbhole grip handle sits ~24% from stock buttpad -> y ≈ mn.y + 0.275 = -0.006, z ≈ +0.015
    grip_y = mn.y + 0.255
    grip_z = mn.z + 0.052
    shift = Vector((-barrel_x, -grip_y, -grip_z))
    _transform_all([body], Matrix.Translation(shift))

    mn, mx = _world_bounds([body])
    barrel_z_final = barrel_z + shift.z
    muzzle_y_final = muzzle_y + shift.y
    print(f"  AWP aligned Blender bounds: min=({mn.x:+.3f},{mn.y:+.3f},{mn.z:+.3f}) max=({mx.x:+.3f},{mx.y:+.3f},{mx.z:+.3f})")
    print(f"  AWP Godot dims: width_x={mx.x-mn.x:.3f}, height_y={mx.z-mn.z:.3f}, length_z={mx.y-mn.y:.3f}")
    print(f"  AWP Godot Muzzle: [0.0, {barrel_z_final:.3f}, {-muzzle_y_final:.3f}]")

    # Separate Scope mesh from top of receiver (faces with center z > barrel_z_final + 0.028 and y in [-0.05, +0.34])
    scope_z_cut = barrel_z_final + 0.026
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm_scope = bmesh.new()

    scope_faces = [f for f in bm.faces if f.calc_center_median().z > scope_z_cut and -0.08 < f.calc_center_median().y < 0.36]
    print(f"  Separating {len(scope_faces)} Scope faces (z > {scope_z_cut:.3f})")

    # Build Scope mesh cleanly by copying scope faces and deleting them from body
    vmap = {}
    uv_src = bm.loops.layers.uv.active
    uv_dst = bm_scope.loops.layers.uv.new(uv_src.name) if uv_src else None
    for f in scope_faces:
        new_vs = []
        for v in f.verts:
            if v.index not in vmap:
                vmap[v.index] = bm_scope.verts.new(v.co)
            new_vs.append(vmap[v.index])
        try:
            nf = bm_scope.faces.new(new_vs)
            nf.smooth = f.smooth
            nf.material_index = f.material_index
            if uv_src and uv_dst:
                for l_src, l_dst in zip(f.loops, nf.loops):
                    l_dst[uv_dst].uv = l_src[uv_src].uv.copy()
        except ValueError:
            pass
    bmesh.ops.delete(bm, geom=scope_faces, context="FACES")

    bm.to_mesh(body.data)
    body.data.update()
    bm.free()

    scope_me = bpy.data.meshes.new("Scope_Mesh")
    for mat in body.data.materials:
        scope_me.materials.append(mat)
    bm_scope.to_mesh(scope_me)
    scope_me.update()
    bm_scope.free()
    scope_obj = bpy.data.objects.new("Scope", scope_me)
    bpy.context.scene.collection.objects.link(scope_obj)

    smn, smx = _world_bounds([scope_obj])
    scope_cy = (smn.y + smx.y) * 0.5
    scope_cz = (smn.z + smx.z) * 0.5
    scope_rear_y = smn.y + 0.008
    print(f"  Scope Blender bounds: min=({smn.x:+.3f},{smn.y:+.3f},{smn.z:+.3f}) max=({smx.x:+.3f},{smx.y:+.3f},{smx.z:+.3f})")

    # Create ScopeLens translucent glass disc inside rear ocular bell
    lens_me = bpy.data.meshes.new("ScopeLens_Mesh")
    bm_l = bmesh.new()
    bmesh.ops.create_cone(
        bm_l,
        cap_ends=True,
        cap_tris=False,
        segments=24,
        radius1=0.017,
        radius2=0.017,
        depth=0.003,
        matrix=Matrix.Translation(Vector((0.0, scope_rear_y, scope_cz - 0.006))) @ Matrix.Rotation(math.pi * 0.5, 4, "X"),
    )
    bm_l.to_mesh(lens_me)
    bm_l.free()
    lens_mat = bpy.data.materials.new("M_ScopeLens")
    lens_mat.use_nodes = True
    bsdf = lens_mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (0.18, 0.55, 0.72, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.08
        bsdf.inputs["Metallic"].default_value = 0.1
        if "Alpha" in bsdf.inputs:
            bsdf.inputs["Alpha"].default_value = 0.35
    lens_mat.blend_method = "BLEND" if hasattr(lens_mat, "blend_method") else "OPAQUE"
    lens_me.materials.append(lens_mat)
    lens_obj = bpy.data.objects.new("ScopeLens", lens_me)
    bpy.context.scene.collection.objects.link(lens_obj)

    # Create Muzzle Empty at barrel tip
    muzzle = bpy.data.objects.new("Muzzle", None)
    muzzle.location = Vector((0.0, muzzle_y_final, barrel_z_final))
    bpy.context.scene.collection.objects.link(muzzle)

    # Suggest forend bottom for left-hand cradle (around y = +0.36 in Blender -> Godot z = -0.36)
    fore_vs = [v.co for v in body.data.vertices if 0.28 <= v.co.y <= 0.42 and v.co.z < barrel_z_final]
    if fore_vs:
        fore_z = min(v.z for v in fore_vs)
        print(f"  AWP Forend bottom at y=+0.35: Blender z={fore_z:+.3f} -> Godot [0.0, {fore_z:+.3f}, -0.350]")

    os.makedirs(os.path.dirname(AWP_OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=AWP_OUT,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    print(f"  EXPORTED {AWP_OUT} ({os.path.getsize(AWP_OUT)} bytes)")


def convert_arc_charger():
    print("\n================ CONVERTING HALO ARC CHARGER -> SM_Weapon_LaserGun.glb ================")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=ARC_SRC)
    objs = _bake_evaluated_meshes()
    print(f"  Baked {len(objs)} meshes from Halo Arc Charger")

    # Rotate +90 deg around Z so front prongs (+X) point +Y (Godot -Z), scale 0.175 (~0.584m long)
    scale_f = 0.175
    m_rot_scale = Matrix.Scale(scale_f, 4) @ Matrix.Rotation(math.pi * 0.5, 4, "Z")
    _transform_all(objs, m_rot_scale)

    mn, mx = _world_bounds(objs)
    cx = (mn.x + mx.x) * 0.5
    print(f"  ARC post-rot/scale bounds: min=({mn.x:+.3f},{mn.y:+.3f},{mn.z:+.3f}) max=({mx.x:+.3f},{mx.y:+.3f},{mx.z:+.3f})")

    # Locate rear pistol grip center from Grip_main_Handling_0 (aft portion y < -0.10, mid z)
    grip_obj = bpy.data.objects.get("Grip_main_Handling_0")
    if grip_obj is not None:
        gvs = [v.co for v in grip_obj.data.vertices if v.co.y < -0.14]
        grip_y = sum(v.y for v in gvs) / len(gvs) if gvs else -0.205
        grip_z = sum(v.z for v in gvs) / len(gvs) if gvs else -0.025
    else:
        grip_y = -0.205
        grip_z = -0.025
    print(f"  ARC grip center: x={cx:+.4f}, y={grip_y:+.4f}, z={grip_z:+.4f}")

    shift = Vector((-cx, -grip_y, -grip_z))
    _transform_all(objs, Matrix.Translation(shift))

    mn, mx = _world_bounds(objs)
    # Enhance Glow material emission so cyan plasma accents pop cleanly in Forward+
    glow_mat = bpy.data.materials.get("Glow")
    if glow_mat and glow_mat.use_nodes:
        bsdf = glow_mat.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            if "Emission Color" in bsdf.inputs and not bsdf.inputs["Emission Color"].is_linked:
                bsdf.inputs["Emission Color"].default_value = (0.12, 0.88, 1.0, 1.0)
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = 3.2

    # Compute muzzle position between top and bottom front cyan emitters
    front_y = mx.y
    core_z = (mn.z + mx.z) * 0.5 + 0.015
    muzzle = bpy.data.objects.new("Muzzle", None)
    muzzle.location = Vector((0.0, front_y, core_z))
    bpy.context.scene.collection.objects.link(muzzle)

    # Measure forward lower prong underside for left-hand cradle (around y = +0.28 in Blender -> Godot z = -0.28)
    fore_pts = []
    for o in objs:
        for v in o.data.vertices:
            if 0.22 <= v.co.y <= 0.36:
                fore_pts.append(v.co)
    if fore_pts:
        fore_z = min(v.z for v in fore_pts)
        print(f"  ARC lower prong bottom at y=+0.29: Blender z={fore_z:+.3f} -> Godot [0.0, {fore_z:+.3f}, -0.290]")

    print(f"  ARC aligned Blender bounds: min=({mn.x:+.3f},{mn.y:+.3f},{mn.z:+.3f}) max=({mx.x:+.3f},{mx.y:+.3f},{mx.z:+.3f})")
    print(f"  ARC Godot dims: width_x={mx.x-mn.x:.3f}, height_y={mx.z-mn.z:.3f}, length_z={mx.y-mn.y:.3f}")
    print(f"  ARC Godot Muzzle: [0.0, {core_z:.3f}, {-front_y:.3f}]")

    os.makedirs(os.path.dirname(ARC_OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=ARC_OUT,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    print(f"  EXPORTED {ARC_OUT} ({os.path.getsize(ARC_OUT)} bytes)")


if __name__ == "__main__":
    convert_awp()
    convert_arc_charger()
