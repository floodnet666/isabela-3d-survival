"""Retarget online Mixamo two-handed Samurai/Katana mocap FBXs onto Armature_Isabela.

Replaces hunched UAL Sword_Idle / Sword_Attack / Katana_Combo_1..3 / Saber_Combo_1..3
inside blend_sources/fase8_isabela_animations.blend and exports assets/SK_Isabela/SK_Isabela_Anims.glb.
"""

import math
import os
import bpy
from mathutils import Matrix, Quaternion, Vector

BLEND_PATH = r"d:\Godot\isabela_scene_test\blend_sources\fase8_isabela_animations.blend"
OUT_GLB = r"d:\Godot\isabela_scene_test\assets\SK_Isabela\SK_Isabela_Anims.glb"
FBX_DIR = r"C:\Users\thiag\.gemini\antigravity\brain\484b61bb-3eb1-423f-adc4-f77b53af3d86\scratch\online_anims\mixamo_sword"

# Ordered top-down (parent before child)
BONE_MAP = [
    ("Hips", "Hips"),
    ("Spine", "Spine"),
    ("Spine1", "Chest"),
    ("Spine2", "UpperChest"),
    ("Neck", "Neck"),
    ("Head", "Head"),
    ("LeftShoulder", "LeftShoulder"),
    ("LeftArm", "LeftUpperArm"),
    ("LeftForeArm", "LeftLowerArm"),
    ("LeftHand", "LeftHand"),
    ("RightShoulder", "RightShoulder"),
    ("RightArm", "RightUpperArm"),
    ("RightForeArm", "RightLowerArm"),
    ("RightHand", "RightHand"),
    ("LeftUpLeg", "LeftUpperLeg"),
    ("LeftLeg", "LeftLowerLeg"),
    ("LeftFoot", "LeftFoot"),
    ("LeftToeBase", "LeftToes"),
    ("RightUpLeg", "RightUpperLeg"),
    ("RightLeg", "RightLowerLeg"),
    ("RightFoot", "RightFoot"),
    ("RightToeBase", "RightToes"),
]

UPPER_SET = {
    "Spine", "Chest", "UpperChest", "Neck", "Head",
    "LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
    "RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand",
}

CLIP_SPECS = [
    # (target_action_name, fbx_filename, out_frames, src_start_ratio, src_end_ratio, max_lean_deg, is_idle)
    ("Sword_Idle", "Great_Sword_Idle.fbx", 48, 0.0, 1.0, 8.0, True),
    ("Sword_Attack", "Great_Sword_Slash_5.fbx", 22, 0.06, 0.92, 16.0, False),
    ("Katana_Combo_1", "Stable_Sword_Inward_Slash.fbx", 20, 0.14, 0.86, 15.0, False),
    ("Katana_Combo_2", "Great_Sword_Slash_5.fbx", 22, 0.06, 0.92, 16.0, False),
    ("Katana_Combo_3", "Great_Sword_Slash_2.fbx", 26, 0.04, 0.94, 16.0, False),
    ("Saber_Combo_1", "Stable_Sword_Inward_Slash.fbx", 20, 0.14, 0.86, 15.0, False),
    ("Saber_Combo_2", "Great_Sword_Slash_5.fbx", 22, 0.06, 0.92, 16.0, False),
    ("Saber_Combo_3", "Great_Sword_Slash_2.fbx", 26, 0.04, 0.94, 16.0, False),
]


def _mat3_norm(m: Matrix) -> Matrix:
    return m.to_3x3().normalized()


def _mat3_from_cols(x: Vector, y: Vector, z: Vector) -> Matrix:
    m = Matrix((
        (x.x, y.x, z.x),
        (x.y, y.y, z.y),
        (x.z, y.z, z.z),
    ))
    return m.normalized()


def _compute_isabela_tpose_world_mats(arm_tgt) -> dict:
    """Compute exact anatomical T-pose world 3x3 orientations for Armature_Isabela.

    Matches Mixamo's strict palm-down T-pose (Left fingers +X, Right fingers -X,
    palms -Z, thumbs -Y) without introducing wrist/forearm roll twist.
    """
    mw = _mat3_norm(arm_tgt.matrix_world)
    tpose = {}
    for _, tname in BONE_MAP:
        b = arm_tgt.data.bones.get(tname)
        if b is None:
            continue
        rest_w = mw @ _mat3_norm(b.matrix_local)
        if tname in ("LeftUpperArm", "LeftLowerArm"):
            # Raising Isabela's left A-pose arm purely to +X keeps elbow flexion forward (-Y)
            tpose[tname] = _mat3_from_cols(Vector((0.0, 0.0, -1.0)), Vector((1.0, 0.0, 0.0)), Vector((0.0, -1.0, 0.0)))
        elif tname in ("RightUpperArm", "RightLowerArm"):
            tpose[tname] = _mat3_from_cols(Vector((0.0, 0.0, 1.0)), Vector((-1.0, 0.0, 0.0)), Vector((0.0, -1.0, 0.0)))
        elif tname == "LeftHand":
            # Isabela LeftHand local: +Y=fingers, -X=thumb, +Z=palm -> T-pose: fingers +X, thumb -Y, palm -Z
            tpose[tname] = _mat3_from_cols(Vector((0.0, 1.0, 0.0)), Vector((1.0, 0.0, 0.0)), Vector((0.0, 0.0, -1.0)))
        elif tname == "RightHand":
            # Isabela RightHand local: +Y=fingers, +X=thumb, +Z=palm -> T-pose: fingers -X, thumb -Y, palm -Z
            tpose[tname] = _mat3_from_cols(Vector((0.0, -1.0, 0.0)), Vector((-1.0, 0.0, 0.0)), Vector((0.0, 0.0, -1.0)))
        else:
            tpose[tname] = rest_w
    return tpose


def _sample_idle_neutral_hips_world(arm_tgt) -> Matrix:
    """Get Isabela's neutral upright Hips world 3x3 orientation from Idle_Loop frame 0."""
    idle_act = bpy.data.actions.get("Idle_Loop")
    mw = _mat3_norm(arm_tgt.matrix_world)
    if idle_act is None:
        return mw @ _mat3_norm(arm_tgt.data.bones["Hips"].matrix_local)
    prev_act = arm_tgt.animation_data.action if arm_tgt.animation_data else None
    arm_tgt.animation_data.action = idle_act
    bpy.context.scene.frame_set(0)
    bpy.context.view_layer.update()
    hips_w = mw @ _mat3_norm(arm_tgt.pose.bones["Hips"].matrix)
    arm_tgt.animation_data.action = prev_act
    return hips_w


def _import_fbx_armature(fbx_path: str):
    before = set(bpy.data.objects)
    before_acts = set(bpy.data.actions)
    bpy.ops.import_scene.fbx(filepath=fbx_path)
    new_objs = [o for o in bpy.data.objects if o not in before]
    new_acts = [a for a in bpy.data.actions if a not in before_acts]
    arm_src = next((o for o in new_objs if o.type == "ARMATURE"), None)
    act_src = new_acts[0] if new_acts else (arm_src.animation_data.action if arm_src and arm_src.animation_data else None)
    return arm_src, act_src, new_objs, new_acts


def _cleanup_imported(objs, acts):
    for o in objs:
        if o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)
    for a in acts:
        if a.name in bpy.data.actions:
            bpy.data.actions.remove(a, do_unlink=True)


def _get_or_create_action_and_slot(name: str, arm_tgt):
    act = bpy.data.actions.get(name)
    if act is not None:
        # Remove old action so we get a clean channelbag with no stale fcurves
        for tr in list(arm_tgt.animation_data.nla_tracks):
            for st in tr.strips:
                if st.action == act:
                    st.action = None
        bpy.data.actions.remove(act, do_unlink=True)
    act = bpy.data.actions.new(name=name)
    arm_tgt.animation_data.action = act
    slot = act.slots.new(id_type="OBJECT", name=arm_tgt.name) if hasattr(act, "slots") else None
    if slot is not None and hasattr(arm_tgt.animation_data, "action_slot"):
        arm_tgt.animation_data.action_slot = slot
    return act, slot


def _attach_to_nla(arm_tgt, act, slot, track_name: str, frame_end: int):
    ad = arm_tgt.animation_data
    tr = ad.nla_tracks.get(track_name)
    if tr is None:
        tr = ad.nla_tracks.new()
        tr.name = track_name
    for st in list(tr.strips):
        tr.strips.remove(st)
    strip = tr.strips.new(track_name, 0, act)
    strip.action_frame_start = 0.0
    strip.action_frame_end = float(frame_end)
    strip.frame_start = 0.0
    strip.frame_end = float(frame_end)
    if slot is not None and hasattr(strip, "action_slot"):
        strip.action_slot = slot


def _retarget_clip(arm_tgt, tpose_tgt: dict, idle_hips_w: Matrix, spec):
    t_name, fbx_file, out_frames, r0, r1, max_lean_deg, is_idle = spec
    fbx_path = os.path.join(FBX_DIR, fbx_file)
    arm_src, act_src, new_objs, new_acts = _import_fbx_armature(fbx_path)
    if arm_src is None or act_src is None:
        raise RuntimeError(f"Failed to import FBX {fbx_path}")

    bnames = [b.name for b in arm_src.data.bones]
    pref = "mixamorig:" if any(b.startswith("mixamorig:") for b in bnames) else ""
    mw_src = _mat3_norm(arm_src.matrix_world)
    mw_tgt = _mat3_norm(arm_tgt.matrix_world)

    # Precompute Mixamo source rest world orientations (T-pose)
    src_rest_w = {}
    for sbase, _ in BONE_MAP:
        sb = arm_src.data.bones.get(pref + sbase)
        if sb is not None:
            src_rest_w[sbase] = mw_src @ _mat3_norm(sb.matrix_local)

    sf0 = float(act_src.frame_range[0])
    sf1 = float(act_src.frame_range[1])
    span = max(1.0, sf1 - sf0)
    sample_start = sf0 + span * r0
    sample_end = sf0 + span * r1

    # Cache source animated world matrices & forward lean for each target frame
    sampled_frames = []
    for fi in range(out_frames + 1):
        u = float(fi) / float(out_frames)
        # For seamless idle loop, mirror ping-pong slightly or use exact cyclic phase
        sf = sample_start + (sample_end - sample_start) * u
        bpy.context.scene.frame_set(int(round(sf)))
        bpy.context.view_layer.update()

        frame_deltas = {}
        pb_sp2 = arm_src.pose.bones.get(pref + "Spine2")
        sp2_dw = (mw_src @ _mat3_norm(pb_sp2.matrix)) @ src_rest_w["Spine2"].inverted()
        # Measure source UpperChest world yaw around +Z (forward is -Y); clamp within natural +/-38 deg so waist never twists backward over forward Loco Hips
        chest_fwd = sp2_dw @ Vector((0.0, -1.0, 0.0))
        chest_yaw = math.atan2(chest_fwd.x, -chest_fwd.y)
        max_yaw = math.radians(18.0 if is_idle else 38.0)
        clamped_yaw = max(-max_yaw, min(max_yaw, chest_yaw))
        r_yaw_align = Matrix.Rotation(clamped_yaw - chest_yaw, 3, "Z")

        for sbase, tname in BONE_MAP:
            pb = arm_src.pose.bones.get(pref + sbase)
            if pb is None or sbase not in src_rest_w:
                continue
            anim_w = mw_src @ _mat3_norm(pb.matrix)
            dw = anim_w @ src_rest_w[sbase].inverted()
            if tname in UPPER_SET:
                dw = r_yaw_align @ dw
            frame_deltas[tname] = dw
        sampled_frames.append((fi, u, frame_deltas))

    _cleanup_imported(new_objs, new_acts)

    # Create fresh target action and bake target pose bones top-down
    act_tgt, slot_tgt = _get_or_create_action_and_slot(t_name, arm_tgt)
    # Mute NLA while baking so pose writes cleanly
    nla_mutes = [(tr, tr.mute) for tr in arm_tgt.animation_data.nla_tracks]
    for tr, _ in nla_mutes:
        tr.mute = True

    # Reset all pose bones first
    for pb in arm_tgt.pose.bones:
        pb.location = Vector((0.0, 0.0, 0.0))
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))
        pb.scale = Vector((1.0, 1.0, 1.0))

    def _apply_frame_pose(frame_deltas_map, u_phase: float, r_upright_mat: Matrix, keyframe_idx: int = -1):
        solved_world = {}
        for _, tname in BONE_MAP:
            if tname not in frame_deltas_map or tname not in tpose_tgt:
                continue
            pb = arm_tgt.pose.bones.get(tname)
            b = arm_tgt.data.bones.get(tname)
            if pb is None or b is None:
                continue

            if tname == "Hips":
                desired_w = idle_hips_w
            else:
                dw = frame_deltas_map[tname]
                if tname in UPPER_SET:
                    dw = r_upright_mat @ dw
                desired_w = dw @ tpose_tgt[tname]

            if b.parent is None:
                rest_w = mw_tgt @ _mat3_norm(b.matrix_local)
                local_m = rest_w.inverted() @ desired_w
            else:
                pname = b.parent.name
                parent_w = solved_world.get(pname)
                if parent_w is None:
                    parent_w = mw_tgt @ _mat3_norm(b.parent.matrix_local)
                rest_rel = _mat3_norm(b.parent.matrix_local).inverted() @ _mat3_norm(b.matrix_local)
                local_m = (parent_w @ rest_rel).inverted() @ desired_w

            if is_idle and tname in ("RightUpperArm", "LeftUpperArm"):
                breath_arm = Matrix.Rotation(math.radians(math.sin(u_phase * math.tau) * 1.8), 3, "X")
                local_m = local_m @ breath_arm

            q = local_m.to_quaternion().normalized()
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = q
            if keyframe_idx >= 0:
                pb.keyframe_insert(data_path="rotation_quaternion", frame=keyframe_idx)
            solved_world[tname] = desired_w

    max_verified_lean = -999.0
    for fi, u, frame_deltas in sampled_frames:
        bpy.context.scene.frame_set(fi)
        # Pass 1: apply raw retargeted pose to measure Isabela's true upper-back forward lean
        _apply_frame_pose(frame_deltas, u, Matrix.Identity(3), -1)
        bpy.context.view_layer.update()
        p_sp = arm_tgt.matrix_world @ arm_tgt.pose.bones["Spine"].head
        p_nk = arm_tgt.matrix_world @ arm_tgt.pose.bones["Neck"].head
        seg = p_nk - p_sp
        actual_lean_deg = math.degrees(math.atan2(-seg.y, max(0.001, seg.z)))

        # Pass 2: exact negative-X pitch straighten + lateral roll clamp so torso is upright samurai posture
        target_lean = max_lean_deg + (math.sin(u * math.tau) * 1.4 if is_idle else 0.0)
        if is_idle:
            corr_deg = -(actual_lean_deg - target_lean)
        else:
            corr_deg = -max(0.0, actual_lean_deg - target_lean)
        lat_roll_deg = math.degrees(math.atan2(seg.x, max(0.001, seg.z)))
        max_roll = 4.0 if is_idle else 14.0
        roll_corr_deg = 0.0
        if abs(lat_roll_deg) > max_roll:
            excess_roll = abs(lat_roll_deg) - max_roll
            roll_corr_deg = -excess_roll if lat_roll_deg > 0.0 else excess_roll
        r_upright = Matrix.Rotation(math.radians(roll_corr_deg), 3, "Y") @ Matrix.Rotation(math.radians(corr_deg), 3, "X")
        _apply_frame_pose(frame_deltas, u, r_upright, fi)
        bpy.context.view_layer.update()

        p_sp2 = arm_tgt.matrix_world @ arm_tgt.pose.bones["Spine"].head
        p_nk2 = arm_tgt.matrix_world @ arm_tgt.pose.bones["Neck"].head
        seg2 = p_nk2 - p_sp2
        vlean = math.degrees(math.atan2(-seg2.y, max(0.001, seg2.z)))
        max_verified_lean = max(max_verified_lean, vlean)

    # Restore NLA and bind action to NLA track
    for tr, m in nla_mutes:
        tr.mute = m
    _attach_to_nla(arm_tgt, act_tgt, slot_tgt, t_name, out_frames)
    print(f"RETARGETED {t_name:16s} from {fbx_file:26s} ({out_frames}f) | max_isabela_upper_back_lean={max_verified_lean:.1f}deg")


def main():
    bpy.ops.wm.open_mainfile(filepath=BLEND_PATH)
    arm_tgt = bpy.data.objects["Armature_Isabela"]
    tpose_tgt = _compute_isabela_tpose_world_mats(arm_tgt)
    idle_hips_w = _sample_idle_neutral_hips_world(arm_tgt)

    for spec in CLIP_SPECS:
        _retarget_clip(arm_tgt, tpose_tgt, idle_hips_w, spec)

    # Clear active action so NLA tracks export cleanly without duplicate active strip
    arm_tgt.animation_data.action = None
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
    print(f"SAVED {BLEND_PATH}")

    # Export SK_Isabela_Anims.glb (only Armature_Isabela + Armature_SkinProxy)
    bpy.ops.object.select_all(action="DESELECT")
    for name in ("Armature_Isabela", "Armature_SkinProxy"):
        obj = bpy.data.objects.get(name)
        if obj is not None:
            obj.hide_viewport = False
            obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_tgt

    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
        export_format="GLB",
        use_selection=True,
        export_materials="NONE",
        export_skins=True,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_nla_strips=True,
        export_bake_animation=True,
        export_optimize_animation_size=True,
        export_yup=True,
    )
    print(f"EXPORTED {OUT_GLB} ({os.path.getsize(OUT_GLB)} bytes)")


if __name__ == "__main__":
    main()
