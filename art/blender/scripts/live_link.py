"""Мост «живой Blender»: управление GUI-сессией Blender по локальному сокету.

Зачем: моделирование идёт в обычном (не headless) Blender, а код в него приходит
от агента. Скрипт поднимает TCP-сервер на 127.0.0.1:<port>; клиент
(`tools/blender_live.py`) присылает строку JSON `{"code": "..."}` и получает
`{"ok": true, "result": ..., "out": "..."}` или `{"ok": false, "error": "..."}`.

Код исполняется в главном потоке Blender через таймер, поэтому любые `bpy`-операции
безопасны: из фонового потока их вызывать нельзя.

Запуск (Blender 3.x, обычный оконный режим):

    blender.exe --python art/blender/scripts/live_link.py -- --port 9877

Сервер живёт, пока живёт Blender; из него можно сохранять .blend и экспортировать .glb.
"""

import io
import json
import os
import queue
import socketserver
import sys
import threading
import traceback

import bpy

DEFAULT_PORT = 9877
JOBS = queue.Queue()


def _jsonable(value):
    if value is None:
        return None
    try:
        json.dumps(value)
        return value
    except (TypeError, ValueError):
        return repr(value)


def _redraw():
    try:
        for area in bpy.context.screen.areas:
            area.tag_redraw()
    except Exception:
        pass


def _tick():
    """Выполняет один запрос в главном потоке и возвращает интервал до следующего."""
    try:
        code, box = JOBS.get_nowait()
    except queue.Empty:
        return 0.1

    buffer = io.StringIO()
    saved = (sys.stdout, sys.stderr)
    sys.stdout = sys.stderr = buffer
    ok, result, error = True, None, None
    try:
        scope = {"bpy": bpy, "__name__": "__live_link__"}
        exec(compile(code, "<live_link>", "exec"), scope)
        result = scope.get("__result__")
    except BaseException:
        ok, error = False, traceback.format_exc()
    finally:
        sys.stdout, sys.stderr = saved

    box.put({"ok": ok, "result": _jsonable(result), "error": error, "out": buffer.getvalue()})
    _redraw()
    return 0.1


class _Handler(socketserver.StreamRequestHandler):
    def handle(self):
        raw = self.rfile.readline()
        if not raw:
            return
        try:
            request = json.loads(raw.decode("utf-8"))
        except Exception as exc:  # noqa: BLE001 - клиент присылает что угодно
            self._reply({"ok": False, "error": "bad request: %s" % exc})
            return

        if request.get("ping"):
            self._reply({"ok": True, "result": {"blender": bpy.app.version_string}})
            return

        box = queue.Queue()
        JOBS.put((request.get("code", ""), box))
        try:
            payload = box.get(timeout=float(request.get("timeout", 900)))
        except queue.Empty:
            payload = {"ok": False, "error": "timeout: Blender не выполнил код"}
        self._reply(payload)

    def _reply(self, payload):
        self.wfile.write((json.dumps(payload) + "\n").encode("utf-8"))
        self.wfile.flush()


class _Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


def start(port=DEFAULT_PORT):
    """Поднимает сервер и таймер. Повторный вызов с тем же портом безопасен."""
    if getattr(bpy.app, "timers", None) is None:
        raise RuntimeError("bpy.app.timers недоступен: это не GUI-сессия Blender")
    server = _Server(("127.0.0.1", int(port)), _Handler)
    threading.Thread(target=server.serve_forever, name="live_link", daemon=True).start()
    if not bpy.app.timers.is_registered(_tick):
        bpy.app.timers.register(_tick, first_interval=0.1)
    print("LIVE_LINK READY port=%s" % port)
    return server


def _port_from_argv(argv):
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    else:
        argv = []
    for index, item in enumerate(argv):
        if item in ("--port", "-p") and index + 1 < len(argv):
            return int(argv[index + 1])
    return int(os.environ.get("DH_BLENDER_PORT", DEFAULT_PORT))


if __name__ == "__main__":
    start(_port_from_argv(sys.argv))
