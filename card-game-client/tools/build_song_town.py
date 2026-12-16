"""
Production-Grade Song-Dynasty 2.5D Mountain Town (梁山聚义精模主城) Builder for Blender 4.x / 5.x.
Features:
- True concave sweeping Song-dynasty roofs (反宇飞檐) with upturned flying corners, 3D hip ridges,
  eaves rafters (椽子), dougong timber brackets (斗拱), and sculpted ridge finials (鸱吻).
- Embedded painterly PBR textures (Song roof tiles, plaster + carved lattice windows, lacquered crimson wood,
  slate flagstones) with clean UVs & normal/bump detail.
- Rich street props: arched stone bridge with carved balustrades, Juyi Hall terrace with carved railings,
  Shop stall (crates, porcelain vases, awning), Tavern (tables, benches, wine jars, pennant),
  3D Arena Ranking Board pavilion with weapon racks, Cross-Server Boss War Drum stage, and organic Song pines.
- Exports glTF 2.0 (.glb) with embedded textures + 8 exact Empty anchors for Godot 4.7.2.
"""
import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector, Euler

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
OUT_GLB = argv[0] if len(argv) > 0 else os.path.abspath("assets/models/song_town.glb")
OUT_PREVIEW = argv[1] if len(argv) > 1 else ""
TEX_DIR = argv[2] if len(argv) > 2 else os.path.abspath("assets/art/textures")

os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# ---------------- Textured PBR Materials ----------------
def load_image_safe(filename):
    path = os.path.join(TEX_DIR, filename)
    if os.path.exists(path):
        img = bpy.data.images.load(path, check_existing=True)
        img.pack()
        return img
    return None

def make_pbr_mat(name, base_color, tex_file=None, uv_scale=(1.0, 1.0), roughness=0.75, metallic=0.0,
                 bump_strength=0.18, tint=None, emission=None, emission_strength=0.0):
    m = bpy.data.materials.new(name=name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*base_color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic

    img = load_image_safe(tex_file) if tex_file else None
    if img:
        tc = nt.nodes.new("ShaderNodeTexCoord")
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (uv_scale[0], uv_scale[1], 1.0)
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tc.outputs["UV"], mp.inputs["Vector"])
        nt.links.new(mp.outputs["Vector"], tex.inputs["Vector"])

        if tint is not None:
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 0.55
            mix.inputs[7].default_value = (*tint, 1.0)
            nt.links.new(tex.outputs["Color"], mix.inputs[6])
            nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
        else:
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

        if bump_strength > 0:
            bump = nt.nodes.new("ShaderNodeBump")
            bump.inputs["Strength"].default_value = bump_strength
            bump.inputs["Distance"].default_value = 0.04
            nt.links.new(tex.outputs["Color"], bump.inputs["Height"])
            nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])

    if emission is not None and emission_strength > 0:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = emission_strength
    return m

M_GROUND = make_pbr_mat("Mat_StoneGround", (0.15, 0.17, 0.19), "arena_floor.jpg", (8.0, 6.5), roughness=0.90, bump_strength=0.22, tint=(0.65, 0.70, 0.74))
M_ROAD = make_pbr_mat("Mat_RoadStone", (0.30, 0.31, 0.30), "arena_floor.jpg", (5.5, 5.5), roughness=0.84, bump_strength=0.20, tint=(0.95, 0.93, 0.88))
M_PLAZA = make_pbr_mat("Mat_PlazaStone", (0.36, 0.34, 0.31), "arena_floor.jpg", (3.2, 2.8), roughness=0.80, bump_strength=0.18, tint=(1.0, 0.96, 0.90))
M_STONE_TRIM = make_pbr_mat("Mat_StoneTrim", (0.44, 0.42, 0.38), "arena_floor.jpg", (2.0, 2.0), roughness=0.85, bump_strength=0.15, tint=(1.0, 0.98, 0.92))
M_WALL = make_pbr_mat("Mat_SongWall", (0.78, 0.74, 0.66), "song_wall.jpg", (1.0, 1.0), roughness=0.86, bump_strength=0.14)
M_PLASTER = make_pbr_mat("Mat_PlasterPlain", (0.76, 0.72, 0.63), roughness=0.90)
M_CRIMSON = make_pbr_mat("Mat_CrimsonWood", (0.48, 0.11, 0.10), "song_wood.jpg", (2.0, 2.0), roughness=0.52, bump_strength=0.12)
M_DARKWOOD = make_pbr_mat("Mat_DarkWood", (0.18, 0.11, 0.07), "song_wood.jpg", (2.0, 2.0), roughness=0.72, bump_strength=0.14, tint=(0.45, 0.38, 0.32))
M_ROOF = make_pbr_mat("Mat_SongRoof", (0.17, 0.22, 0.27), "song_roof.jpg", (3.0, 2.2), roughness=0.58, bump_strength=0.28)
M_GOLD = make_pbr_mat("Mat_GoldTrim", (0.82, 0.65, 0.22), roughness=0.30, metallic=0.82)
M_LANTERN = make_pbr_mat("Mat_LanternGlow", (1.0, 0.72, 0.28), roughness=0.35, emission=(1.0, 0.60, 0.16), emission_strength=3.2)
M_BANNER = make_pbr_mat("Mat_BannerRed", (0.64, 0.11, 0.10), roughness=0.84)
M_BANNER_GOLD = make_pbr_mat("Mat_BannerGold", (0.80, 0.62, 0.20), roughness=0.78)
M_PINE = make_pbr_mat("Mat_PineFoliage", (0.11, 0.25, 0.15), roughness=0.86)
M_PINE_LIGHT = make_pbr_mat("Mat_PineLight", (0.16, 0.32, 0.19), roughness=0.84)
M_WATER = make_pbr_mat("Mat_Water", (0.08, 0.26, 0.31), roughness=0.12, metallic=0.15)
M_BOARD = make_pbr_mat("Mat_BoardFace", (0.07, 0.09, 0.12), roughness=0.45)
M_PORCELAIN = make_pbr_mat("Mat_Porcelain", (0.82, 0.86, 0.90), roughness=0.20, metallic=0.05)
M_STEEL = make_pbr_mat("Mat_Steel", (0.72, 0.75, 0.79), roughness=0.25, metallic=0.90)

# ---------------- Geometry Helpers ----------------
def add_box(name, loc, scale, mat, rot=(0, 0, 0), parent=None, uv_box=False):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    obj.data.materials.append(mat)
    if uv_box:
        # Scale UVs proportionally to world dimensions for clean tiling
        me = obj.data
        if me.uv_layers.active:
            uv = me.uv_layers.active.data
            for poly in me.polygons:
                n = poly.normal
                for li in poly.loop_indices:
                    v = me.vertices[me.loops[li].vertex_index].co
                    if abs(n.z) > 0.5:
                        uv[li].uv = ((v.x + 0.5) * scale[0] * 0.25, (v.y + 0.5) * scale[1] * 0.25)
                    elif abs(n.y) > 0.5:
                        uv[li].uv = ((v.x + 0.5) * max(1.0, round(scale[0] / 3.0)), (v.z + 0.5))
                    else:
                        uv[li].uv = ((v.y + 0.5) * max(1.0, round(scale[1] / 3.0)), (v.z + 0.5))
    if parent:
        obj.parent = parent
    return obj

def add_cyl(name, loc, radius, depth, mat, verts=12, rot=(0, 0, 0), parent=None):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(mat)
    if parent:
        obj.parent = parent
    return obj

def add_sphere(name, loc, radius, scale, mat, segs=10, rings=7, parent=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=radius, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    obj.data.materials.append(mat)
    if parent:
        obj.parent = parent
    return obj

def add_empty(name, loc, rot=(0, 0, 0)):
    bpy.ops.object.empty_add(type="PLAIN_AXES", location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.empty_display_size = 0.6
    return obj

def add_curved_song_roof(name, center, width, depth, height, parent=None):
    """
    True Song-dynasty concave sweeping hip-and-gable roof (反宇飞檐):
    - 4 slope rings creating a gentle downward-sweeping curve
    - Upturned flying corners (翼角起翘)
    - Proper directional UVs so ceramic tile rows run cleanly from ridge to eaves
    - 3D main ridge + sculpted Chiwen (鸱吻) finials + 4 diagonal corner ridges + eaves rafters
    """
    mesh = bpy.data.meshes.new(name + "_mesh")
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    obj.location = center

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    hw, hd = width / 2.0, depth / 2.0
    tw, td = width * 0.27, depth * 0.08
    steps = 4
    rings = []
    for s in range(steps + 1):
        t = s / steps  # 0 at ridge, 1 at outer eaves
        # Concave curve: z drops steeply near ridge then flattens & lifts slightly at corners
        z_mid = height * ((1.0 - t) ** 1.48)
        rx = tw + (hw - tw) * t
        ry = td + (hd - td) * t
        # Corner lift increases quadratically toward the outer eaves
        corner_lift = 0.28 * (t ** 2.2)
        # 8-point ring per level (4 corners + 4 midpoints) for true upturned corners
        pts = [
            (-rx, -ry, z_mid + corner_lift),
            ( 0.0, -ry, z_mid),
            ( rx, -ry, z_mid + corner_lift),
            ( rx,  0.0, z_mid),
            ( rx,  ry, z_mid + corner_lift),
            ( 0.0,  ry, z_mid),
            (-rx,  ry, z_mid + corner_lift),
            (-rx,  0.0, z_mid),
        ]
        rings.append([bm.verts.new(p) for p in pts])

    # Connect rings with clean UVs
    u_coords = [0.0, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 3.5]
    for s in range(steps):
        v0 = s / steps
        v1 = (s + 1) / steps
        r0, r1 = rings[s], rings[s + 1]
        for i in range(8):
            ni = (i + 1) % 8
            f = bm.faces.new((r1[i], r1[ni], r0[ni], r0[i]))
            u0 = u_coords[i]
            u1 = u_coords[i] + 0.5
            f.loops[0][uv_layer].uv = (u0, v1)
            f.loops[1][uv_layer].uv = (u1, v1)
            f.loops[2][uv_layer].uv = (u1, v0)
            f.loops[3][uv_layer].uv = (u0, v0)

    # Cap ridge top & roof soffit underside
    bm.faces.new(rings[0])
    bm.faces.new(list(reversed(rings[-1])))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(M_ROOF)
    if parent:
        obj.parent = parent

    cx, cy, cz = center
    # Main ridge beam (正脊) + golden stepped Chiwen finials (鸱吻)
    add_box(name + "_Ridge", (cx, cy, cz + height + 0.09), (tw * 2.15, 0.20, 0.22), M_GOLD, parent=parent)
    for side in (-1, 1):
        fx = cx + side * tw * 1.06
        add_box(name + "_ChiwenBase_" + str(side), (fx, cy, cz + height + 0.25), (0.20, 0.20, 0.30), M_GOLD, parent=parent)
        add_box(name + "_ChiwenTop_" + str(side), (fx - side * 0.06, cy, cz + height + 0.44), (0.14, 0.14, 0.18), M_GOLD, parent=parent)

    # 4 Corner upturned hip ridges (戗脊)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p0 = Vector((cx + sx * tw, cy + sy * td, cz + height + 0.04))
            p1 = Vector((cx + sx * hw, cy + sy * hd, cz + 0.30))
            mid = (p0 + p1) * 0.5
            vec = p1 - p0
            length = vec.length
            rot = vec.to_track_quat("X", "Z").to_euler()
            add_box(f"{name}_Hip_{sx}_{sy}", mid, (length, 0.11, 0.12), M_GOLD, rot=rot, parent=parent)
            # Small upturned roof guardian ornament at corner tip
            add_box(f"{name}_Tip_{sx}_{sy}", (cx + sx * hw * 1.01, cy + sy * hd * 1.01, cz + 0.38), (0.13, 0.13, 0.22), M_GOLD, parent=parent)

    # Exposed wooden eaves rafters (椽子) along front & back
    rafter_count = max(5, int(width * 1.7))
    for i in range(rafter_count):
        rx = cx - hw * 0.86 + i * (width * 0.86) / (rafter_count - 1)
        for sy in (-1, 1):
            add_box(f"{name}_Rafter_{sy}_{i}", (rx, cy + sy * hd * 0.84, cz - 0.04), (0.07, 0.52, 0.07), M_DARKWOOD, parent=parent)
    return obj

def add_dougong_row(name, x_min, x_max, y, z, count, parent=None):
    """Adds stylized Song-dynasty Dougong (斗拱) stepped timber brackets under the eave beam."""
    for i in range(count):
        px = x_min + i * (x_max - x_min) / max(1, count - 1)
        add_box(f"{name}_DG1_{i}", (px, y, z), (0.20, 0.26, 0.12), M_CRIMSON, parent=parent)
        add_box(f"{name}_DG2_{i}", (px, y, z + 0.11), (0.34, 0.34, 0.10), M_GOLD, parent=parent)
        add_box(f"{name}_DG3_{i}", (px, y, z + 0.20), (0.48, 0.42, 0.10), M_CRIMSON, parent=parent)

def add_pillar_with_plinth(name, loc, radius, height, parent=None):
    """Crimson pillar sitting on an octagonal carved stone plinth (柱础)."""
    x, y, z_bot = loc
    add_cyl(name + "_Plinth", (x, y, z_bot + 0.11), radius * 1.55, 0.22, M_STONE_TRIM, verts=8, parent=parent)
    add_cyl(name + "_Shaft", (x, y, z_bot + 0.22 + (height - 0.22) / 2.0), radius, height - 0.22, M_CRIMSON, verts=12, parent=parent)

def add_balustrade(name, p0, p1, z, posts=4, parent=None):
    """Carved stone balustrade (望柱石栏杆) between 2D points p0 and p1."""
    v0 = Vector((p0[0], p0[1], z))
    v1 = Vector((p1[0], p1[1], z))
    vec = v1 - v0
    length = vec.length
    if length < 0.1:
        return
    mid = (v0 + v1) * 0.5
    yaw = math.atan2(vec.y, vec.x)
    # Rail top & bottom + inner carved panel
    add_box(name + "_RailTop", (mid.x, mid.y, z + 0.58), (length, 0.12, 0.10), M_STONE_TRIM, rot=(0, 0, yaw), parent=parent)
    add_box(name + "_RailPanel", (mid.x, mid.y, z + 0.30), (length, 0.08, 0.42), M_STONE_TRIM, rot=(0, 0, yaw), parent=parent)
    for i in range(posts):
        t = i / max(1, posts - 1)
        pos = v0.lerp(v1, t)
        add_box(f"{name}_Post_{i}", (pos.x, pos.y, z + 0.36), (0.18, 0.18, 0.72), M_STONE_TRIM, parent=parent)
        add_sphere(f"{name}_Finial_{i}", (pos.x, pos.y, z + 0.78), 0.10, (1, 1, 1.25), M_STONE_TRIM, segs=8, rings=6, parent=parent)

def add_lantern(name, loc, scale=1.0, parent=None):
    x, y, z = loc
    add_sphere(name + "_Glow", (x, y, z), 0.20 * scale, (1.0, 1.0, 1.25), M_LANTERN, segs=10, rings=8, parent=parent)
    add_cyl(name + "_CapT", (x, y, z + 0.24 * scale), 0.13 * scale, 0.06 * scale, M_GOLD, verts=10, parent=parent)
    add_cyl(name + "_CapB", (x, y, z - 0.24 * scale), 0.11 * scale, 0.06 * scale, M_GOLD, verts=10, parent=parent)
    add_cyl(name + "_Tassel", (x, y, z - 0.38 * scale), 0.03 * scale, 0.24 * scale, M_BANNER, verts=6, parent=parent)

def add_lamp_post(name, x, y):
    add_cyl(name + "_Plinth", (x, y, 0.18), 0.36, 0.36, M_STONE_TRIM, verts=8)
    add_cyl(name + "_Pole", (x, y, 1.35), 0.085, 2.2, M_DARKWOOD, verts=10)
    add_box(name + "_Cross", (x, y, 2.42), (0.62, 0.10, 0.10), M_CRIMSON)
    add_lantern(name + "_Lantern", (x, y, 2.66), scale=1.05)
    add_curved_song_roof(name + "_Hat", (x, y, 2.94), 0.85, 0.85, 0.34)

def add_song_pine(name, x, y, scale=1.0, seed=0):
    """Organic gnarled Song-painting style pine tree (曲干分层松柏)."""
    root = add_empty(name + "_Root", (x, y, 0.0), (0, 0, seed * 1.1))
    # Lower slightly bent trunk + upper trunk
    add_cyl(name + "_Trunk1", (0, 0, 0.7 * scale), 0.18 * scale, 1.45 * scale, M_DARKWOOD, verts=8, rot=(0.10, 0.08, 0), parent=root)
    add_cyl(name + "_Trunk2", (0.14 * scale, -0.10 * scale, 1.95 * scale), 0.13 * scale, 1.35 * scale, M_DARKWOOD, verts=8, rot=(-0.12, -0.14, 0), parent=root)
    # Branch arms
    add_cyl(name + "_BranchL", (-0.55 * scale, 0.1 * scale, 2.05 * scale), 0.07 * scale, 1.1 * scale, M_DARKWOOD, verts=6, rot=(0, 1.15, 0.2), parent=root)
    add_cyl(name + "_BranchR", (0.62 * scale, -0.15 * scale, 2.55 * scale), 0.06 * scale, 1.0 * scale, M_DARKWOOD, verts=6, rot=(0, -1.1, -0.3), parent=root)
    # Layered flattened pine needle pads (classic Song landscape aesthetic)
    pads = [
        ((-0.85,  0.15, 2.28), (1.05, 0.90, 0.42), M_PINE),
        (( 0.85, -0.20, 2.72), (0.98, 0.85, 0.40), M_PINE_LIGHT),
        ((-0.15,  0.45, 3.05), (1.15, 0.95, 0.45), M_PINE),
        (( 0.25, -0.35, 3.45), (0.95, 0.88, 0.42), M_PINE_LIGHT),
        (( 0.00,  0.00, 3.88), (0.78, 0.72, 0.36), M_PINE),
    ]
    for idx, (p, sc, mat) in enumerate(pads):
        add_sphere(f"{name}_Pad_{idx}", (p[0] * scale, p[1] * scale, p[2] * scale), 1.0 * scale, sc, mat, segs=9, rings=6, parent=root)

def add_song_building(name, x, y, w, d, h, stories=1, rot_z=0.0, with_plaque=True, banner_side=0):
    root = add_empty(name + "_Root", (x, y, 0.0), (0, 0, rot_z))
    # Stepped carved stone foundation (须弥座)
    add_box(name + "_BaseLow", (0, 0, 0.18), (w + 1.25, d + 1.25, 0.36), M_STONE_TRIM, parent=root, uv_box=True)
    add_box(name + "_BaseTop", (0, 0, 0.44), (w + 0.85, d + 0.85, 0.18), M_PLAZA, parent=root, uv_box=True)
    z0 = 0.53

    # Textured Song facade wall (plaster + brick wainscoting + glowing carved lattice windows)
    add_box(name + "_Walls", (0, 0, z0 + h / 2.0), (w - 0.35, d - 0.35, h), M_WALL, parent=root, uv_box=True)
    # Recessed double wooden palace doors with gold door-knocker studs
    add_box(name + "_DoorFrame", (0, -d / 2.0 + 0.14, z0 + 1.02), (1.72, 0.18, 2.04), M_CRIMSON, parent=root)
    add_box(name + "_DoorL", (-0.38, -d / 2.0 + 0.12, z0 + 0.96), (0.70, 0.12, 1.88), M_DARKWOOD, parent=root)
    add_box(name + "_DoorR", ( 0.38, -d / 2.0 + 0.12, z0 + 0.96), (0.70, 0.12, 1.88), M_DARKWOOD, parent=root)
    add_sphere(name + "_KnockL", (-0.14, -d / 2.0 + 0.04, z0 + 0.95), 0.06, (1, 0.5, 1), M_GOLD, parent=root)
    add_sphere(name + "_KnockR", ( 0.14, -d / 2.0 + 0.04, z0 + 0.95), 0.06, (1, 0.5, 1), M_GOLD, parent=root)

    # Perimeter crimson pillars with octagonal stone plinths
    cols = max(3, int(round(w / 1.9)) + 1)
    for i in range(cols):
        px = -w / 2.0 + 0.15 + i * (w - 0.30) / (cols - 1)
        for py in (-d / 2.0 + 0.15, d / 2.0 - 0.15):
            add_pillar_with_plinth(f"{name}_P_{i}_{py:.1f}", (px, py, z0), 0.11, h, parent=root)

    # Top timber lintel beams + Dougong bracket row under eaves
    add_box(name + "_BeamF", (0, -d / 2.0 + 0.15, z0 + h - 0.15), (w + 0.1, 0.24, 0.24), M_CRIMSON, parent=root)
    add_box(name + "_BeamB", (0,  d / 2.0 - 0.15, z0 + h - 0.15), (w + 0.1, 0.24, 0.24), M_CRIMSON, parent=root)
    add_dougong_row(name + "_DG_F", -w / 2.0 + 0.4, w / 2.0 - 0.4, -d / 2.0 + 0.04, z0 + h - 0.04, max(4, cols), parent=root)

    if stories == 1:
        add_curved_song_roof(name + "_Roof", (0, 0, z0 + h + 0.14), w + 1.9, d + 1.9, 1.75, parent=root)
    else:
        # First-floor sweeping eave skirt
        add_curved_song_roof(name + "_Roof1", (0, 0, z0 + h + 0.10), w + 1.8, d + 1.8, 0.92, parent=root)
        h2 = h * 0.72
        w2, d2 = w * 0.76, d * 0.76
        z2 = z0 + h + 0.72
        # Upper veranda wooden railing around 2nd story
        add_box(name + "_VerandaFloor", (0, 0, z2 - 0.06), (w2 + 0.75, d2 + 0.75, 0.14), M_DARKWOOD, parent=root)
        add_box(name + "_VerandaRailF", (0, -d2 / 2.0 - 0.32, z2 + 0.25), (w2 + 0.70, 0.08, 0.45), M_CRIMSON, parent=root)
        add_box(name + "_Walls2", (0, 0, z2 + h2 / 2.0), (w2, d2, h2), M_WALL, parent=root, uv_box=True)
        for px in (-w2 / 2.0, 0.0, w2 / 2.0):
            for py in (-d2 / 2.0, d2 / 2.0):
                add_cyl(f"{name}_P2_{px:.1f}_{py:.1f}", (px, py, z2 + h2 / 2.0), 0.09, h2, M_CRIMSON, verts=10, parent=root)
        add_dougong_row(name + "_DG2_F", -w2 / 2.0 + 0.3, w2 / 2.0 - 0.3, -d2 / 2.0 - 0.05, z2 + h2 - 0.06, 4, parent=root)
        add_curved_song_roof(name + "_Roof2", (0, 0, z2 + h2 + 0.10), w2 + 1.9, d2 + 1.9, 1.65, parent=root)

    if with_plaque:
        add_box(name + "_PlaqueBack", (0, -d / 2.0 - 0.08, z0 + h - 0.36), (1.85, 0.10, 0.56), M_BOARD, parent=root)
        add_box(name + "_PlaqueRim", (0, -d / 2.0 - 0.04, z0 + h - 0.36), (2.02, 0.08, 0.68), M_GOLD, parent=root)

    add_lantern(name + "_LanternL", (-1.15, -d / 2.0 - 0.38, z0 + h - 0.55), 0.95, parent=root)
    add_lantern(name + "_LanternR", ( 1.15, -d / 2.0 - 0.38, z0 + h - 0.55), 0.95, parent=root)

    if banner_side != 0:
        bx = banner_side * (w / 2.0 + 0.62)
        add_cyl(name + "_FlagPole", (bx, -d / 2.0 + 0.15, 2.35), 0.055, 4.6, M_DARKWOOD, verts=8, parent=root)
        add_sphere(name + "_FlagTop", (bx, -d / 2.0 + 0.15, 4.70), 0.09, (1, 1, 1), M_GOLD, parent=root)
        add_box(name + "_FlagBar", (bx + banner_side * 0.48, -d / 2.0 + 0.15, 4.35), (1.02, 0.06, 0.06), M_GOLD, parent=root)
        add_box(name + "_FlagCloth", (bx + banner_side * 0.55, -d / 2.0 + 0.15, 3.40), (0.76, 0.05, 1.75), M_BANNER, parent=root)
        add_box(name + "_FlagTrim", (bx + banner_side * 0.55, -d / 2.0 + 0.15, 2.50), (0.78, 0.06, 0.12), M_BANNER_GOLD, parent=root)
    return root

# =========================================================
# 1. TERRAIN, TEXTURED STONE STREETS, PLAZA & ARCHED BRIDGE
# =========================================================
add_box("Terrain_Base", (0, 0.5, -0.32), (34, 28, 0.64), M_GROUND, uv_box=True)
add_box("Plaza_Center", (0, 0.2, 0.02), (9.8, 8.4, 0.06), M_PLAZA, uv_box=True)
add_box("Plaza_Border", (0, 0.2, 0.035), (5.6, 5.0, 0.05), M_STONE_TRIM, uv_box=True)
add_box("Plaza_Inner", (0, 0.2, 0.045), (5.0, 4.4, 0.05), M_ROAD, uv_box=True)
add_box("Road_NS", (0, -0.5, 0.015), (3.5, 21.8, 0.04), M_ROAD, uv_box=True)
add_box("Road_EW", (0, 0.5, 0.015), (23.5, 2.9, 0.04), M_ROAD, uv_box=True)

# South jade creek + true curved arched stone bridge (弧形青石拱桥)
add_box("Creek_Water", (0, -10.0, -0.06), (34.0, 3.0, 0.14), M_WATER)
add_box("Creek_BankN", (0, -8.45, 0.08), (34.0, 0.42, 0.28), M_STONE_TRIM, uv_box=True)
add_box("Creek_BankS", (0, -11.55, 0.08), (34.0, 0.42, 0.28), M_STONE_TRIM, uv_box=True)

bridge = add_empty("Bridge_Root", (0, -10.0, 0.0))
seg_n = 7
for i in range(seg_n):
    t = (i + 0.5) / seg_n
    by = -1.75 + t * 3.5
    arch_z = 0.12 + 0.46 * math.sin(t * math.pi)
    slope = math.atan2(0.46 * math.pi * math.cos(t * math.pi) / 3.5, 1.0)
    add_box(f"Bridge_Seg_{i}", (0, by, arch_z), (3.7, 0.58, 0.22), M_STONE_TRIM, rot=(slope, 0, 0), parent=bridge, uv_box=True)
    for sx in (-1.72, 1.72):
        add_box(f"Bridge_Rail_{i}_{sx:.1f}", (sx, by, arch_z + 0.42), (0.16, 0.58, 0.52), M_STONE_TRIM, rot=(slope, 0, 0), parent=bridge)
        if i in (0, 3, 6):
            add_box(f"Bridge_Post_{i}_{sx:.1f}", (sx, by, arch_z + 0.52), (0.24, 0.24, 0.72), M_STONE_TRIM, parent=bridge)
            add_sphere(f"Bridge_Orb_{i}_{sx:.1f}", (sx, by, arch_z + 0.94), 0.11, (1, 1, 1.15), M_GOLD, parent=bridge)

# Courtyard walls with Song-style dark roof coping & battlements
for name, loc, sc in [
    ("Wall_North", (0, 11.6, 0.90), (28.0, 0.60, 1.80)),
    ("Wall_West",  (-13.8, 1.6, 0.90), (0.60, 20.2, 1.80)),
    ("Wall_East",  ( 13.8, 1.6, 0.90), (0.60, 20.2, 1.80)),
]:
    add_box(name, loc, sc, M_PLASTER, uv_box=True)
    cap_sc = (sc[0] + 0.35, sc[1] + 0.35, 0.26)
    add_box(name + "_Cap", (loc[0], loc[1], 1.92), cap_sc, M_ROOF, uv_box=True)

# South 4-pillar 3-bay Song Paifang Archway (四柱三间斗拱牌坊)
paifang = add_empty("Paifang_Root", (0, -7.8, 0.0))
for px in (-2.6, -1.25, 1.25, 2.6):
    h_p = 3.85 if abs(px) < 1.5 else 2.95
    add_pillar_with_plinth(f"Paifang_P_{px:.1f}", (px, 0, 0.0), 0.14, h_p, parent=paifang)
add_box("Paifang_BeamLow", (0, 0, 2.65), (5.5, 0.24, 0.24), M_CRIMSON, parent=paifang)
add_box("Paifang_BeamHi", (0, 0, 3.45), (2.7, 0.24, 0.24), M_CRIMSON, parent=paifang)
add_box("Paifang_Plaque", (0, -0.08, 3.05), (1.45, 0.12, 0.48), M_BOARD, parent=paifang)
add_box("Paifang_PlaqueRim", (0, -0.05, 3.05), (1.60, 0.08, 0.58), M_GOLD, parent=paifang)
add_dougong_row("Paifang_DG", -1.0, 1.0, -0.05, 3.55, 3, parent=paifang)
add_curved_song_roof("Paifang_MainRoof", (0, 0, 3.75), 3.6, 1.35, 0.85, parent=paifang)
add_curved_song_roof("Paifang_RoofL", (-1.95, 0, 2.88), 1.8, 1.15, 0.58, parent=paifang)
add_curved_song_roof("Paifang_RoofR", ( 1.95, 0, 2.88), 1.8, 1.15, 0.58, parent=paifang)
add_lantern("Paifang_LanL", (-1.25, -0.32, 2.35), 0.85, parent=paifang)
add_lantern("Paifang_LanR", ( 1.25, -0.32, 2.35), 0.85, parent=paifang)

# =========================================================
# 2. KEY SONG-DYNASTY LANDMARKS + MICRO STREET PROPS
# =========================================================
# (A) 聚义厅 — Main Hall (North Center) with carved terrace balustrades & grand stairs
add_box("Juyi_Terrace", (0, 7.6, 0.48), (11.2, 5.8, 0.96), M_STONE_TRIM, uv_box=True)
for st in range(4):
    add_box(f"Juyi_Step_{st}", (0, 4.55 - st * 0.30, 0.84 - st * 0.22), (3.6, 0.34, 0.22), M_STONE_TRIM, uv_box=True)
add_balustrade("Juyi_BalL", (-5.4, 4.8), (-1.9, 4.8), 0.96, posts=4)
add_balustrade("Juyi_BalR", ( 1.9, 4.8), ( 5.4, 4.8), 0.96, posts=4)
add_song_building("Building_JuyiHall", 0, 7.8, w=7.8, d=4.3, h=2.9, stories=2, with_plaque=True)

# (B) 珍宝阁 / 兑换商店 — Exchange Shop (West) + Detailed Market Stall
add_song_building("Building_Shop", -8.8, 1.8, w=5.0, d=3.7, h=2.6, stories=2, rot_z=-math.pi / 2.0, banner_side=1)
stall = add_empty("ShopStall_Root", (-5.7, 2.4, 0.0))
add_box("Stall_Counter", (0, 0, 0.46), (0.95, 2.25, 0.92), M_DARKWOOD, parent=stall)
for sy in (-1.02, 1.02):
    add_cyl(f"Stall_Pole_{sy:.1f}", (0.35, sy, 1.05), 0.05, 2.1, M_CRIMSON, verts=8, parent=stall)
    add_cyl(f"Stall_PoleB_{sy:.1f}", (-0.35, sy, 1.15), 0.05, 2.3, M_CRIMSON, verts=8, parent=stall)
add_box("Stall_Awning", (0, 0, 2.15), (1.35, 2.45, 0.10), M_BANNER, rot=(0, 0.18, 0), parent=stall)
add_box("Stall_AwningTrim", (0.64, 0, 2.03), (0.08, 2.45, 0.18), M_BANNER_GOLD, parent=stall)
# Goods on counter: porcelain vases, silk rolls, supply crates
add_cyl("Stall_Vase1", (0.05, -0.55, 1.10), 0.14, 0.36, M_PORCELAIN, verts=12, parent=stall)
add_cyl("Stall_Vase2", (0.10, -0.22, 1.06), 0.11, 0.28, M_GOLD, verts=12, parent=stall)
add_cyl("Stall_Silk1", (0.0, 0.45, 1.02), 0.11, 0.55, M_BANNER, verts=10, rot=(math.pi / 2, 0, 0.2), parent=stall)
add_cyl("Stall_Silk2", (0.15, 0.50, 1.14), 0.10, 0.52, M_BANNER_GOLD, verts=10, rot=(math.pi / 2, 0, -0.15), parent=stall)
add_box("Stall_Crate", (-0.15, -1.45, 0.32), (0.65, 0.65, 0.64), M_DARKWOOD, rot=(0, 0, 0.25), parent=stall)

# (C) 招贤酒肆 — Gacha Tavern (East) + Wine Jars & Outdoor Dining Table
add_song_building("Building_GachaTavern", 8.8, 1.8, w=5.0, d=3.7, h=2.6, stories=2, rot_z=math.pi / 2.0, banner_side=-1)
for idx, (jx, jy, jh) in enumerate([(6.1, 2.85, 0.62), (6.45, 2.45, 0.54), (6.05, 2.25, 0.58)]):
    add_sphere(f"Tavern_Jar_{idx}", (jx, jy, jh * 0.48), 0.26, (1.0, 1.0, 1.18), M_CRIMSON, segs=10, rings=7)
    add_cyl(f"Tavern_JarLid_{idx}", (jx, jy, jh * 0.98), 0.14, 0.08, M_BANNER, verts=10)
# Outdoor wooden Eight-Immortals table (八仙桌) & benches
tbl = add_empty("TavernTable_Root", (5.9, -0.8, 0.0))
add_box("Tbl_Top", (0, 0, 0.72), (1.05, 1.05, 0.08), M_DARKWOOD, parent=tbl)
for tx in (-0.42, 0.42):
    for ty in (-0.42, 0.42):
        add_box(f"Tbl_Leg_{tx:.1f}_{ty:.1f}", (tx, ty, 0.36), (0.08, 0.08, 0.72), M_DARKWOOD, parent=tbl)
add_box("Tbl_BenchL", (-0.82, 0, 0.38), (0.28, 0.95, 0.08), M_DARKWOOD, parent=tbl)
add_box("Tbl_BenchR", ( 0.82, 0, 0.38), (0.28, 0.95, 0.08), M_DARKWOOD, parent=tbl)
add_cyl("Tbl_WinePot", (0.12, 0.08, 0.88), 0.09, 0.24, M_PORCELAIN, verts=10, parent=tbl)

# (D) 演武场 & 立体竞技场排名榜 — Ornate Song Arena Ranking Board Pavilion (South-East)
board = add_empty("ArenaRankBoard_Root", (6.2, -4.6, 0.0), (0, 0, -0.32))
add_box("ArenaBoard_BaseLow", (0, 0, 0.20), (5.0, 1.7, 0.40), M_STONE_TRIM, parent=board, uv_box=True)
add_box("ArenaBoard_BaseTop", (0, 0, 0.46), (4.5, 1.35, 0.16), M_PLAZA, parent=board, uv_box=True)
add_pillar_with_plinth("ArenaBoard_PillarL", (-1.92, 0, 0.54), 0.15, 3.10, parent=board)
add_pillar_with_plinth("ArenaBoard_PillarR", ( 1.92, 0, 0.54), 0.15, 3.10, parent=board)
# Main ranking board panel + ornate gold frame + top carved header
add_box("ArenaBoard_Panel", (0, -0.02, 2.05), (3.46, 0.18, 2.05), M_BOARD, parent=board)
add_box("ArenaBoard_GoldRimT", (0, -0.04, 3.12), (3.72, 0.24, 0.16), M_GOLD, parent=board)
add_box("ArenaBoard_GoldRimB", (0, -0.04, 0.98), (3.72, 0.24, 0.16), M_GOLD, parent=board)
add_box("ArenaBoard_GoldRimL", (-1.78, -0.04, 2.05), (0.16, 0.24, 2.18), M_GOLD, parent=board)
add_box("ArenaBoard_GoldRimR", ( 1.78, -0.04, 2.05), (0.16, 0.24, 2.18), M_GOLD, parent=board)
add_dougong_row("ArenaBoard_DG", -1.65, 1.65, -0.10, 3.38, 5, parent=board)
add_curved_song_roof("ArenaBoard_Roof", (0, 0, 3.60), 5.1, 1.75, 1.02, parent=board)
add_lantern("ArenaBoard_LanL", (-2.22, -0.35, 3.15), 0.90, parent=board)
add_lantern("ArenaBoard_LanR", ( 2.22, -0.35, 3.15), 0.90, parent=board)
# Twin stone drums flanking the ranking board
for sx in (-2.45, 2.45):
    add_cyl(f"ArenaBoard_StoneDrum_{sx:.1f}", (sx, -0.65, 0.36), 0.26, 0.72, M_STONE_TRIM, verts=12, parent=board)
# Weapon rack beside arena board (spears & halberds)
rack = add_empty("WeaponRack_Root", (8.8, -5.2, 0.0), (0, 0, -0.6))
add_box("Rack_PostL", (-0.75, 0, 0.75), (0.10, 0.12, 1.5), M_DARKWOOD, parent=rack)
add_box("Rack_PostR", ( 0.75, 0, 0.75), (0.10, 0.12, 1.5), M_DARKWOOD, parent=rack)
add_box("Rack_Bar1", (0, 0, 0.45), (1.6, 0.08, 0.08), M_DARKWOOD, parent=rack)
add_box("Rack_Bar2", (0, 0, 1.18), (1.6, 0.08, 0.08), M_DARKWOOD, parent=rack)
for wi in range(4):
    wx = -0.48 + wi * 0.32
    add_cyl(f"Rack_Spear_{wi}", (wx, 0.04, 1.15), 0.03, 2.25, M_CRIMSON, verts=6, rot=(0.08, 0, 0), parent=rack)
    add_box(f"Rack_Tip_{wi}", (wx, 0.13, 2.38), (0.06, 0.03, 0.36), M_STEEL, parent=rack)

# (E) 跨服点将战鼓台 — Cross-Server Boss War Drum Stage (North-East)
drum_stage = add_empty("CrossBossStage_Root", (8.6, 7.6, 0.0), (0, 0, -0.4))
add_box("DrumStage_Base", (0, 0, 0.48), (4.8, 4.4, 0.96), M_STONE_TRIM, parent=drum_stage, uv_box=True)
add_balustrade("Drum_BalL", (-2.2, -2.0), (-2.2, 2.0), 0.96, posts=3, parent=drum_stage)
add_balustrade("Drum_BalR", ( 2.2, -2.0), ( 2.2, 2.0), 0.96, posts=3, parent=drum_stage)
add_balustrade("Drum_BalB", (-2.2,  2.0), ( 2.2, 2.0), 0.96, posts=4, parent=drum_stage)
# Giant gilded war drum with gold rim rings
add_cyl("WarDrum_Body", (0, 0, 2.15), 0.94, 1.20, M_CRIMSON, verts=20, rot=(math.pi / 2.0, 0, 0), parent=drum_stage)
add_cyl("WarDrum_Face", (0, 0, 2.15), 0.82, 1.24, M_PLASTER, verts=20, rot=(math.pi / 2.0, 0, 0), parent=drum_stage)
add_cyl("WarDrum_GoldRingF", (0, -0.58, 2.15), 0.96, 0.09, M_GOLD, verts=20, rot=(math.pi / 2.0, 0, 0), parent=drum_stage)
add_cyl("WarDrum_GoldRingB", (0,  0.58, 2.15), 0.96, 0.09, M_GOLD, verts=20, rot=(math.pi / 2.0, 0, 0), parent=drum_stage)
add_box("WarDrum_StandL", (-1.02, 0, 1.65), (0.20, 0.44, 1.65), M_DARKWOOD, parent=drum_stage)
add_box("WarDrum_StandR", ( 1.02, 0, 1.65), (0.20, 0.44, 1.65), M_DARKWOOD, parent=drum_stage)
for fx in (-1.9, 1.9):
    add_cyl(f"WarFlag_Pole_{fx:.1f}", (fx, 1.55, 2.85), 0.06, 4.1, M_DARKWOOD, verts=8, parent=drum_stage)
    add_sphere(f"WarFlag_Tip_{fx:.1f}", (fx, 1.55, 4.95), 0.10, (1, 1, 1), M_GOLD, parent=drum_stage)
    add_box(f"WarFlag_Cloth_{fx:.1f}", (fx + 0.45, 1.55, 4.05), (0.95, 0.05, 1.55), M_BANNER, parent=drum_stage)
    add_box(f"WarFlag_Trim_{fx:.1f}", (fx + 0.45, 1.55, 3.25), (0.96, 0.06, 0.14), M_BANNER_GOLD, parent=drum_stage)

# (F) 梁山驿馆 / 账房 — Monthly Card & BattlePass Pavilion (South-West)
add_song_building("Building_Posthouse", -8.0, -4.6, w=4.6, d=3.4, h=2.4, stories=1, rot_z=0.25, with_plaque=True)

# =========================================================
# 3. ATMOSPHERE: LAMP POSTS & ORGANIC SONG PINE TREES
# =========================================================
for idx, (lx, ly) in enumerate([(-3.4, 3.4), (3.4, 3.4), (-3.4, -3.0), (3.4, -3.0), (-2.8, -7.2), (2.8, -7.2)]):
    add_lamp_post(f"LampPost_{idx}", lx, ly)

for idx, (tx, ty, ts) in enumerate([
    (-11.4, 8.9, 1.10), (-6.8, 9.3, 0.92), (11.5, 9.6, 1.05),
    (-11.8, -1.5, 0.96), (11.6, -1.7, 1.00), (-11.3, -7.3, 0.92),
    (10.8, -7.2, 0.96), (4.6, 9.5, 0.88)
]):
    add_song_pine(f"Pine_{idx}", tx, ty, ts, seed=idx)

# =========================================================
# 4. INTERACTIVE GODOT ANCHORS (Empty Nodes — Unchanged Names!)
# =========================================================
add_empty("Anchor_Campaign",   ( 0.0,  3.2, 0.0))
add_empty("Anchor_Hero",       (-2.2,  3.2, 0.0))
add_empty("Anchor_Shop",       (-5.2,  0.8, 0.0))
add_empty("Anchor_Gacha",      ( 5.2,  0.8, 0.0))
add_empty("Anchor_ArenaNPC",   ( 3.9, -4.4, 0.0))
add_empty("Anchor_ArenaBoard", ( 6.2, -4.78, 2.05), (0, 0, -0.32))
add_empty("Anchor_CrossBoss",  ( 6.2,  5.5, 0.0))
add_empty("Anchor_Pass",       (-5.6, -3.8, 0.0))

# =========================================================
# 5. EXPORT GLB (glTF 2.0 with embedded PBR textures)
# =========================================================
bpy.ops.export_scene.gltf(
    filepath=OUT_GLB,
    export_format="GLB",
    export_yup=True,
    export_apply=True,
    export_materials="EXPORT",
    export_image_format="JPEG",
    export_extras=True,
)
print(f"[OK] Exported HQ GLB -> {OUT_GLB}")

# =========================================================
# 6. HIGH-QUALITY 2.5D DUSK PREVIEW RENDER
# =========================================================
if OUT_PREVIEW:
    bpy.ops.object.camera_add(location=(0.0, -21.0, 16.0), rotation=(math.radians(52), 0.0, 0.0))
    cam = bpy.context.active_object
    cam.data.lens = 36
    scene.camera = cam

    # Warm dusk sun + soft cool sky fill + warm lantern point lights
    bpy.ops.object.light_add(type="SUN", location=(12, -12, 18), rotation=(math.radians(46), math.radians(16), math.radians(34)))
    sun = bpy.context.active_object
    sun.data.energy = 3.4
    sun.data.color = (1.0, 0.82, 0.60)

    bpy.ops.object.light_add(type="AREA", location=(-10, 8, 12), rotation=(math.radians(42), 0, math.radians(-40)))
    fill = bpy.context.active_object
    fill.data.energy = 280.0
    fill.data.size = 14.0
    fill.data.color = (0.58, 0.74, 0.96)

    for (plx, ply, plz) in [(-3.4, 3.4, 2.7), (3.4, 3.4, 2.7), (-3.4, -3.0, 2.7), (3.4, -3.0, 2.7), (6.2, -4.6, 3.2), (0, 5.2, 3.4)]:
        bpy.ops.object.light_add(type="POINT", location=(plx, ply, plz))
        pt = bpy.context.active_object
        pt.data.energy = 45.0
        pt.data.color = (1.0, 0.66, 0.25)

    world = bpy.data.worlds.new("DuskWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.11, 0.15, 0.21, 1.0)
        bg.inputs["Strength"].default_value = 0.75

    engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in engines else "CYCLES"
    if scene.render.engine == "CYCLES":
        scene.cycles.samples = 32
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.filepath = OUT_PREVIEW
    bpy.ops.render.render(write_still=True)
    print(f"[OK] Rendered HQ preview -> {OUT_PREVIEW}")
