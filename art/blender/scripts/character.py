"""Сборка модели персонажа-грабителя Diamond Heist в живом Blender.

Модель строится вокруг скелета из `assets/models/character_prototype.glb`
(риг UAL, 53 кости, T-поза): кости те же, поэтому анимации UAL и Drop-In Ragdoll
подхватывают модель без пере-рига. Меш — низкополигональные «бобы» с плоским
шейдингом, полосатая рубашка сделана материалами по граням (без текстур).

Запуск из GUI-сессии через мост (`tools/blender_live.py --file ...`):

    import character
    character.build()          # собрать/пересобрать меш
    character.skin_check()     # поза для проверки весов
    character.export()         # .glb + .blend

Единицы — метры, Z вверх, персонаж смотрит в -Y (как в Godot после экспорта).
"""

import math
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

REPO = Path(__file__).resolve().parents[3]
PROTOTYPE_GLB = REPO / "assets" / "models" / "character_prototype.glb"
BLEND_PATH = REPO / "art" / "blender" / "character_thief.blend"
GLB_PATH = REPO / "assets" / "models" / "character_thief.glb"

ARMATURE_NAME = "Armature"
MESH_NAME = "Thief"
COLLECTION_NAME = "CHAR"

# Палитра: мир приглушённый, персонажи яркие (REFERENCES.md, «Палитра и читаемость»).
PALETTE = {
    "Mask": (0.13, 0.30, 0.72, 1.0),      # синяя маска-капюшон
    "MaskDark": (0.09, 0.21, 0.52, 1.0),  # тень маски: уши/затылок
    "Eyes": (0.96, 0.96, 0.94, 1.0),
    "Pupil": (0.03, 0.03, 0.04, 1.0),
    "Stripes": (0.10, 0.10, 0.12, 1.0),   # чёрная рубашка
    "Accent": (0.85, 0.45, 0.10, 1.0),    # цвет-слот игрока: полосы (хост — оранжевый)
    "Pants": (0.07, 0.08, 0.11, 1.0),
    "Gloves": (0.05, 0.05, 0.06, 1.0),
    "Boots": (0.04, 0.04, 0.05, 1.0),
}


def material(name):
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = PALETTE[name]
        bsdf.inputs["Roughness"].default_value = 0.85
        if "Specular" in bsdf.inputs:
            bsdf.inputs["Specular"].default_value = 0.15
    mat.diffuse_color = PALETTE[name]
    return mat


def collection():
    coll = bpy.data.collections.get(COLLECTION_NAME)
    if coll is None:
        coll = bpy.data.collections.new(COLLECTION_NAME)
        bpy.context.scene.collection.children.link(coll)
    return coll


# --- примитивы ---------------------------------------------------------------


def _matrix(location, scale=(1.0, 1.0, 1.0), rotation=None, radius=1.0):
    matrix = Matrix.Translation(Vector(location))
    if rotation is not None:
        matrix = matrix @ rotation.to_matrix().to_4x4()
    matrix = matrix @ Matrix.Diagonal(Vector((scale[0] * radius, scale[1] * radius, scale[2] * radius, 1.0)))
    return matrix


def _tube_into(bm, start, end, r0, r1, rings=8, segments=12, squash=1.0, profile=None):
    """Труба от start до end: конечности и торс без «сосисок» и ступенек.

    profile — список радиусов по кольцам (тогда rings не нужен), squash — сжатие
    поперёк (для эллиптического сечения тела).
    """
    start, end = Vector(start), Vector(end)
    axis = end - start
    direction = axis.normalized()
    side = direction.cross(Vector((0.0, 0.0, 1.0)))
    if side.length < 1e-5:
        side = direction.cross(Vector((0.0, 1.0, 0.0)))
    side.normalize()
    up = direction.cross(side).normalized()

    def radius_at(t):
        if not profile:
            return r0 + (r1 - r0) * t
        if isinstance(profile[0], (int, float)):
            return profile[min(int(round(t * (len(profile) - 1))), len(profile) - 1)]
        for (t0, r_val), (t1, r_next) in zip(profile, profile[1:]):
            if t <= t1 or t1 == profile[-1][0]:
                span = t1 - t0
                k = 0.0 if span <= 0.0 else (t - t0) / span
                return r_val + (r_next - r_val) * k
        return profile[-1][1]

    rings_verts = []
    for index in range(rings + 1):
        t = index / rings
        center = start + axis * t
        radius = radius_at(t)
        row = []
        for step in range(segments):
            angle = 2.0 * math.pi * step / segments
            point = center + side * (radius * math.cos(angle)) + up * (radius * squash * math.sin(angle))
            row.append(bm.verts.new(point))
        rings_verts.append(row)

    for index in range(rings):
        lower, upper = rings_verts[index], rings_verts[index + 1]
        for step in range(segments):
            nxt = (step + 1) % segments
            bm.faces.new((lower[step], lower[nxt], upper[nxt], upper[step]))

    # Заглушки на торцах: трубы закрыты, дырок на сгибах не будет.
    bm.faces.new(tuple(reversed(rings_verts[0])))
    bm.faces.new(tuple(rings_verts[-1]))


def part(name, primitives, materials, weights, bands=None):
    """Собирает одну деталь: список примитивов, материалов и весов по костям.

    primitives — список (kind, location, scale, rotation, options); kind:
    "sphere", "cylinder" или "tube" (у трубы в options — start/end/r0/r1);
    bands — функция (world_coord) -> индекс материала для окраски по граням.
    """
    bm = bmesh.new()
    for kind, location, scale, rotation, options in primitives:
        if kind == "tube":
            _tube_into(
                bm,
                options["start"],
                options["end"],
                options.get("r0", 1.0),
                options.get("r1", 1.0),
                rings=options.get("rings", 8),
                segments=options.get("segments", 12),
                squash=options.get("squash", 1.0),
                profile=options.get("profile"),
            )
            continue
        matrix = _matrix(location, scale, rotation)
        if kind == "sphere":
            bmesh.ops.create_uvsphere(
                bm,
                u_segments=options.get("segments", 12),
                v_segments=options.get("rings", 8),
                radius=1.0,
                matrix=matrix,
                calc_uvs=False,
            )
        elif kind == "cylinder":
            bmesh.ops.create_cone(
                bm,
                cap_ends=options.get("caps", True),
                cap_tris=False,
                segments=options.get("segments", 16),
                radius1=1.0,
                radius2=options.get("radius2", 1.0),
                depth=1.0,
                matrix=matrix,
                calc_uvs=False,
            )
        else:
            raise ValueError("неизвестный примитив: %s" % kind)

    if bands is not None:
        for face in bm.faces:
            center = face.calc_center_median()
            face.material_index = bands(center)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    for face in bm.faces:
        face.smooth = False

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for mat in materials:
        mesh.materials.append(material(mat) if isinstance(mat, str) else mat)

    obj = bpy.data.objects.new(name, mesh)
    collection().objects.link(obj)
    _assign_weights(obj, weights)
    return obj


def _assign_weights(obj, weights):
    """weights — {кость: вес} или callable(vertex_world) -> {кость: вес}."""
    provider = weights if callable(weights) else (lambda co: weights)
    specs = [provider(vert.co) for vert in obj.data.vertices]

    bones = {bone for spec in specs for bone in spec}
    groups = {bone: obj.vertex_groups.new(name=bone) for bone in sorted(bones)}
    for vert, spec in zip(obj.data.vertices, specs):
        values = {bone: value for bone, value in spec.items() if value > 0.0}
        total = sum(values.values())
        if total <= 0.0:
            continue
        for bone, value in values.items():
            groups[bone].add([vert.index], value / total, "REPLACE")


def _smoothstep(edge0, edge1, x):
    if edge1 == edge0:
        return 1.0 if x >= edge1 else 0.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


# --- сборка ------------------------------------------------------------------


def _torso_weights(co):
    z = co.z
    return {
        "DEF-hips": 1.0 - _smoothstep(0.98, 1.08, z),
        "DEF-spine.001": _smoothstep(0.98, 1.08, z) * (1.0 - _smoothstep(1.10, 1.20, z)),
        "DEF-spine.002": _smoothstep(1.10, 1.20, z) * (1.0 - _smoothstep(1.24, 1.36, z)),
        "DEF-spine.003": _smoothstep(1.24, 1.36, z),
    }


def _ring_band(value, step, every=3):
    """Индекс кольца по координате: акцент (1) на каждом `every`-м кольце, иначе тёмная (0).

    Полосы рисуются по граням, поэтому «толщина» полосы — одно кольцо трубы: полоса
    цвет-слота тонкая, чёрная рубашка остаётся основной (DESIGN.md, «Персонажи»).
    """
    if step <= 0.0:
        return 0
    index = int(math.floor(value / step + 1e-6))
    return 1 if index % every == 0 else 0


def build_parts():
    parts = {}

    # Голова: большой «боб» — маска-капюшон (примерно треть роста).
    parts["head"] = part(
        "Head",
        [("sphere", (0.0, 0.0, 1.655), (0.352, 0.336, 0.362), None, {"segments": 14, "rings": 10})],
        ["Mask"],
        {"DEF-head": 1.0},
    )

    # Чёрная повязка на глазах — кольцо вокруг головы чуть шире её.
    parts["band"] = part(
        "EyeBand",
        [("cylinder", (0.0, 0.0, 1.70), (0.361, 0.346, 0.208), None, {"segments": 20, "caps": False})],
        ["Stripes"],
        {"DEF-head": 1.0},
    )

    # Глаза: белые «яйца» + зрачки на повязке.
    for side, sign in (("L", 1.0), ("R", -1.0)):
        parts["eye_" + side] = part(
            "Eye_" + side,
            [("sphere", (0.12 * sign, -0.302, 1.688), (0.099, 0.083, 0.11), None, {"segments": 10, "rings": 8})],
            ["Eyes"],
            {"DEF-head": 1.0},
        )
        parts["pupil_" + side] = part(
            "Pupil_" + side,
            [("sphere", (0.12 * sign, -0.367, 1.683), (0.05, 0.038, 0.056), None, {"segments": 8, "rings": 6})],
            ["Pupil"],
            {"DEF-head": 1.0},
        )

    # Шея: короткая, голова «сидит» прямо на плечах.
    parts["neck"] = part(
        "Neck",
        [("cylinder", (0.0, 0.005, 1.40), (0.10, 0.10, 0.14), None, {"segments": 10})],
        ["Stripes"],
        {"DEF-neck": 1.0},
    )

    # Тело: один «боб» от бёдер до плеч, полосы рубашки — материалами по граням.
    parts["torso"] = part(
        "Torso",
        [("tube", None, None, None, {
            "start": (0.0, 0.0, 0.78),
            "end": (0.0, 0.0, 1.46),
            "profile": [
                (0.000, 0.252), (0.125, 0.284), (0.250, 0.300), (0.375, 0.302),
                (0.500, 0.294), (0.625, 0.276), (0.750, 0.250), (0.875, 0.220),
                (1.000, 0.192),
            ],
            "rings": 16,
            "segments": 14,
            "squash": 0.88,
        })],
        ["Stripes", "Accent"],
        _torso_weights,
        bands=lambda co: _ring_band(co.z - 0.78, 0.68 / 16.0, 3),
    )

    # Низ тела: закрывает трубу снизу и даёт объём под регдолл.
    parts["pelvis"] = part(
        "Pelvis",
        [("sphere", (0.0, 0.0, 0.80), (0.248, 0.218, 0.155), None, {"segments": 14, "rings": 8})],
        ["Pants"],
        {"DEF-hips": 1.0},
    )

    for side, sign in (("L", 1.0), ("R", -1.0)):
        # Рука: плечо, труба рукава до локтя, локоть, предплечье, варежка.
        parts["shoulder_" + side] = part(
            "Shoulder_" + side,
            [("sphere", (0.195 * sign, 0.045, 1.40), (0.15, 0.148, 0.148), None, {"segments": 10, "rings": 8})],
            ["Stripes"],
            {"DEF-upper_arm." + side: 1.0},
        )
        parts["upperarm_" + side] = part(
            "UpperArm_" + side,
            [("tube", None, None, None, {
                "start": (0.20 * sign, 0.065, 1.441),
                "end": (0.466 * sign, 0.065, 1.441),
                "r0": 0.118,
                "r1": 0.105,
                "rings": 10,
                "segments": 10,
            })],
            ["Stripes", "Accent"],
            {"DEF-upper_arm." + side: 1.0},
            bands=lambda co: _ring_band(abs(co.x) - 0.20, 0.0266, 3),
        )
        parts["elbow_" + side] = part(
            "Elbow_" + side,
            [("sphere", (0.466 * sign, 0.065, 1.441), (0.106, 0.104, 0.104), None, {"segments": 10, "rings": 8})],
            ["Stripes"],
            {"DEF-forearm." + side: 1.0},
        )
        parts["forearm_" + side] = part(
            "Forearm_" + side,
            [("tube", None, None, None, {
                "start": (0.466 * sign, 0.065, 1.441),
                "end": (0.745 * sign, 0.065, 1.441),
                "r0": 0.102,
                "r1": 0.094,
                "rings": 10,
                "segments": 10,
            })],
            ["Stripes", "Accent"],
            {"DEF-forearm." + side: 1.0},
            bands=lambda co: _ring_band(abs(co.x) - 0.466, 0.0279, 3),
        )
        parts["hand_" + side] = part(
            "Hand_" + side,
            [("sphere", (0.82 * sign, 0.062, 1.438), (0.128, 0.122, 0.132), None, {"segments": 10, "rings": 8})],
            ["Gloves"],
            {"DEF-hand." + side: 1.0},
        )

        # Нога: труба бедра, колено, труба голени, ботинок с носком.
        parts["thigh_" + side] = part(
            "Thigh_" + side,
            [("tube", None, None, None, {
                "start": (0.105 * sign, 0.0, 0.98),
                "end": (0.105 * sign, 0.0, 0.545),
                "r0": 0.160,
                "r1": 0.138,
                "rings": 6,
                "segments": 12,
            })],
            ["Pants"],
            {"DEF-thigh." + side: 1.0},
        )
        parts["knee_" + side] = part(
            "Knee_" + side,
            [("sphere", (0.105 * sign, 0.0, 0.545), (0.136, 0.136, 0.136), None, {"segments": 10, "rings": 8})],
            ["Pants"],
            {"DEF-shin." + side: 1.0},
        )
        parts["shin_" + side] = part(
            "Shin_" + side,
            [("tube", None, None, None, {
                "start": (0.105 * sign, 0.0, 0.56),
                "end": (0.105 * sign, 0.012, 0.13),
                "r0": 0.130,
                "r1": 0.108,
                "rings": 6,
                "segments": 12,
            })],
            ["Pants"],
            {"DEF-shin." + side: 1.0},
        )
        parts["boot_" + side] = part(
            "Boot_" + side,
            [
                ("sphere", (0.105 * sign, -0.02, 0.105), (0.116, 0.178, 0.116), None, {"segments": 10, "rings": 8}),
                ("sphere", (0.105 * sign, -0.205, 0.08), (0.104, 0.104, 0.08), None, {"segments": 8, "rings": 6}),
            ],
            ["Boots"],
            {"DEF-foot." + side: 1.0},
        )

    return parts


def ensure_armature():
    armature = bpy.data.objects.get(ARMATURE_NAME)
    if armature and armature.type == "ARMATURE":
        return armature
    if not PROTOTYPE_GLB.exists():
        raise FileNotFoundError("нет скелета: %s" % PROTOTYPE_GLB)
    bpy.ops.import_scene.gltf(filepath=str(PROTOTYPE_GLB))
    armature = bpy.data.objects.get(ARMATURE_NAME)
    if armature is None:
        raise RuntimeError("в прототипе не нашёлся скелет %s" % ARMATURE_NAME)
    # Блокаут прототипа и случайный куб в нём не нужны — оставляем только скелет.
    for obj in list(bpy.data.objects):
        if obj is not armature and obj.type == "MESH":
            bpy.data.objects.remove(obj, do_unlink=True)
    # Трансформ арматуры НЕ обнуляем: импортёр glTF заводит её с поворотом +90° по X
    # (Y-up модели → Z-up Blender). Если его снять, кости окажутся «лёжа», и хотя в
    # rest-позе меш стоит прямо, любая анимация UAL повернёт тело на бок — ровно та
    # проблема, что уже чинилась 2026-11-30 (коммит b21be8e: «персонаж лежал, потому что
    # у рига другой roll костей»). Скелет UAL и меш живут в одном пространстве, если
    # трансформ арматуры остаётся таким, каким его сделал импортёр.
    return armature


def build():
    """Пересобирает меш персонажа и привязывает его к скелету. Возвращает статистику."""
    armature = ensure_armature()
    # Файл — только исходник персонажа: чужие меши (блокаут прототипа) убираем.
    for obj in list(bpy.data.objects):
        if obj.type == "MESH":
            bpy.data.objects.remove(obj, do_unlink=True)
    _purge()

    parts = build_parts()

    # Сливаем детали в один меш: веса по костям и материалы переносятся при join.
    bpy.ops.object.select_all(action="DESELECT")
    ordered = [parts[name] for name in sorted(parts)]
    for obj in ordered:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = ordered[0]
    bpy.ops.object.join()
    mesh_obj = bpy.context.view_layer.objects.active
    _purge()
    mesh_obj.name = MESH_NAME
    mesh_obj.data.name = MESH_NAME

    # В начале координат, скелет в T-позе; модификатор несёт деформацию.
    mesh_obj.location = (0.0, 0.0, 0.0)
    mesh_obj.parent = armature
    mesh_obj.matrix_parent_inverse = armature.matrix_world.inverted()
    modifier = mesh_obj.modifiers.get("Armature")
    if modifier is None:
        modifier = mesh_obj.modifiers.new("Armature", "ARMATURE")
    modifier.object = armature
    modifier.use_vertex_groups = True

    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = mesh_obj
    _unwrap(mesh_obj)

    tris = sum(len(p.vertices) - 2 for p in mesh_obj.data.polygons)
    return {
        "object": mesh_obj.name,
        "verts": len(mesh_obj.data.vertices),
        "faces": len(mesh_obj.data.polygons),
        "tris": tris,
        "materials": [slot.material.name for slot in mesh_obj.material_slots],
        "groups": len(mesh_obj.vertex_groups),
        "height": round(max(v.co.z for v in mesh_obj.data.vertices) - min(v.co.z for v in mesh_obj.data.vertices), 3),
    }


def skin_check(bend=35.0):
    """Ставит проверочную позу: руки вниз, колени согнуты — видно веса на сгибах."""
    armature = bpy.data.objects[ARMATURE_NAME]
    for bone in armature.pose.bones:
        bone.rotation_mode = "XYZ"
        bone.rotation_euler = (0.0, 0.0, 0.0)
    pose = armature.pose.bones
    for side, sign in (("L", 1.0), ("R", -1.0)):
        pose["DEF-upper_arm." + side].rotation_euler = (0.0, math.radians(70.0) * sign, 0.0)
        pose["DEF-forearm." + side].rotation_euler = (0.0, 0.0, math.radians(-35.0))
        pose["DEF-thigh." + side].rotation_euler = (math.radians(-bend * 0.6), 0.0, 0.0)
        pose["DEF-shin." + side].rotation_euler = (math.radians(bend * 1.1), 0.0, 0.0)
        pose["DEF-foot." + side].rotation_euler = (math.radians(-bend * 0.5), 0.0, 0.0)
    pose["DEF-spine.002"].rotation_euler = (math.radians(-6.0), 0.0, 0.0)
    pose["DEF-head"].rotation_euler = (math.radians(6.0), 0.0, math.radians(12.0))
    bpy.context.view_layer.update()


def rest_check():
    armature = bpy.data.objects[ARMATURE_NAME]
    for bone in armature.pose.bones:
        bone.rotation_mode = "XYZ"
        bone.rotation_euler = (0.0, 0.0, 0.0)
    bpy.context.view_layer.update()


def _unwrap(mesh_obj):
    """UV-развёртка: без неё скины могут быть только цветными, а не «нарисованными»."""
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.02)
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")


def _purge():
    try:
        bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=False, do_recursive=True)
    except (AttributeError, RuntimeError):
        pass


def export(strip_actions=True):
    """Сохраняет исходник .blend и экспортирует .glb со скелетом.

    Анимации в файл персонажа не идут: клипы UAL лежат отдельно
    (`assets/models/animations/ual_standard.glb`) и надеваются на тот же скелет
    по именам костей (`scripts/player/player_animator.gd`).
    """
    mesh_obj = bpy.data.objects[MESH_NAME]
    armature = bpy.data.objects[ARMATURE_NAME]
    rest_check()
    _purge()
    if strip_actions:
        for action in list(bpy.data.actions):
            bpy.data.actions.remove(action)

    BLEND_PATH.parent.mkdir(parents=True, exist_ok=True)
    GLB_PATH.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))

    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    armature.select_set(True)
    bpy.context.view_layer.objects.active = armature
    bpy.ops.export_scene.gltf(
        filepath=str(GLB_PATH),
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_animations=False,
        export_yup=True,
    )
    return {
        "blend": str(BLEND_PATH),
        "glb": str(GLB_PATH),
        "blend_bytes": BLEND_PATH.stat().st_size,
        "glb_bytes": GLB_PATH.stat().st_size,
    }
