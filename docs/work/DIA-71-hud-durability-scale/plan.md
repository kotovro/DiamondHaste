# DIA-71 — Шкала прочности алмаза в HUD: план

Статус: черновик; H2 не требуется (нет RPC, сети, новых автозагрузок, слоёв физики и
формата сохранения; `project.godot` не меняется)
Основание: карточка `docs/work/DIA-71-hud-durability-scale/card.md`; `DESIGN.md`,
«Интерфейс»; техрешение T-37 (числа и цвета — в конфиге).

## Слои

| Слой | Что | Где |
|---|---|---|
| Данные | новые поля `HudConfig`: `durability_segments`, `durability_smooth`, три цвета | `scripts/ui/hud_config.gd`, `data/hud_config.tres` |
| Логика | правило «сколько делений горит» и «сколько трещин» | `HudDurabilityScale.filled_segments()` (`RefCounted`-статика, без узлов) |
| Вид | значок алмаза (рисунок кодом) и сборка делений/полосы | `HudDurabilityIcon` (`Control`), `HudDurabilityScale` (`HBoxContainer`) |
| Сборка | HUD создаёт шкалу в `_ready`, обновляет по `Diamond.durability_changed` | `scripts/ui/hud.gd`, узел `UI/HUD/DurabilityScale` в `scenes/main.tscn` |

Своей сцены у HUD нет (он определён в `main.tscn`), поэтому шкала — отдельный `Control`
без узлов в сцене: он собирает детей сам в `setup(config)`. Так вид проверяется без
загрузки `main.tscn`.

## Контракты

`HudConfig` (новые поля, читают HUD и шкала):

| Поле | Тип | По умолчанию | Смысл |
|---|---|---|---|
| `durability_smooth` | bool | `false` | true — плавная полоса, false — деления |
| `durability_segments` | int | `5` | число делений |
| `durability_filled_color` | Color | `(0.9, 0.28, 0.29)` | горящее деление |
| `durability_empty_color` | Color | `(0.24, 0.26, 0.33)` | погасшее деление |
| `durability_icon_color` | Color | `(0.86, 0.93, 0.98)` | заливка значка |

`HudDurabilityScale`:

- `static filled_segments(current: float, maximum: float, segments: int) -> int` — чистое
  правило: деление — доля 1/segments; при `maximum <= 0` или `segments <= 0` — 0; при
  нуле прочности — 0, иначе не меньше 1.
- `setup(config: HudConfig) -> void` — собрать вид (один раз из `Hud._ready`).
- `show_value(current: float, maximum: float) -> void` — отрисовать значение.

`Hud`: `%DurabilityScale` вместо `%DurabilityLabel`; `_on_durability_changed` вызывает
`show_value`, текстового процента больше нет.

`HudFormatter.durability()` остаётся (юнит-тест DIA-52), но HUD его больше не зовёт:
ключ `hud.durability` не удаляется, чтобы не ломать .po и тест локализации.

## Кто чем владеет по сети

Ничего нового: прочность ведёт хост (T-05), HUD подписан на сигнал и только показывает.

## Файлы

- `scripts/ui/hud_config.gd`, `data/hud_config.tres`
- `scripts/ui/hud_durability_scale.gd` (новый, `HudDurabilityScale`)
- `scripts/ui/hud_durability_icon.gd` (новый, `HudDurabilityIcon`)
- `scripts/ui/hud.gd`, `scenes/main.tscn` (узел `UI/HUD/DurabilityScale`)
- `scripts/ui/README.md` (состав и API модуля)
- `tests/unit/test_hud_durability_scale.gd`, `tests/integration/test_hud_durability_view.gd`
- `CHANGELOG.md`

## Тесты

| Тест | Что проверяет |
|---|---|
| `test_hud_durability_scale` | правило делений: полная, 80 из 100, «на волосок», ноль, битые входы, больше максимума |
| `test_hud_durability_view` | вид: число делений, цвета горящего/погасшего, число трещин, плавный режим, восстановление |
| `test_localization` | новых ключей нет; старые ключи не тронуты |

## Числа-заглушки

5 делений, цвета из референса, размер значка 44 px, ширина деления 24 px — в `HudConfig`
и константах вида; подбираются на H3 и правятся в `data/hud_config.tres`.
