"""Сцена для проверки моделей в «живом» Blender: нейтральный свет, камера, рендер видов.

Используется из GUI-сессии через мост `art/blender/scripts/live_link.py`:

    import dh_stage; dh_stage.reset_scene(); ...; dh_stage.render_views("reports/blender/doc")

Рендер идёт движком Workbench (плоские цвета материалов, студийный свет) — он
мгновенный и показывает силуэт и пропорции без настройки освещения. Для финальных
кадров можно передать engine="BLENDER_EEVEE".
"""

import math
import os

import bpy
from mathutils import Vector

VIEW_DIRECTIONS = {
    "front": (0.0, -1.0, 0.0),
    "back": (0.0, 1.0, 0.0),
    "left": (-1.0, 0.0, 0.0),
    "right": (1.0, 0.0, 0.0),
    "3q": (-0.85, -0.85, 0.3),
    "hero": (-0.5, -1.0, 0.18),
}


def reset_scene(save_bridge=True):
    """Пустая сцена без перезагрузки файла (перезагрузка убила бы мост)."""
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for collection in list(bpy.data.collections):
        bpy.data.collections.remove(collection)
    for datablocks in (
        bpy.data.meshes,
        bpy.data.materials,
        bpy.data.armatures,
        bpy.data.actions,
        bpy.data.curves,
        bpy.data.cameras,
        bpy.data.lights,
        bpy.data.node_groups,
    ):
        for block in list(datablocks):
            try:
                datablocks.remove(block)
            except (RuntimeError, ReferenceError):
                pass
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene.render.fps = 30
    if scene.world is None:
        scene.world = bpy.data.worlds.new("World")
    scene.world.use_nodes = True
    background = scene.world.node_tree.nodes.get("Background")
    if background:
        background.inputs[0].default_value = (0.18, 0.19, 0.21, 1.0)
        background.inputs[1].default_value = 1.0
    return scene


def collection(name):
    coll = bpy.data.collections.get(name)
    if coll is None:
        coll = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(coll)
    return coll


def _link_to(obj, coll):
    for owner in list(obj.users_collection):
        owner.objects.unlink(obj)
    coll.objects.link(obj)


def setup_lighting(coll=None):
    """Мягкий трёхточечный свет: ключевой, заполняющий, контровой."""
    coll = coll or collection("STAGE")
    specs = (
        ("Key", (-2.4, -2.8, 3.0), 350.0, 2.2),
        ("Fill", (2.8, -1.6, 1.6), 120.0, 2.6),
        ("Rim", (0.6, 3.0, 2.4), 220.0, 2.0),
    )
    made = []
    for name, location, power, size in specs:
        data = bpy.data.lights.new(name, type="AREA")
        data.energy = power
        data.size = size
        obj = bpy.data.objects.new(name, data)
        obj.location = location
        _link_to(obj, coll)
        made.append(obj)
    return made


def setup_camera(coll=None):
    coll = coll or collection("STAGE")
    data = bpy.data.cameras.new("Camera")
    obj = bpy.data.objects.new("Camera", data)
    _link_to(obj, coll)
    bpy.context.scene.camera = obj
    return obj


def world_bounds(objects):
    points = []
    for obj in objects:
        if obj.type not in {"MESH", "ARMATURE"}:
            continue
        for corner in obj.bound_box:
            points.append(obj.matrix_world @ Vector(corner))
    if not points:
        return Vector((0, 0, 0)), Vector((0, 0, 0))
    low = Vector((min(p.x for p in points), min(p.y for p in points), min(p.z for p in points)))
    high = Vector((max(p.x for p in points), max(p.y for p in points), max(p.z for p in points)))
    return low, high


def _frame_camera(camera, center, size, direction):
    distance = size * 6.0 + 2.0
    offset = Vector(direction).normalized() * distance
    camera.location = center + offset + Vector((0.0, 0.0, size * 0.15))
    look = center - camera.location
    camera.rotation_euler = look.to_track_quat("-Z", "Y").to_euler()
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = size * 1.12


def render(path, view="front", objects=None, engine="BLENDER_WORKBENCH", resolution=960,
           transparent=False, samples=64):
    """Рендер одного вида в PNG. Возвращает путь файла."""
    scene = bpy.context.scene
    objects = objects if objects is not None else [o for o in bpy.data.objects if o.type == "MESH"]
    low, high = world_bounds(objects)
    center = (low + high) / 2.0
    size = max((high - low).length, 0.4)

    camera = bpy.context.scene.camera or setup_camera()
    _frame_camera(camera, center, size, VIEW_DIRECTIONS.get(view, VIEW_DIRECTIONS["front"]))

    scene.render.engine = engine
    scene.render.resolution_x = resolution
    scene.render.resolution_y = resolution
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = transparent
    scene.render.image_settings.file_format = "PNG"
    if engine == "BLENDER_WORKBENCH":
        shading = scene.display.shading
        shading.light = "STUDIO"
        shading.color_type = "MATERIAL"
        shading.show_shadows = True
        shading.show_cavity = True
        shading.cavity_type = "BOTH"
        shading.curvature_ridge_factor = 1.0
        scene.display.render_aa = "8"
    if engine == "BLENDER_EEVEE" and not any(o.type == "LIGHT" for o in bpy.data.objects):
        setup_lighting()

    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    scene.render.filepath = os.path.abspath(path)
    bpy.ops.render.render(write_still=True)
    return scene.render.filepath


def render_views(prefix, views=("front", "left", "back", "3q"), objects=None, **kwargs):
    files = []
    for view in views:
        files.append(render("%s-%s.png" % (prefix, view), view=view, objects=objects, **kwargs))
    return files
