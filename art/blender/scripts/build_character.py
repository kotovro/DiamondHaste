"""Сборка модели персонажа без GUI: blender -b --factory-startup --python build_character.py.

Тот же конвейер, что и в живом Blender (`character.build()` → `character.export()`), но
запускается из командной строки — для CI, пересборки после правок и проверки, что модель
воспроизводится из скрипта, а не только из окна.

    "C:\\Program Files\\Blender Foundation\\Blender 3.3\\blender.exe" -b --factory-startup ^
        --python art\\blender\\scripts\\build_character.py

Аргументы после `--`: --blend <путь> (по умолчанию art/blender/character_thief.blend),
--glb <путь> (по умолчанию assets/models/character_thief.glb).
"""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402  (импорт после правки sys.path)

import character  # noqa: E402


def _arg(name: str, default: str) -> Path:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for index, item in enumerate(argv):
        if item == name and index + 1 < len(argv):
            return Path(argv[index + 1]).resolve()
    return default


def main() -> None:
    character.BLEND_PATH = _arg("--blend", character.BLEND_PATH)
    character.GLB_PATH = _arg("--glb", character.GLB_PATH)

    armature = character.ensure_armature()
    info = character.build()
    character.rest_check()

    # Проверка, что скелет стоит прямо в мире, а не «лежит» после сброса трансформа.
    head_world = armature.matrix_world @ armature.data.bones["DEF-head"].head_local
    hips_world = armature.matrix_world @ armature.data.bones["DEF-hips"].head_local
    up = (head_world - hips_world).normalized()
    if up.z < 0.9:
        raise SystemExit(
            "скелет не стоит вертикально: ось торса %s — трансформ арматуры сброшен?" % (up,)
        )

    exported = character.export()

    # Blender теряет поворот корневой кости скелета UAL при экспорте (импортёр кладёт на неё
    # перевод Y-up→Z-up, экспортёр пишет ноль). Без этого анимации UAL кладут тело на бок,
    # поэтому патч — часть сборки, а не ручной шаг. Подробности — в tools/fix_glb_skeleton_root.py.
    tools_dir = Path(__file__).resolve().parents[3] / "tools"
    sys.path.insert(0, str(tools_dir))
    import fix_glb_skeleton_root  # noqa: E402

    fix_glb_skeleton_root.main(str(character.GLB_PATH))

    print("BUILD", info)
    print("EXPORT", exported)


if __name__ == "__main__":
    main()
