"""Патч скелета в .glb: вернуть корневой кости ориентацию рига UAL, не сдвинув скелет.

Зачем: Blender 3.3 при кругосветке «импорт glTF → экспорт glTF» теряет поворот корневой
кости (-90° по X: импортёр кладёт на неё перевод Y-up→Z-up, а экспортёр пишет ноль).
Остальные 52 кости совпадают с UAL бит в бит, а без этого поворота анимация UAL кладёт
тело на бок — так персонаж «лежал» и 2026-11-30 (коммит b21be8e), и снова после пересборки
модели 2026-12-05.

Правим только локальные повороты: корню ставим -90° по X, а его прямым детям — обратный
поворот. Мировые rest-позы костей при этом не меняются, поэтому bind-матрицы меша (IBMs)
пересчитывать не нужно.

    python tools/fix_glb_skeleton_root.py assets/models/character_thief.glb

Идемпотентно: если корень уже повёрнут как надо, файл не переписывается.
"""

import json
import struct
import sys
from pathlib import Path

ROOT_BONE = "root"
# -90° по X (x, y, z, w)
ROOT_ROTATION = (-0.7071067811865476, 0.0, 0.0, 0.7071067811865476)
# +90° по X — обратный поворот для прямых детей корня
INVERSE_ROTATION = (0.7071067811865476, 0.0, 0.0, 0.7071067811865476)
TOLERANCE = 1e-4


def _read_glb(path):
    data = path.read_bytes()
    magic, version, length = struct.unpack_from("<III", data, 0)
    if magic != 0x46546C67:
        raise SystemExit("не GLB: %s" % path)
    offset = 12
    chunks = []
    while offset < length:
        chunk_length, chunk_type = struct.unpack_from("<II", data, offset)
        offset += 8
        chunks.append((chunk_type, data[offset:offset + chunk_length]))
        offset += chunk_length
    gltf = json.loads(next(chunk for kind, chunk in chunks if kind == 0x4E4F534A).decode("utf-8"))
    binary = bytearray(next((chunk for kind, chunk in chunks if kind == 0x004E4942), b""))
    return gltf, binary, version


def _write_glb(path, gltf, binary, version):
    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    json_bytes += b" " * ((4 - len(json_bytes) % 4) % 4)
    payload = bytes(binary)
    payload += b"\x00" * ((4 - len(payload) % 4) % 4)
    total = 12 + 8 + len(json_bytes) + (8 + len(payload) if payload else 0)
    with path.open("wb") as out:
        out.write(struct.pack("<III", 0x46546C67, version, total))
        out.write(struct.pack("<II", len(json_bytes), 0x4E4F534A))
        out.write(json_bytes)
        if payload:
            out.write(struct.pack("<II", len(payload), 0x004E4942))
            out.write(payload)


def _multiply(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return (
        aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz,
    )


def main(path_arg):
    path = Path(path_arg)
    gltf, binary, version = _read_glb(path)

    roots = [i for i, node in enumerate(gltf["nodes"]) if node.get("name") == ROOT_BONE]
    if not roots:
        raise SystemExit("в файле нет кости %s" % ROOT_BONE)
    root_index = roots[0]
    root = gltf["nodes"][root_index]
    current = tuple(root.get("rotation", (0.0, 0.0, 0.0, 1.0)))
    if max(abs(a - b) for a, b in zip(current, ROOT_ROTATION)) < TOLERANCE:
        print("корень уже с нужным поворотом — патч не нужен")
        return 0
    if max(abs(a - b) for a, b in zip(current, (0.0, 0.0, 0.0, 1.0))) > TOLERANCE:
        raise SystemExit("неожиданный поворот корня: %s" % (current,))

    root["rotation"] = list(ROOT_ROTATION)
    # Прямые дети корня заданы в его системе: поворот их позиции/ориентации обратным
    # поворотом сохраняет мировые rest-позы костей (то же, что делает риг UAL).
    for child_index in root.get("children", []):
        child = gltf["nodes"][child_index]
        before_rotation = tuple(child.get("rotation", (0.0, 0.0, 0.0, 1.0)))
        after = _multiply(INVERSE_ROTATION, before_rotation)
        length = sum(v * v for v in after) ** 0.5
        child["rotation"] = [v / length for v in after]

        before_translation = tuple(child.get("translation", (0.0, 0.0, 0.0)))
        x, y, z = before_translation
        # Поворот +90° по X: (y, z) -> (-z, y)
        child["translation"] = [x, -z, y]
        print("  %s: t %s -> %s, r %s -> %s" % (
            child.get("name"),
            [round(v, 4) for v in before_translation], [round(v, 4) for v in child["translation"]],
            [round(v, 4) for v in before_rotation], [round(v, 4) for v in child["rotation"]]))

    _write_glb(path, gltf, binary, version)
    print("корень %s повёрнут на -90° по X, дети скомпенсированы: %s" % (ROOT_BONE, path))
    return 0


if __name__ == "__main__":
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    raise SystemExit(main(sys.argv[1]))
