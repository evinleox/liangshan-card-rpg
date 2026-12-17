"""
Procedural 3D Stylized Rigged Wuxia Hero Builder for Blender 4.x / 5.x.
Builds 10 Liangshan heroes + Imperial Soldier + Cross-Server Boss, each with:
- Stylized 3D armored humanoid mesh matching our 2D ink-wash character designs
- Custom 3D signature weapon bound to Hand.R (and Hand.L for dual-wielders)
- Full 15-bone 3D Armature (Skeleton3D in Godot 4.7.2)
- 6 baked NLA 3D skeletal animations: idle, run, attack, skill, hit, die
Exports clean glTF 2.0 (.glb) files + a 3D lineup preview render.
"""
import math
import os
import sys
import bpy
from mathutils import Vector, Euler

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
OUT_DIR = argv[0] if len(argv) > 0 else os.path.abspath("assets/models/heroes")
OUT_PREVIEW = argv[1] if len(argv) > 1 else ""
os.makedirs(OUT_DIR, exist_ok=True)

# Hero specs matching our 10 2D Water Margin designs + Enemy + Boss
SPECS = [
    {"file": "hero_1001.glb", "name": "SongJiang", "scale": 1.00, "bulk": 0.96,
     "primary": (0.12, 0.28, 0.24), "secondary": (0.78, 0.60, 0.20), "accent": (0.58, 0.14, 0.12),
     "skin": (0.82, 0.64, 0.50), "hair": (0.09, 0.08, 0.08), "headgear": "scholar", "beard": True, "cape": True, "weapon": "banner"},
    {"file": "hero_1002.glb", "name": "LuZhishen", "scale": 1.12, "bulk": 1.24,
     "primary": (0.50, 0.13, 0.11), "secondary": (0.48, 0.34, 0.16), "accent": (0.76, 0.58, 0.18),
     "skin": (0.78, 0.58, 0.44), "hair": (0.10, 0.09, 0.09), "headgear": "bald_beads", "beard": True, "cape": False, "weapon": "monk_staff"},
    {"file": "hero_1003.glb", "name": "LuJunyi", "scale": 1.08, "bulk": 1.06,
     "primary": (0.84, 0.80, 0.72), "secondary": (0.82, 0.65, 0.22), "accent": (0.16, 0.40, 0.30),
     "skin": (0.85, 0.68, 0.55), "hair": (0.08, 0.08, 0.09), "headgear": "crown", "beard": False, "cape": True, "weapon": "gold_spear"},
    {"file": "hero_1004.glb", "name": "WuYong", "scale": 0.98, "bulk": 0.90,
     "primary": (0.11, 0.29, 0.31), "secondary": (0.76, 0.60, 0.22), "accent": (0.86, 0.84, 0.78),
     "skin": (0.85, 0.69, 0.56), "hair": (0.09, 0.09, 0.10), "headgear": "scholar", "beard": True, "cape": False, "weapon": "fan"},
    {"file": "hero_1005.glb", "name": "GongsunSheng", "scale": 1.02, "bulk": 0.94,
     "primary": (0.12, 0.18, 0.34), "secondary": (0.16, 0.52, 0.54), "accent": (0.74, 0.62, 0.28),
     "skin": (0.84, 0.67, 0.54), "hair": (0.08, 0.08, 0.10), "headgear": "topknot", "beard": True, "cape": True, "weapon": "tao_sword"},
    {"file": "hero_1006.glb", "name": "GuanSheng", "scale": 1.09, "bulk": 1.12,
     "primary": (0.11, 0.34, 0.21), "secondary": (0.58, 0.44, 0.18), "accent": (0.78, 0.60, 0.20),
     "skin": (0.80, 0.56, 0.44), "hair": (0.07, 0.07, 0.08), "headgear": "helm", "beard": True, "cape": True, "weapon": "guandao"},
    {"file": "hero_1007.glb", "name": "LinChong", "scale": 1.05, "bulk": 1.02,
     "primary": (0.52, 0.60, 0.68), "secondary": (0.88, 0.88, 0.90), "accent": (0.62, 0.13, 0.12),
     "skin": (0.84, 0.66, 0.53), "hair": (0.08, 0.08, 0.09), "headgear": "helm_plume", "beard": False, "cape": True, "weapon": "serpent_spear"},
    {"file": "hero_1008.glb", "name": "HuaRong", "scale": 1.00, "bulk": 0.92,
     "primary": (0.78, 0.82, 0.80), "secondary": (0.16, 0.38, 0.26), "accent": (0.78, 0.62, 0.24),
     "skin": (0.86, 0.70, 0.57), "hair": (0.09, 0.08, 0.08), "headgear": "helm_plume", "beard": False, "cape": False, "weapon": "bow"},
    {"file": "hero_1009.glb", "name": "WuSong", "scale": 1.04, "bulk": 1.04,
     "primary": (0.14, 0.15, 0.17), "secondary": (0.60, 0.13, 0.12), "accent": (0.76, 0.56, 0.20),
     "skin": (0.80, 0.62, 0.48), "hair": (0.07, 0.07, 0.08), "headgear": "headband", "beard": False, "cape": False, "weapon": "twin_sabers"},
    {"file": "hero_1010.glb", "name": "LiKui", "scale": 1.10, "bulk": 1.22,
     "primary": (0.11, 0.11, 0.13), "secondary": (0.58, 0.12, 0.10), "accent": (0.38, 0.38, 0.42),
     "skin": (0.55, 0.40, 0.30), "hair": (0.06, 0.06, 0.06), "headgear": "wild", "beard": True, "cape": False, "weapon": "twin_axes"},
    {"file": "enemy_soldier.glb", "name": "ImperialSoldier", "scale": 0.96, "bulk": 0.98,
     "primary": (0.24, 0.26, 0.30), "secondary": (0.44, 0.34, 0.22), "accent": (0.52, 0.14, 0.13),
     "skin": (0.78, 0.62, 0.49), "hair": (0.08, 0.08, 0.08), "headgear": "helm", "beard": False, "cape": False, "weapon": "halberd"},
    {"file": "boss_cross_1.glb", "name": "WorldBossWarlord", "scale": 1.38, "bulk": 1.32,
     "primary": (0.09, 0.09, 0.11), "secondary": (0.78, 0.56, 0.14), "accent": (0.68, 0.10, 0.10),
     "skin": (0.72, 0.56, 0.44), "hair": (0.06, 0.06, 0.06), "headgear": "horned_helm", "beard": True, "cape": True, "weapon": "boss_halberd"},
]

def make_mat(name, color, roughness=0.65, metallic=0.0):
    m = bpy.data.materials.new(name=name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    return m

def add_part(kind, name, loc, scale, mat, bone_name, arm_obj, rot=(0, 0, 0), verts=10):
    if kind == "box":
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    elif kind == "cyl":
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=0.5, depth=1.0, location=loc, rotation=rot)
    elif kind == "sphere":
        bpy.ops.mesh.primitive_uv_sphere_add(segments=verts, ring_count=8, radius=0.5, location=loc, rotation=rot)
    elif kind == "cone":
        bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=0.5, radius2=0.05, depth=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.data.materials.append(mat)
    # Assign 100% weight to target bone
    vg = obj.vertex_groups.new(name=bone_name)
    vg.add([v.index for v in obj.data.vertices], 1.0, "REPLACE")
    mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    obj.parent = arm_obj
    return obj

def build_armature(name, s, b):
    arm_data = bpy.data.armatures.new(name + "_ArmData")
    arm_obj = bpy.data.objects.new(name + "_Armature", arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    eb = arm_data.edit_bones
    def bone(bname, head, tail, parent=None, connect=False):
        bn = eb.new(bname)
        bn.head = Vector(head) * s
        bn.tail = Vector(tail) * s
        if parent:
            bn.parent = eb[parent]
            bn.use_connect = connect
        return bn

    # Facing +Y in Blender -> exports facing -Z/+Z cleanly in Godot (we rotate model +Z forward via root)
    bone("Root",       (0, 0, 0.00), (0, 0, 0.20))
    bone("Pelvis",     (0, 0, 0.90), (0, 0, 1.05), "Root")
    bone("Spine",      (0, 0, 1.05), (0, 0, 1.28), "Pelvis", True)
    bone("Chest",      (0, 0, 1.28), (0, 0, 1.50), "Spine", True)
    bone("Head",       (0, 0, 1.50), (0, 0, 1.82), "Chest", True)

    sh_x = 0.25 * b
    bone("UpperArm.L", (-sh_x, 0, 1.44), (-sh_x - 0.12, 0, 1.16), "Chest")
    bone("LowerArm.L", (-sh_x - 0.12, 0, 1.16), (-sh_x - 0.16, 0.10, 0.92), "UpperArm.L", True)
    bone("Hand.L",     (-sh_x - 0.16, 0.10, 0.92), (-sh_x - 0.18, 0.22, 0.88), "LowerArm.L", True)

    bone("UpperArm.R", ( sh_x, 0, 1.44), ( sh_x + 0.12, 0, 1.16), "Chest")
    bone("LowerArm.R", ( sh_x + 0.12, 0, 1.16), ( sh_x + 0.16, 0.10, 0.92), "UpperArm.R", True)
    bone("Hand.R",     ( sh_x + 0.16, 0.10, 0.92), ( sh_x + 0.18, 0.22, 0.88), "LowerArm.R", True)

    hip_x = 0.12 * b
    bone("Thigh.L",    (-hip_x, 0, 0.88), (-hip_x, 0, 0.46), "Pelvis")
    bone("Shin.L",     (-hip_x, 0, 0.46), (-hip_x, 0, 0.04), "Thigh.L", True)
    bone("Thigh.R",    ( hip_x, 0, 0.88), ( hip_x, 0, 0.46), "Pelvis")
    bone("Shin.R",     ( hip_x, 0, 0.46), ( hip_x, 0, 0.04), "Thigh.R", True)

    bone("Cape",       (0, -0.15, 1.42), (0, -0.28, 0.42), "Chest")

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj

def build_weapon(wtype, arm_obj, s, b, m_metal, m_gold, m_wood, m_accent):
    hx = (0.25 * b + 0.18) * s
    hy = 0.22 * s
    hz = 0.88 * s
    lhx = -hx

    if wtype in ("serpent_spear", "gold_spear", "halberd", "boss_halberd"):
        length = 2.35 * s if wtype != "boss_halberd" else 2.75 * s
        shaft_mat = m_gold if wtype == "gold_spear" else m_wood
        add_part("cyl", "Weapon_Shaft", (hx, hy + 0.12 * s, hz + 0.35 * s), (0.045 * s, 0.045 * s, length), shaft_mat, "Hand.R", arm_obj, rot=(0.25, 0, 0))
        tip_mat = m_gold if wtype in ("gold_spear", "boss_halberd") else m_metal
        add_part("cone", "Weapon_Tip", (hx, hy + 0.44 * s, hz + 1.58 * s), (0.12 * s, 0.05 * s, 0.46 * s), tip_mat, "Hand.R", arm_obj, rot=(0.25, 0, 0), verts=6)
        add_part("sphere", "Weapon_Tassel", (hx, hy + 0.34 * s, hz + 1.24 * s), (0.13 * s, 0.13 * s, 0.18 * s), m_accent, "Hand.R", arm_obj)
        if "halberd" in wtype:
            add_part("box", "Weapon_SideBlade", (hx + 0.14 * s, hy + 0.40 * s, hz + 1.38 * s), (0.28 * s, 0.03 * s, 0.34 * s), tip_mat, "Hand.R", arm_obj, rot=(0.25, 0.18, 0))
    elif wtype == "guandao":
        add_part("cyl", "Weapon_Shaft", (hx, hy + 0.10 * s, hz + 0.30 * s), (0.055 * s, 0.055 * s, 2.20 * s), m_wood, "Hand.R", arm_obj, rot=(0.22, 0, 0))
        add_part("box", "Weapon_Blade", (hx + 0.08 * s, hy + 0.38 * s, hz + 1.48 * s), (0.24 * s, 0.04 * s, 0.72 * s), m_metal, "Hand.R", arm_obj, rot=(0.22, -0.12, 0))
        add_part("sphere", "Weapon_Collar", (hx, hy + 0.28 * s, hz + 1.08 * s), (0.14 * s, 0.14 * s, 0.16 * s), m_gold, "Hand.R", arm_obj)
    elif wtype == "monk_staff":
        add_part("cyl", "Weapon_Staff", (hx, hy + 0.10 * s, hz + 0.25 * s), (0.065 * s, 0.065 * s, 2.25 * s), m_metal, "Hand.R", arm_obj, rot=(0.18, 0, 0))
        add_part("box", "Weapon_Spade", (hx, hy + 0.32 * s, hz + 1.42 * s), (0.28 * s, 0.05 * s, 0.26 * s), m_metal, "Hand.R", arm_obj, rot=(0.18, 0, 0))
        add_part("cyl", "Weapon_Crescent", (hx, hy - 0.10 * s, hz - 0.82 * s), (0.24 * s, 0.24 * s, 0.05 * s), m_gold, "Hand.R", arm_obj, rot=(1.57, 0, 0))
    elif wtype == "banner":
        add_part("cyl", "Banner_Pole", (hx, hy + 0.08 * s, hz + 0.45 * s), (0.05 * s, 0.05 * s, 2.40 * s), m_gold, "Hand.R", arm_obj, rot=(0.15, 0, 0))
        add_part("box", "Banner_Cloth", (hx, hy - 0.22 * s, hz + 1.25 * s), (0.04 * s, 0.72 * s, 0.92 * s), m_gold, "Hand.R", arm_obj, rot=(0.15, 0, 0))
        add_part("box", "Banner_Trim", (hx, hy - 0.22 * s, hz + 0.78 * s), (0.05 * s, 0.74 * s, 0.12 * s), m_accent, "Hand.R", arm_obj, rot=(0.15, 0, 0))
    elif wtype == "fan":
        add_part("cone", "Fan_Body", (hx, hy + 0.24 * s, hz + 0.16 * s), (0.48 * s, 0.05 * s, 0.46 * s), m_accent, "Hand.R", arm_obj, rot=(1.3, 0, 0), verts=8)
        add_part("cyl", "Fan_Handle", (hx, hy + 0.04 * s, hz + 0.02 * s), (0.05 * s, 0.05 * s, 0.22 * s), m_gold, "Hand.R", arm_obj, rot=(1.3, 0, 0))
    elif wtype == "tao_sword":
        add_part("cyl", "Sword_Grip", (hx, hy + 0.08 * s, hz), (0.045 * s, 0.045 * s, 0.24 * s), m_gold, "Hand.R", arm_obj, rot=(1.1, 0, 0))
        add_part("box", "Sword_Guard", (hx, hy + 0.20 * s, hz + 0.06 * s), (0.20 * s, 0.05 * s, 0.07 * s), m_gold, "Hand.R", arm_obj, rot=(1.1, 0, 0))
        add_part("box", "Sword_Blade", (hx, hy + 0.65 * s, hz + 0.30 * s), (0.07 * s, 0.025 * s, 1.05 * s), m_metal, "Hand.R", arm_obj, rot=(1.1, 0, 0))
    elif wtype == "bow":
        add_part("cyl", "Bow_Arc", (lhx, hy + 0.28 * s, hz + 0.15 * s), (0.05 * s, 0.18 * s, 1.35 * s), m_gold, "Hand.L", arm_obj, rot=(0.15, 0, 0))
        add_part("cyl", "Arrow", (hx, hy + 0.35 * s, hz + 0.18 * s), (0.025 * s, 0.025 * s, 0.95 * s), m_metal, "Hand.R", arm_obj, rot=(1.57, 0, 0))
    elif wtype == "twin_sabers":
        for side_x, bname in ((hx, "Hand.R"), (lhx, "Hand.L")):
            add_part("box", f"Saber_{bname}", (side_x, hy + 0.42 * s, hz + 0.15 * s), (0.05 * s, 0.11 * s, 0.88 * s), m_metal, bname, arm_obj, rot=(1.2, 0, 0))
            add_part("sphere", f"SaberGuard_{bname}", (side_x, hy + 0.06 * s, hz + 0.02 * s), (0.11 * s, 0.11 * s, 0.11 * s), m_gold, bname, arm_obj)
    elif wtype == "twin_axes":
        for side_x, bname in ((hx, "Hand.R"), (lhx, "Hand.L")):
            add_part("cyl", f"AxeShaft_{bname}", (side_x, hy + 0.25 * s, hz + 0.08 * s), (0.055 * s, 0.055 * s, 0.88 * s), m_wood, bname, arm_obj, rot=(1.15, 0, 0))
            add_part("box", f"AxeHead_{bname}", (side_x, hy + 0.56 * s, hz + 0.22 * s), (0.06 * s, 0.36 * s, 0.34 * s), m_metal, bname, arm_obj, rot=(1.15, 0, 0))

def add_animations(arm_obj):
    """Creates 6 real 3D skeletal keyframe animations pushed to NLA tracks for glTF export."""
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    pb = arm_obj.pose.bones
    for b in pb:
        b.rotation_mode = "XYZ"

    def clear_pose():
        for b in pb:
            b.location = (0, 0, 0)
            b.rotation_euler = (0, 0, 0)

    def key(bname, frame, rot=(0, 0, 0), loc=None):
        b = pb[bname]
        b.rotation_euler = Euler(rot, "XYZ")
        b.keyframe_insert(data_path="rotation_euler", frame=frame)
        if loc is not None:
            b.location = Vector(loc)
            b.keyframe_insert(data_path="location", frame=frame)

    def save_clip(clip_name, end_frame, build_fn):
        clear_pose()
        act = bpy.data.actions.new(name=clip_name)
        arm_obj.animation_data_create()
        arm_obj.animation_data.action = act
        build_fn()
        track = arm_obj.animation_data.nla_tracks.new()
        track.name = clip_name
        strip = track.strips.new(clip_name, 1, act)
        strip.action_frame_start = 1
        strip.action_frame_end = end_frame
        arm_obj.animation_data.action = None

    # 1. idle (40 frames loop)
    def anim_idle():
        for f, k in [(1, 0.0), (20, 1.0), (40, 0.0)]:
            key("Pelvis", f, (0.02 * k, 0, 0), (0, 0, -0.02 * k))
            key("Chest", f, (-0.05 * k, 0, 0.03 * k))
            key("Head", f, (0.04 * k, 0, -0.05 * k))
            key("UpperArm.R", f, (0.28 + 0.08 * k, 0, -0.10))
            key("LowerArm.R", f, (0.35 + 0.06 * k, 0, 0))
            key("UpperArm.L", f, (0.18 - 0.06 * k, 0, 0.12))
            key("LowerArm.L", f, (0.28, 0, 0))
            key("Cape", f, (0.12 + 0.10 * k, 0, 0))

    # 2. run (20 frames loop — dynamic combat sprint!)
    def anim_run():
        for f, sgn in [(1, 1.0), (6, 0.0), (11, -1.0), (16, 0.0), (20, 1.0)]:
            bob = 0.06 if sgn == 0.0 else -0.04
            key("Pelvis", f, (0.22, 0, 0.08 * sgn), (0, 0, bob))
            key("Chest", f, (0.16, 0, -0.10 * sgn))
            key("Head", f, (-0.18, 0, 0))
            key("Thigh.L", f, (0.72 * sgn, 0, 0))
            key("Shin.L", f, (-0.75 if sgn < 0 else -0.12, 0, 0))
            key("Thigh.R", f, (-0.72 * sgn, 0, 0))
            key("Shin.R", f, (-0.75 if sgn > 0 else -0.12, 0, 0))
            key("UpperArm.L", f, (-0.55 * sgn + 0.25, 0, 0.12))
            key("LowerArm.L", f, (0.55, 0, 0))
            key("UpperArm.R", f, (0.55 * sgn + 0.25, 0, -0.12))
            key("LowerArm.R", f, (0.55, 0, 0))
            key("Cape", f, (0.55 + 0.12 * abs(sgn), 0, 0))

    # 3. attack (26 frames — real windup -> torso twist -> heavy weapon slash -> recovery!)
    def anim_attack():
        # Frame 1: ready
        key("Pelvis", 1, (0, 0, 0), (0, 0, 0))
        key("Chest", 1, (0, 0, 0))
        key("UpperArm.R", 1, (0.3, 0, -0.1))
        key("LowerArm.R", 1, (0.35, 0, 0))
        key("UpperArm.L", 1, (0.2, 0, 0.1))
        # Frame 8: dramatic windup coil back
        key("Pelvis", 8, (-0.10, 0, -0.35), (0, -0.10, -0.05))
        key("Chest", 8, (-0.15, 0, -0.45))
        key("UpperArm.R", 8, (1.85, 0.25, -0.35))
        key("LowerArm.R", 8, (0.45, 0, 0))
        key("UpperArm.L", 8, (0.75, 0, 0.35))
        key("Cape", 8, (0.35, 0, 0))
        # Frame 14: explosive forward slash!
        key("Pelvis", 14, (0.24, 0, 0.42), (0, 0.22, -0.08))
        key("Chest", 14, (0.28, 0, 0.55))
        key("UpperArm.R", 14, (-0.35, -0.20, 0.45))
        key("LowerArm.R", 14, (0.15, 0, 0))
        key("UpperArm.L", 14, (-0.30, 0, 0.25))
        key("Cape", 14, (0.78, 0, 0))
        # Frame 26: return to guard
        key("Pelvis", 26, (0, 0, 0), (0, 0, 0))
        key("Chest", 26, (0, 0, 0))
        key("UpperArm.R", 26, (0.3, 0, -0.1))
        key("LowerArm.R", 26, (0.35, 0, 0))
        key("UpperArm.L", 26, (0.2, 0, 0.1))
        key("Cape", 26, (0.12, 0, 0))

    # 4. skill (36 frames — crouch power-up -> leap skyward raise weapon -> devastating slam!)
    def anim_skill():
        key("Pelvis", 1, (0, 0, 0), (0, 0, 0))
        key("Chest", 1, (0, 0, 0))
        key("UpperArm.R", 1, (0.3, 0, -0.1))
        key("UpperArm.L", 1, (0.2, 0, 0.1))
        # Frame 10: power crouch
        key("Pelvis", 10, (0.25, 0, 0), (0, -0.08, -0.22))
        key("Thigh.L", 10, (0.55, 0, 0)); key("Shin.L", 10, (-0.85, 0, 0))
        key("Thigh.R", 10, (0.55, 0, 0)); key("Shin.R", 10, (-0.85, 0, 0))
        key("UpperArm.R", 10, (0.65, 0, -0.55))
        key("UpperArm.L", 10, (0.65, 0, 0.55))
        # Frame 18: dramatic leap & raise weapon high!
        key("Pelvis", 18, (-0.18, 0, -0.25), (0, 0.12, 0.42))
        key("Chest", 18, (-0.25, 0, -0.25))
        key("Thigh.L", 18, (-0.30, 0, 0)); key("Shin.L", 18, (-0.45, 0, 0))
        key("Thigh.R", 18, (0.35, 0, 0)); key("Shin.R", 18, (-0.55, 0, 0))
        key("UpperArm.R", 18, (2.35, 0, -0.15))
        key("UpperArm.L", 18, (2.05, 0, 0.25))
        key("Cape", 18, (0.90, 0, 0))
        # Frame 24: slam release!
        key("Pelvis", 24, (0.32, 0, 0.40), (0, 0.28, -0.12))
        key("Chest", 24, (0.35, 0, 0.50))
        key("Thigh.L", 24, (0.35, 0, 0)); key("Shin.L", 24, (-0.45, 0, 0))
        key("Thigh.R", 24, (-0.25, 0, 0)); key("Shin.R", 24, (-0.20, 0, 0))
        key("UpperArm.R", 24, (-0.45, 0, 0.40))
        key("UpperArm.L", 24, (-0.35, 0, 0.45))
        key("Cape", 24, (0.65, 0, 0))
        # Frame 36: recover
        key("Pelvis", 36, (0, 0, 0), (0, 0, 0))
        key("Chest", 36, (0, 0, 0))
        key("Thigh.L", 36, (0, 0, 0)); key("Shin.L", 36, (0, 0, 0))
        key("Thigh.R", 36, (0, 0, 0)); key("Shin.R", 36, (0, 0, 0))
        key("UpperArm.R", 36, (0.3, 0, -0.1))
        key("UpperArm.L", 36, (0.2, 0, 0.1))
        key("Cape", 36, (0.12, 0, 0))

    # 5. hit (14 frames — recoil flinch)
    def anim_hit():
        key("Pelvis", 1, (0, 0, 0), (0, 0, 0))
        key("Chest", 1, (0, 0, 0))
        key("Head", 1, (0, 0, 0))
        key("Pelvis", 5, (-0.25, 0, 0.12), (0, -0.22, -0.05))
        key("Chest", 5, (-0.32, 0, 0.18))
        key("Head", 5, (-0.35, 0, 0))
        key("UpperArm.R", 5, (-0.40, 0, -0.55))
        key("UpperArm.L", 5, (-0.40, 0, 0.55))
        key("Pelvis", 14, (0, 0, 0), (0, 0, 0))
        key("Chest", 14, (0, 0, 0))
        key("Head", 14, (0, 0, 0))
        key("UpperArm.R", 14, (0.3, 0, -0.1))
        key("UpperArm.L", 14, (0.2, 0, 0.1))

    # 6. die (24 frames — collapse backward flat)
    def anim_die():
        key("Pelvis", 1, (0, 0, 0), (0, 0, 0))
        key("Chest", 1, (0, 0, 0))
        key("Pelvis", 10, (-0.55, 0, 0.10), (0, -0.25, -0.35))
        key("Thigh.L", 10, (0.65, 0, 0)); key("Shin.L", 10, (-1.1, 0, 0))
        key("Thigh.R", 10, (0.45, 0, 0)); key("Shin.R", 10, (-0.8, 0, 0))
        key("Pelvis", 24, (-1.52, 0, 0.15), (0, -0.75, -0.78))
        key("Chest", 24, (-0.15, 0, 0))
        key("UpperArm.R", 24, (-0.4, 0, -0.85))
        key("UpperArm.L", 24, (-0.4, 0, 0.85))
        key("Thigh.L", 24, (0.15, 0, 0)); key("Shin.L", 24, (-0.15, 0, 0))
        key("Thigh.R", 24, (0.10, 0, 0)); key("Shin.R", 24, (-0.10, 0, 0))

    save_clip("idle", 40, anim_idle)
    save_clip("run", 20, anim_run)
    save_clip("attack", 26, anim_attack)
    save_clip("skill", 36, anim_skill)
    save_clip("hit", 14, anim_hit)
    save_clip("die", 24, anim_die)
    bpy.ops.object.mode_set(mode="OBJECT")

def build_character(spec):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = spec["scale"]
    b = spec["bulk"]

    m_pri = make_mat("Mat_Primary", spec["primary"], roughness=0.58, metallic=0.15)
    m_sec = make_mat("Mat_Secondary", spec["secondary"], roughness=0.42, metallic=0.55)
    m_acc = make_mat("Mat_Accent", spec["accent"], roughness=0.72, metallic=0.05)
    m_skin = make_mat("Mat_Skin", spec["skin"], roughness=0.78)
    m_hair = make_mat("Mat_Hair", spec["hair"], roughness=0.82)
    m_metal = make_mat("Mat_Steel", (0.76, 0.79, 0.84), roughness=0.26, metallic=0.90)
    m_gold = make_mat("Mat_Gold", (0.82, 0.64, 0.20), roughness=0.28, metallic=0.85)
    m_wood = make_mat("Mat_Wood", (0.26, 0.14, 0.08), roughness=0.72)
    m_boot = make_mat("Mat_Boot", (0.12, 0.10, 0.09), roughness=0.75)

    arm = build_armature(spec["name"], s, b)

    # Torso, armored chestplate, belt sash, skirt armor
    add_part("box", "Pelvis_Armor", (0, 0, 0.94 * s), (0.38 * b * s, 0.24 * b * s, 0.24 * s), m_pri, "Pelvis", arm)
    add_part("box", "Belt_Sash", (0, 0, 1.02 * s), (0.42 * b * s, 0.27 * b * s, 0.10 * s), m_acc, "Pelvis", arm)
    add_part("sphere", "Belt_Buckle", (0, 0.14 * b * s, 1.02 * s), (0.14 * s, 0.08 * s, 0.12 * s), m_gold, "Pelvis", arm)
    add_part("box", "Tasset_Front", (0, 0.11 * b * s, 0.74 * s), (0.28 * b * s, 0.06 * s, 0.34 * s), m_sec, "Pelvis", arm)
    add_part("box", "Chest_Armor", (0, 0, 1.30 * s), (0.46 * b * s, 0.28 * b * s, 0.42 * s), m_pri, "Chest", arm)
    add_part("box", "Chest_Plate", (0, 0.12 * b * s, 1.32 * s), (0.34 * b * s, 0.08 * s, 0.30 * s), m_sec, "Chest", arm)

    # Shoulder pauldrons + articulated arms
    sh_x = 0.26 * b * s
    for side, bn_u, bn_l, bn_h in ((-1, "UpperArm.L", "LowerArm.L", "Hand.L"), (1, "UpperArm.R", "LowerArm.R", "Hand.R")):
        add_part("sphere", f"Pauldron_{bn_u}", (side * (sh_x + 0.03 * s), 0, 1.44 * s), (0.22 * b * s, 0.22 * b * s, 0.18 * s), m_sec, "Chest", arm)
        add_part("cyl", f"UArm_{bn_u}", (side * (sh_x + 0.06 * s), 0, 1.30 * s), (0.14 * b * s, 0.14 * b * s, 0.30 * s), m_pri, bn_u, arm, rot=(0, -side * 0.35, 0))
        add_part("cyl", f"LArm_{bn_l}", (side * (sh_x + 0.14 * s), 0.05 * s, 1.04 * s), (0.12 * b * s, 0.12 * b * s, 0.28 * s), m_sec, bn_l, arm, rot=(0.35, -side * 0.15, 0))
        add_part("sphere", f"Fist_{bn_h}", (side * (sh_x + 0.17 * s), 0.16 * s, 0.90 * s), (0.12 * s, 0.12 * s, 0.12 * s), m_skin, bn_h, arm)

    # Articulated legs + armored war boots
    hip_x = 0.12 * b * s
    for side, bn_t, bn_s in ((-1, "Thigh.L", "Shin.L"), (1, "Thigh.R", "Shin.R")):
        add_part("cyl", f"Thigh_{bn_t}", (side * hip_x, 0, 0.67 * s), (0.17 * b * s, 0.17 * b * s, 0.44 * s), m_pri, bn_t, arm)
        add_part("cyl", f"Shin_{bn_s}", (side * hip_x, 0, 0.26 * s), (0.14 * b * s, 0.15 * b * s, 0.42 * s), m_boot, bn_s, arm)
        add_part("box", f"Foot_{bn_s}", (side * hip_x, 0.06 * s, 0.06 * s), (0.14 * s, 0.26 * s, 0.12 * s), m_boot, bn_s, arm)

    # Head + face + headgear + beard
    add_part("sphere", "Head_Mesh", (0, 0, 1.66 * s), (0.28 * s, 0.28 * s, 0.31 * s), m_skin, "Head", arm, verts=14)
    hg = spec["headgear"]
    if hg == "scholar":
        add_part("box", "Hat_Base", (0, -0.01 * s, 1.82 * s), (0.26 * s, 0.28 * s, 0.14 * s), m_hair, "Head", arm)
        add_part("box", "Hat_Wing", (0, -0.02 * s, 1.80 * s), (0.56 * s, 0.06 * s, 0.05 * s), m_gold, "Head", arm)
    elif hg == "bald_beads":
        for i in range(8):
            ang = i * TAU / 8.0
            add_part("sphere", f"Bead_{i}", (math.cos(ang) * 0.17 * s, math.sin(ang) * 0.14 * s + 0.03 * s, 1.48 * s), (0.075 * s, 0.075 * s, 0.075 * s), m_wood, "Chest", arm)
    elif hg in ("helm", "helm_plume", "horned_helm"):
        add_part("sphere", "Helm_Dome", (0, -0.01 * s, 1.73 * s), (0.32 * s, 0.32 * s, 0.22 * s), m_sec, "Head", arm)
        add_part("cone", "Helm_Spike", (0, 0, 1.90 * s), (0.07 * s, 0.07 * s, 0.18 * s), m_gold, "Head", arm)
        if hg == "helm_plume":
            add_part("cone", "Helm_Plume", (0, -0.10 * s, 1.96 * s), (0.08 * s, 0.18 * s, 0.26 * s), m_acc, "Head", arm, rot=(-0.55, 0, 0))
        if hg == "horned_helm":
            for sx in (-1, 1):
                add_part("cone", f"Boss_Horn_{sx}", (sx * 0.22 * s, 0.02 * s, 1.86 * s), (0.08 * s, 0.08 * s, 0.30 * s), m_gold, "Head", arm, rot=(0, -sx * 0.65, 0))
    elif hg == "crown":
        add_part("sphere", "Hair_Back", (0, -0.04 * s, 1.70 * s), (0.29 * s, 0.28 * s, 0.28 * s), m_hair, "Head", arm)
        add_part("cyl", "Crown", (0, 0, 1.86 * s), (0.14 * s, 0.14 * s, 0.14 * s), m_gold, "Head", arm)
    elif hg == "topknot":
        add_part("sphere", "Hair_Cap", (0, -0.03 * s, 1.70 * s), (0.29 * s, 0.28 * s, 0.27 * s), m_hair, "Head", arm)
        add_part("sphere", "Topknot", (0, -0.02 * s, 1.88 * s), (0.12 * s, 0.12 * s, 0.14 * s), m_hair, "Head", arm)
        add_part("cyl", "Hairpin", (0, -0.02 * s, 1.88 * s), (0.24 * s, 0.03 * s, 0.03 * s), m_gold, "Head", arm, rot=(0, 1.57, 0))
    elif hg == "headband":
        add_part("sphere", "Hair_Wild", (0, -0.04 * s, 1.69 * s), (0.31 * s, 0.30 * s, 0.30 * s), m_hair, "Head", arm)
        add_part("cyl", "Headband", (0, 0, 1.73 * s), (0.31 * s, 0.31 * s, 0.05 * s), m_gold, "Head", arm)
    elif hg == "wild":
        add_part("sphere", "Hair_Wild", (0, -0.03 * s, 1.70 * s), (0.34 * s, 0.32 * s, 0.32 * s), m_hair, "Head", arm)

    if spec["beard"]:
        add_part("cone", "Beard", (0, 0.13 * s, 1.50 * s), (0.16 * s, 0.08 * s, 0.22 * s), m_hair, "Head", arm, rot=(math.pi, 0, 0))

    if spec["cape"]:
        add_part("box", "Cape_Mesh", (0, -0.21 * b * s, 0.96 * s), (0.48 * b * s, 0.04 * s, 0.96 * s), m_acc, "Cape", arm, rot=(0.14, 0, 0))

    # Signature 3D weapon
    build_weapon(spec["weapon"], arm, s, b, m_metal, m_gold, m_wood, m_acc)

    # Bake 6 skeletal animations
    add_animations(arm)

    # Export GLB
    out_path = os.path.join(OUT_DIR, spec["file"])
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_yup=True,
        export_animations=True,
        export_nla_strips=True,
        export_materials="EXPORT",
    )
    print(f"[OK] Exported rigged 3D hero -> {out_path}")

TAU = math.tau

for sp in SPECS:
    build_character(sp)

# Render a clean 5-hero 3D lineup preview (Lu Zhishen, Lin Chong, Song Jiang, Gongsun Sheng, Hua Rong + Boss)
if OUT_PREVIEW:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    lineup = ["hero_1002.glb", "hero_1007.glb", "hero_1001.glb", "hero_1005.glb", "hero_1008.glb", "boss_cross_1.glb"]
    xs = [-4.2, -2.5, -0.8, 0.9, 2.5, 4.6]
    for fname, x in zip(lineup, xs):
        bpy.ops.import_scene.gltf(filepath=os.path.join(OUT_DIR, fname))
        for obj in bpy.context.selected_objects:
            if obj.parent is None:
                obj.location = (x, 0, 0)
                if fname == "boss_cross_1.glb":
                    obj.rotation_euler = (0, 0, -0.35)
                else:
                    obj.rotation_euler = (0, 0, 0.25)

    bpy.ops.mesh.primitive_plane_add(size=24, location=(0, 0, 0))
    fl = bpy.context.active_object
    fl.data.materials.append(make_mat("StageFloor", (0.16, 0.18, 0.21), roughness=0.85))

    bpy.ops.object.camera_add(location=(0.2, -9.8, 3.2), rotation=(math.radians(77), 0, 0))
    cam = bpy.context.active_object
    cam.data.lens = 42
    scene.camera = cam

    bpy.ops.object.light_add(type="SUN", location=(6, -8, 10), rotation=(math.radians(52), math.radians(15), math.radians(28)))
    sun = bpy.context.active_object
    sun.data.energy = 3.2
    sun.data.color = (1.0, 0.88, 0.72)

    bpy.ops.object.light_add(type="AREA", location=(-6, -4, 6), rotation=(math.radians(60), 0, math.radians(-35)))
    fill = bpy.context.active_object
    fill.data.energy = 180
    fill.data.size = 6
    fill.data.color = (0.65, 0.80, 1.0)

    world = bpy.data.worlds.new("PreviewWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.09, 0.11, 0.15, 1.0)
        bg.inputs["Strength"].default_value = 0.75

    engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in engines else "CYCLES"
    if scene.render.engine == "CYCLES":
        scene.cycles.samples = 24
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.filepath = OUT_PREVIEW
    bpy.ops.render.render(write_still=True)
    print(f"[OK] Rendered 3D hero lineup preview -> {OUT_PREVIEW}")
