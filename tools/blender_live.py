"""Клиент «живого Blender»: отправить код в GUI-сессию (см. art/blender/scripts/live_link.py).

Примеры:

    python tools/blender_live.py --ping
    python tools/blender_live.py --code "print(bpy.context.scene.name)"
    python tools/blender_live.py --file art/blender/scripts/character_build.py

Код выполняется в главном потоке Blender; значение переменной `__result__`
возвращается как JSON, stdout/stderr — печатаются рядом.
"""

import argparse
import json
import socket
import sys


def send(code, port=9877, timeout=900.0, ping=False):
    request = {"ping": True} if ping else {"code": code, "timeout": timeout}
    with socket.create_connection(("127.0.0.1", port), timeout=10) as sock:
        sock.settimeout(timeout + 30.0)
        sock.sendall((json.dumps(request) + "\n").encode("utf-8"))
        chunks = []
        while True:
            data = sock.recv(65536)
            if not data:
                break
            chunks.append(data)
            if data.endswith(b"\n"):
                break
    return json.loads(b"".join(chunks).decode("utf-8"))


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=9877)
    parser.add_argument("--timeout", type=float, default=900.0)
    parser.add_argument("--ping", action="store_true", help="проверить, что мост жив")
    source = parser.add_mutually_exclusive_group()
    source.add_argument("--code", help="код на Python для Blender")
    source.add_argument("--file", help="файл с кодом на Python")
    args = parser.parse_args(argv)

    if args.ping:
        code = ""
    elif args.file:
        with open(args.file, encoding="utf-8") as handle:
            code = handle.read()
    elif args.code:
        code = args.code
    else:
        parser.error("нужен один из вариантов: --ping, --code, --file")
        return 2

    try:
        reply = send(code, port=args.port, timeout=args.timeout, ping=args.ping)
    except OSError as exc:
        print("мост недоступен: %s" % exc, file=sys.stderr)
        return 1

    if reply.get("out"):
        print(reply["out"], end="")
    if not reply.get("ok"):
        print(reply.get("error", "ошибка без текста"), file=sys.stderr)
        return 1
    if reply.get("result") is not None:
        print(json.dumps(reply["result"], ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
