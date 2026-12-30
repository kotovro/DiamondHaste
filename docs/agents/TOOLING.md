# Проверка и ревью: инструменты

Два локальных CLI и CI-обёртка, которые замыкают регламент `TEAM.md`:

- `tools/verify.py` — голова без редактора: границы файлов задачи, импорт Godot, `.uid`,
  тесты GdUnit4, сборка C# и машинно-читаемые доказательства;
- `tools/review_bundle.py` — бандл для независимого ревью и гейт `review.md`;
- `tools/ci_task.py` — находит манифесты задачи по ветке/изменениям и вызывает оба CLI в CI.

Всё написано на Python 3 только со стандартной библиотекой. Node.js не нужен. Godot нужен
для `verify`, `dotnet` — только когда в проекте появится `.csproj`. MCP-сервер в проверке
не участвует: он остаётся для интерактивной работы агента с редактором и игрой.

## Быстрый старт

```powershell
# В папке задачи docs\work\<ID>-<slug>\ должен быть verify.json.
tools\verify.cmd docs\work\DIA-71-hud-durability-scale

# После зелёного verify — бандл для ревьюера.
tools\review_bundle.cmd docs\work\DIA-71-hud-durability-scale

# Ревьюер пишет docs\work\<ID>-<slug>\review.md, затем гейт:
tools\review_bundle.cmd --check --task docs\work\DIA-71-hud-durability-scale
```

Универсальная проверка без задачи (так её запускает CI):

```powershell
python tools\verify.py
```

Проверка самих инструментов:

```powershell
python -m unittest discover -s tools\tests -p "test_*.py"
```

## Манифест задачи: `verify.json`

Лежит в папке задачи. Пример — `docs/agents/templates/verify.json`:

```json
{
  "version": 1,
  "task": "<ID>",
  "base": "dev",
  "files": [
    "scripts/<module>/<file>.gd",
    "tests/<unit|integration>/test_<name>.gd"
  ],
  "ignore": [],
  "count_ignore": ["**/*.uid", "**/*.import"],
  "max_files": 2,
  "tests": "res://tests",
  "checks": []
}
```

- `files` — объявленные файлы или шаблоны (`**` поддерживается). Для шага фичи перечисляйте
  только файлы этого шага. Переименование — старый и новый путь.
- `ignore` — то, что вообще не проверяется на границы (например, несвязанные черновики).
- `count_ignore` — что не идёт в `count` для `max_files`; по умолчанию `.uid` и `.import`.
  Если «два файла в шаге» считаются только по коду, добавьте сюда `tests/**` и
  `docs/work/**`.
- `max_files` — необязательный предел числа изменённых файлов после `count_ignore`.
- `base` — от какого коммита считать изменение. На ветке он по умолчанию берётся как
  merge-base с `origin/dev` (потом `dev`). У ветки, отведённой от другой фичи, укажите
  основание явно.
- `tests` — цель GdUnit4, по умолчанию `res://tests`.
- `checks` — дополнительные команды массивом аргументов, без shell:
  `{"name": "...", "command": ["python", "tools/foo.py"]}`. Подстановки: `{python}` —
  текущий интерпретатор Python, `{root}` — корень репозитория.

Боковые файлы объявленного файла (`.uid`, `.import`) разрешены автоматически. Сам
`verify.json` и каталог доказательств в границы не считаются. Каталог `docs/work/<папка>/verify`
по умолчанию создаётся под задачей. Его содержимое — доказательства, а не код; его можно
закоммитить как доказательство или добавить в `.gitignore` — границы его не считают.

## Что делает `verify.py`

1. **Границы.** `git diff --name-status -z -M` от merge-base плюс неотслеживаемые файлы.
   Каждый путь должен совпасть с `files`, `ignore` или быть боковым файлом объявленного.
   Отдельно считается `max_files`.
2. **Импорт.** `godot --headless --path . --import`. Ненулевой код возврата или строки
   `SCRIPT ERROR`, `Parse Error`, `Compile Error`, `Failed to load script` — провал.
3. **UID.** У каждого `.gd`, `.cs`, `.gdshader`, `.gdshaderinc` вне `addons/` должен быть
   `.uid` рядом. После импорта Godot его создаёт; новый скрипт коммитится вместе с `.uid`.
4. **Тесты.** Запускает тот же `tools/run_tests.py` (GdUnit4), без повторного импорта.
   Новый JUnit-отчёт обязан появиться и содержать больше нуля тест-кейсов. Ноль тестов —
   провал, а не пропуск. Отчёт сливается в `junit.xml`.
5. **C#.** Если вне `addons/` есть `.csproj` — `dotnet build` каждого проекта. `.cs` без
   `.csproj` — провал. Если C#-проекта нет — проверка N/A. Сейчас это проверка сборки и
   `.uid`; анализ исходников C# отдельными правилами ещё не входит.
6. **Дополнительные команды** из `checks`.

Коды выхода: `0` — всё обязательное прошло; `1` — проверка провалилась; `2` — проверку
нельзя было выполнить (нет Godot, плохой манифест, устаревшая база, ошибка инструмента).
Пропуск и «не применяется» не выдаются за `PASS`: N/A допустим только там, где проверка
действительно не нужна (например, C#-проекта нет).

Доказательства в `<task>/verify`:

- `verify.json` — итог и все проверки структурированно;
- `verify.log` — ход проверки;
- `import.log`, `tests.log`, `dotnet*.log`, `check-*.log` — полный вывод;
- `junit.xml` — слитый JUnit отчёт.

## Ревью

`tools/review_bundle.py --task <папка>` требует зелёный `verify.json` для текущего коммита.
Проверяйте и собирайте бандл на том коммите, который ревьюится; после нового коммита
`verify` нужно запустить снова. Бандл по умолчанию — `reports/review/<папка задачи>/`.
В него входят:

- `task/` — карточка, план, решения, `qa-manual.md`;
- `acceptance.md` — раздел «Критерии приёмки» из карточки;
- `diff.patch`, `diffstat.txt`, `commits.txt`, `untracked/` — изменение;
- `evidence/verify.json`, `junit.xml` и логи;
- `shots/` — снимки, если они есть в папке задачи;
- `README.md`, `review-template.md`, `manifest.json`.

Переписки автора в бандле нет. Ревьюер — **другой человек или свежий агент**; он читает
бандл и репозиторий, но не переписку реализации, и пишет `docs/work/<папка>/review.md` по
шаблону. В строке `Ветка / коммит` должен быть текущий коммит.

Гейт:

```powershell
python tools\review_bundle.py --check --task docs\work\<ID>-<slug>
```

Он проверяет: бандл собран для текущего коммита и папки задачи; границы всё ещё проходят;
рабочее дерево не изменилось с момента проверки; доказательства зелёные; ревью существует,
последний `Вердикт:` — «одобрено», в строке `Ветка / коммит` текущий коммит, раздел
«Проверка запуском» не пуст. Результат пишется в `gate.json`.

Что гейт доказать **не может**: что ревьюер — не тот же человек/агент. Это правило
процесса. Технически `verify` можно запустить в том же контексте; отдельный ревьюер нужен
по `TEAM.md`. Флаги `--allow-failed` и `--allow-stale` у `review_bundle.py` нужны только для
разбора; гейт всё равно требует зелёный `verify.json` для текущего коммита.

## CI

`.github/workflows/tests.yml` запускает на Windows и Linux:

- тесты самих инструментов (`python -m unittest discover -s tools/tests ...`);
- универсальный `python tools/verify.py` (без границ задачи).

`.github/workflows/task-gate.yml` — CI-контур задачи. Он ищет манифест по имени ветки
`feature/<папка>` и по изменённым `docs/work/*/verify.json`, затем:

- на push в feature-ветку: `verify` с границами файлов;
- на pull request (и ручном запуске): `verify`, сборка бандла и гейт `review.md`;
- если `verify.json` не найден, шаг проходит без проверки (opt-in).

На pull request task gate берёт **head-коммит ветки**, а не синтетический merge-коммит:
`review.md` называет коммит, который ревьюили. Форк-PR без секретов моделей пропускает
этот job (обычный `Tests` остаётся). Для локального повторения:

```powershell
python tools\ci_task.py discover --base origin/dev --branch feature/<ID>-<slug>
python tools\ci_task.py verify --base origin/dev --branch feature/<ID>-<slug>
python tools\ci_task.py review --base origin/dev --branch feature/<ID>-<slug>
```

Сейчас в обоих workflow стоит `use-dotnet: false`. Когда в проекте появится `.csproj`,
включите `use-dotnet: true`, иначе шаг `dotnet build` в CI не сможет выполниться.

## Откуда взяты части (MIT)

Код оригинальный; из перечисленных MIT-проектов взяты идеи и проверенные правила:

- [juannobrega/godot-4-for-claude-code](https://github.com/juannobrega/godot-4-for-claude-code) —
  лестница проверок, скан вывода движка при нулевом exit code, обязательное наличие
  тест-кейсов, `.uid`.
- [prentice7725/hf-game-studio](https://github.com/prentice7725/hf-game-studio) —
  `scope.paths`, предел файлов, изоляция ревью от автора, доказательства у задачи.
- [Richy-was-here/gg-godot](https://github.com/Richy-was-here/gg-godot) — ворота проверки и
  идея владения файлами.
- [laaielichter/Godotwright](https://github.com/laaielichter/Godotwright) — проверка `.uid`
  и учёт сборки C# через `dotnet`.

Лицензия-ограничение одного из найденных MCP-серверов (Community License, не MIT) здесь
не используется: в `verify` и `review_bundle` нет его кода.
