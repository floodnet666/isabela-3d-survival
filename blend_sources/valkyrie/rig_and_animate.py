"""Fase B — Copia Armature de 84 ossos (compatível com SK_Isabela_Anims.glb), ajusta à Valkyrie, faz skinning via proxy voxelizado, gera animações do Boss e exporta SK_Boss_Valkyrie.glb.

Uso:
  blender -b --python blend_sources/valkyrie/rig_and_animate.py -- <static.glb> <leeloo.glb> <out.glb> <preview_prefix>
"""
from __future__ import annotations

import logging
import math
import sys
from pathlib import Path

import bpy
from mathutils import Euler, Vector

log = logging.getLogger("rig_and_animate")


def _fit_armature_to_valkyrie(arm: bpy.types.Object, mesh_obj: bpy.types.Object) -> None:
    """Ajusta escala e posição de A-pose dos braços/mãos/pernas da Armature_Valkyrie à malha."""
    # Escala base pela altura (1.72 -> 2.15)
    pts = [mesh_obj.matrix_world @ Vector(c) for c in mesh_obj.bound_box]
    vh = max(p.z for p in pts) - min(p.z for p in pts)
    arm_h = max(b.head_local.z for b in arm.data.bones) * 1.07
    s = vh / max(arm_h, 1.0)
    arm.scale = (s, s, s)
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Ajusta ângulo A-pose dos braços (Isabela tem braços ~45° para baixo; Valkyrie também ~42°)
    # Ajusta cabeça/pescoço e abertura dos braços via centros de massa da malha
    verts = [mesh_obj.matrix_world @ v.co for v in mesh_obj.data.vertices]
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones

    # Alinha braços ao ângulo real da malha (amostrando vértices em X < -0.25 e X > 0.25)
    for side, sign in [("Right", -1.0), ("Left", 1.0)]:
        arm_verts = [v for v in verts if sign * v.x > 0.24 and 0.90 < v.z < 1.80]
        if len(arm_verts) > 30:
            sh = eb[f"{side}UpperArm"].head.copy()
            # Ponto médio da mão (extremidade mais distante em X)
            far = sorted(arm_verts, key=lambda v: sign * v.x, reverse=True)[:40]
            hand_target = sum(far, Vector()) / len(far)
            # Mantém comprimento proporcional ao longo da direção real do braço
            cur_vec = eb[f"{side}Hand"].head - sh
            tgt_dir = (hand_target - sh).normalized()
            # Aplica rotação suave no UpperArm, LowerArm, Hand e dedos
            rot_q = cur_vec.normalized().rotation_difference(tgt_dir)
            chain = [
                f"{side}UpperArm", f"{side}LowerArm", f"{side}Hand",
            ] + [b.name for b in eb if b.name.startswith(side) and any(
                k in b.name for k in ("Index", "Middle", "Ring", "Little", "Thumb")
            )]
            for bname in chain:
                if bname in eb:
                    b = eb[bname]
                    b.head = sh + rot_q @ (b.head - sh)
                    b.tail = sh + rot_q @ (b.tail - sh)

        # Alinha pernas ao X real das pernas da Valkyrie
        leg_verts = [v for v in verts if 0.05 < sign * v.x < 0.32 and 0.05 < v.z < 1.00]
        if len(leg_verts) > 30:
            avg_x = sum(v.x for v in leg_verts) / len(leg_verts)
            cur_x = eb[f"{side}LowerLeg"].head.x
            dx = avg_x - cur_x
            for bname in (f"{side}UpperLeg", f"{side}LowerLeg", f"{side}Foot", f"{side}Toes"):
                if bname in eb:
                    eb[bname].head.x += dx * 0.65
                    eb[bname].tail.x += dx * 0.65

    bpy.ops.object.mode_set(mode="OBJECT")


def _skin_via_voxel_proxy(mesh_obj: bpy.types.Object, arm: bpy.types.Object) -> None:
    """Calcula Heat Weights em um proxy voxelizado watertight e transfere via KDTree para a malha final."""
    from mathutils import kdtree

    proxy = mesh_obj.copy()
    proxy.data = mesh_obj.data.copy()
    proxy.name = "SkinProxy"
    bpy.context.collection.objects.link(proxy)
    bpy.context.view_layer.objects.active = proxy
    rem = proxy.modifiers.new("VoxelProxy", "REMESH")
    rem.mode = "VOXEL"
    rem.voxel_size = 0.016
    bpy.ops.object.modifier_apply(modifier=rem.name)

    bpy.ops.object.select_all(action="DESELECT")
    proxy.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")

    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_NAME")

    # Garante todos os vertex groups na malha destino
    for b in arm.data.bones:
        if b.name not in mesh_obj.vertex_groups:
            mesh_obj.vertex_groups.new(name=b.name)

    p_verts = proxy.data.vertices
    weighted = sum(1 for v in p_verts if len(v.groups) > 0)
    print(f"PROXY_SKIN weighted={weighted}/{len(p_verts)}")

    if weighted > len(p_verts) * 0.5:
        kd = kdtree.KDTree(len(p_verts))
        for i, v in enumerate(p_verts):
            kd.insert(proxy.matrix_world @ v.co, i)
        kd.balance()
        p_grp_names = [g.name for g in proxy.vertex_groups]
        for vi, v in enumerate(mesh_obj.data.vertices):
            _, idx, _ = kd.find(mesh_obj.matrix_world @ v.co)
            for ge in p_verts[idx].groups:
                if ge.weight > 0.001:
                    gname = p_grp_names[ge.group]
                    if gname in mesh_obj.vertex_groups:
                        mesh_obj.vertex_groups[gname].add([vi], ge.weight, "REPLACE")
    else:
        # Fallback determinístico por distância ao segmento do osso
        bone_segs = [
            (b.name, arm.matrix_world @ b.head_local, arm.matrix_world @ b.tail_local)
            for b in arm.data.bones
        ]
        for vi, v in enumerate(mesh_obj.data.vertices):
            p = mesh_obj.matrix_world @ v.co
            best = []
            for bname, a, b in bone_segs:
                ab = b - a
                t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-8)))
                d = (p - (a + ab * t)).length
                best.append((d, bname))
            best.sort()
            w0 = 1.0 / max(best[0][0], 0.01) ** 2
            w1 = 1.0 / max(best[1][0], 0.01) ** 2
            s = w0 + w1
            mesh_obj.vertex_groups[best[0][1]].add([vi], w0 / s, "REPLACE")
            mesh_obj.vertex_groups[best[1][1]].add([vi], w1 / s, "REPLACE")

    w_dst = sum(1 for v in mesh_obj.data.vertices if len(v.groups) > 0)
    print(f"DST_SKIN weighted={w_dst}/{len(mesh_obj.data.vertices)}")
    if w_dst == 0:
        raise RuntimeError("Nenhum vértice recebeu peso de skinning!")

    bpy.data.objects.remove(proxy, do_unlink=True)


def _key_pose(arm: bpy.types.Object, frame: int, poses: dict[str, tuple[float, float, float]],
              hips_loc: tuple[float, float, float] | None = None) -> None:
    pb = arm.pose.bones
    for bname, degs in poses.items():
        if bname not in pb:
            continue
        b = pb[bname]
        b.rotation_mode = "XYZ"
        b.rotation_euler = Euler((math.radians(degs[0]), math.radians(degs[1]), math.radians(degs[2])), "XYZ")
        b.keyframe_insert(data_path="rotation_euler", frame=frame)
    if hips_loc is not None and "Hips" in pb:
        pb["Hips"].location = Vector(hips_loc)
        pb["Hips"].keyframe_insert(data_path="location", frame=frame)


def _reset_pose(arm: bpy.types.Object) -> None:
    for b in arm.pose.bones:
        b.rotation_mode = "XYZ"
        b.rotation_euler = (0.0, 0.0, 0.0)
        b.location = (0.0, 0.0, 0.0)


def _build_boss_animations(arm: bpy.types.Object) -> None:
    """Cria os clipes NLA obrigatórios do Boss Valkyrie (loop e one-shot)."""
    if not arm.animation_data:
        arm.animation_data_create()
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")

    def make_clip(name: str, length: int, keyframes: list[tuple[int, dict, tuple | None]]) -> None:
        _reset_pose(arm)
        act = bpy.data.actions.new(name=name)
        arm.animation_data.action = act
        for f, poses, hloc in keyframes:
            _key_pose(arm, f, poses, hloc)
        track = arm.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 1, act)
        strip.action_frame_start = 1
        strip.action_frame_end = length
        arm.animation_data.action = None

    # 1. Idle (loop 48 frames)
    idle_p0 = {
        "Spine": (4, 0, 0), "Chest": (3, 0, 0), "Head": (-4, 0, 0),
        "LeftUpperArm": (6, 0, -14), "LeftLowerArm": (-22, 0, 0),
        "RightUpperArm": (6, 0, 14), "RightLowerArm": (-22, 0, 0),
    }
    idle_p1 = {
        "Spine": (7, 0, 0), "Chest": (5, 0, 0), "Head": (-6, 0, 0),
        "LeftUpperArm": (9, 0, -12), "LeftLowerArm": (-26, 0, 0),
        "RightUpperArm": (9, 0, 12), "RightLowerArm": (-26, 0, 0),
    }
    make_clip("Idle", 48, [(1, idle_p0, (0, 0, 0)), (24, idle_p1, (0, 0, -0.02)), (48, idle_p0, (0, 0, 0))])

    # 2. Run & Run_Predator (loop 24 frames)
    run_a = {
        "Spine": (18, 0, 0), "Chest": (10, 0, -8), "Head": (-18, 0, 0),
        "LeftUpperLeg": (-38, 0, 0), "LeftLowerLeg": (42, 0, 0),
        "RightUpperLeg": (34, 0, 0), "RightLowerLeg": (28, 0, 0),
        "LeftUpperArm": (32, 0, -18), "LeftLowerArm": (-48, 0, 0),
        "RightUpperArm": (-36, 0, 18), "RightLowerArm": (-42, 0, 0),
    }
    run_b = {
        "Spine": (18, 0, 0), "Chest": (10, 0, 8), "Head": (-18, 0, 0),
        "LeftUpperLeg": (34, 0, 0), "LeftLowerLeg": (28, 0, 0),
        "RightUpperLeg": (-38, 0, 0), "RightLowerLeg": (42, 0, 0),
        "LeftUpperArm": (-36, 0, -18), "LeftLowerArm": (-42, 0, 0),
        "RightUpperArm": (32, 0, 18), "RightLowerArm": (-48, 0, 0),
    }
    for rname in ("Run", "Run_Predator"):
        make_clip(rname, 24, [
            (1, run_a, (0, 0, -0.04)), (7, run_a, (0, 0, 0.04)),
            (13, run_b, (0, 0, -0.04)), (19, run_b, (0, 0, 0.04)), (24, run_a, (0, 0, -0.04)),
        ])

    # 3. Side_Step (20 frames)
    ss_mid = {
        "Spine": (14, 0, 18), "LeftUpperLeg": (-18, 0, 22), "RightUpperLeg": (12, 0, -18),
        "LeftUpperArm": (18, 0, -32), "RightUpperArm": (-12, 0, 28),
    }
    make_clip("Side_Step", 20, [(1, idle_p0, (0, 0, 0)), (10, ss_mid, (0, 0, -0.08)), (20, idle_p0, (0, 0, 0))])

    # 4. Leap_Slam (36 frames)
    crouch = {
        "Spine": (24, 0, 0), "LeftUpperLeg": (-45, 0, 0), "LeftLowerLeg": (65, 0, 0),
        "RightUpperLeg": (-45, 0, 0), "RightLowerLeg": (65, 0, 0),
        "LeftUpperArm": (28, 0, -25), "RightUpperArm": (28, 0, 25),
    }
    air_up = {
        "Spine": (-12, 0, 0), "LeftUpperLeg": (-15, 0, 0), "RightUpperLeg": (15, 0, 0),
        "LeftUpperArm": (-120, 0, -18), "RightUpperArm": (-120, 0, 18),
    }
    slam_dn = {
        "Spine": (35, 0, 0), "LeftUpperLeg": (-35, 0, 0), "LeftLowerLeg": (50, 0, 0),
        "RightUpperLeg": (-35, 0, 0), "RightLowerLeg": (50, 0, 0),
        "LeftUpperArm": (-45, 0, 12), "LeftLowerArm": (-20, 0, 0),
        "RightUpperArm": (-45, 0, -12), "RightLowerArm": (-20, 0, 0),
    }
    make_clip("Leap_Slam", 36, [
        (1, crouch, (0, 0, -0.18)), (14, air_up, (0, 0, 0.28)),
        (26, slam_dn, (0, 0, -0.20)), (36, idle_p0, (0, 0, 0)),
    ])

    # 5. Attack & Attack_Melee (combo de garras duplas, 30 frames)
    atk1 = {"Spine": (14, 0, -24), "RightUpperArm": (-78, -22, 18), "RightLowerArm": (-35, 0, 0),
            "LeftUpperArm": (18, 0, -22)}
    atk2 = {"Spine": (14, 0, 24), "LeftUpperArm": (-78, 22, -18), "LeftLowerArm": (-35, 0, 0),
            "RightUpperArm": (18, 0, 22)}
    for aname in ("Attack", "Attack_Melee"):
        make_clip(aname, 30, [(1, idle_p0, None), (9, atk1, None), (19, atk2, None), (30, idle_p0, None)])

    # 6. Attack_Ranged (rajada térmica, 26 frames)
    rng_p = {
        "Spine": (-10, 0, 0), "Chest": (-8, 0, 0),
        "LeftUpperArm": (-72, 0, -12), "LeftLowerArm": (-18, 0, 0),
        "RightUpperArm": (-72, 0, 12), "RightLowerArm": (-18, 0, 0),
    }
    make_clip("Attack_Ranged", 26, [(1, idle_p0, None), (10, rng_p, None), (18, rng_p, None), (26, idle_p0, None)])

    # 7. Guard_Stance, Stagger_Core, Enrage_Roar
    grd = {
        "Spine": (12, 0, 0), "LeftUpperArm": (-62, 24, -10), "LeftLowerArm": (-68, 0, 0),
        "RightUpperArm": (-62, -24, 10), "RightLowerArm": (-68, 0, 0),
    }
    make_clip("Guard_Stance", 32, [(1, grd, (0, 0, -0.05)), (16, grd, (0, 0, -0.07)), (32, grd, (0, 0, -0.05))])

    stg = {"Spine": (-18, 0, -12), "Head": (-22, 0, 10), "LeftUpperArm": (14, 0, -32), "RightUpperArm": (14, 0, 32)}
    make_clip("Stagger_Core", 28, [(1, stg, None), (14, {"Spine": (-12, 0, 12)}, None), (28, stg, None)])

    roar = {
        "Spine": (-16, 0, 0), "Chest": (-12, 0, 0), "Head": (-26, 0, 0),
        "LeftUpperArm": (18, 0, 38), "LeftLowerArm": (-55, 0, 0),
        "RightUpperArm": (18, 0, -38), "RightLowerArm": (-55, 0, 0),
    }
    make_clip("Enrage_Roar", 36, [(1, idle_p0, None), (12, roar, None), (26, roar, None), (36, idle_p0, None)])

    _reset_pose(arm)
    bpy.ops.object.mode_set(mode="OBJECT")


def _render_pose_samples(arm: bpy.types.Object, mesh_obj: bpy.types.Object, prefix: str) -> None:
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 512, 768
    if not sc.world:
        sc.world = bpy.data.worlds.new("W")
    sc.world.color = (0.35, 0.35, 0.40)
    sun = bpy.data.objects.new("SunRig", bpy.data.lights.new("SunRig", "SUN"))
    sc.collection.objects.link(sun)
    sun.rotation_euler = (math.radians(50), 0, math.radians(25))
    sun.data.energy = 3.0
    cam = bpy.data.objects.new("CamRig", bpy.data.cameras.new("CamRig"))
    sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"; cam.data.ortho_scale = 2.4
    cam.location = Vector((0.8, -3.5, 1.1))
    cam.rotation_euler = (math.radians(90), 0, math.radians(13))

    for tag, trk_name, frame in [("rest", None, 1), ("run", "Run_Predator", 7), ("attack", "Attack_Melee", 9), ("roar", "Enrage_Roar", 18)]:
        for t in arm.animation_data.nla_tracks:
            t.mute = True
        if trk_name and trk_name in bpy.data.actions:
            arm.animation_data.action = bpy.data.actions[trk_name]
        else:
            arm.animation_data.action = None
            _reset_pose(arm)
        sc.frame_set(frame)
        bpy.context.view_layer.update()
        sc.render.filepath = f"{prefix}_{tag}.png"
        bpy.ops.render.render(write_still=True)
    arm.animation_data.action = None
    _reset_pose(arm)
    for t in arm.animation_data.nla_tracks:
        t.mute = False


def main() -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    static_glb, leeloo_glb, out_glb, preview_prefix = sys.argv[sys.argv.index("--") + 1:][:4]

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=leeloo_glb)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    arm.name = "Armature_Isabela"
    arm.data.name = "Armature_Isabela"
    for o in list(bpy.data.objects):
        if o != arm:
            bpy.data.objects.remove(o, do_unlink=True)

    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=static_glb)
    mesh_obj = next(o for o in bpy.data.objects if o not in before and o.type == "MESH")
    mesh_obj.name = "SK_Boss_Valkyrie"

    # Normaliza para 1.72m (player skin nativa; BossVisualsHelper escala para 2.15m em runtime)
    pts = [mesh_obj.matrix_world @ Vector(c) for c in mesh_obj.bound_box]
    cur_h = max(p.z for p in pts) - min(p.z for p in pts)
    s_player = 1.72 / max(cur_h, 1e-4)
    mesh_obj.scale *= s_player
    bpy.context.view_layer.update()
    pts2 = [mesh_obj.matrix_world @ Vector(c) for c in mesh_obj.bound_box]
    mesh_obj.location.z -= min(p.z for p in pts2)
    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = mesh_obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    _fit_armature_to_valkyrie(arm, mesh_obj)
    _skin_via_voxel_proxy(mesh_obj, arm)
    _build_boss_animations(arm)

    Path(out_glb).parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        use_selection=True,
        export_format="GLB",
        export_yup=True,
        export_animations=True,
        export_nla_strips=True,
        export_materials="EXPORT",
    )
    _render_pose_samples(arm, mesh_obj, preview_prefix)
    print(f"RIG_AND_ANIMATE_OK bones={len(arm.data.bones)} nla={len(arm.animation_data.nla_tracks)} -> {out_glb}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
