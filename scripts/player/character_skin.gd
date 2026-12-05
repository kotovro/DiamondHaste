class_name CharacterSkin
extends Resource
## Скин персонажа: цвета по слотам модели (DIA-XX).
##
## Слот — это имя материала в `assets/models/character_thief.glb`: `Mask` (маска-капюшон),
## `Accent` (цвет-слот игрока — полосы свитера), `Stripes` (чёрная рубашка), `Pants`,
## `Gloves`, `Boots`, `Eyes`, `Pupil`. Добавили слот в модели — он сразу доступен в скине,
## код менять не нужно. Скин хранится в `data/skins/*.tres`, накладывает его
## `CharacterSkinApplier`.

## Слоты, без которых скин неполный. `Mask` и `Accent` — те, что различают игроков
## в кадре; тест содержимого проверяет и их, и то, что они есть в модели.
const REQUIRED_SLOTS: Array[StringName] = [&"Mask", &"Accent"]

## Идентификатор в каталоге скинов (латиницей, без пробелов), например `host`.
@export var id: StringName = &"default"
## Название для интерфейса выбора скина; пусто — показываем `id`.
@export var display_name := ""
## Цвета по слотам: `{&"Mask": Color(...), &"Accent": Color(...)}`. Слота нет —
## материал остаётся таким, каким пришёл из .glb.
@export var colors: Dictionary = {}


## Цвет слота; `fallback`, если скин слот не задаёт.
func color_for(slot: StringName, fallback := Color.WHITE) -> Color:
	var value: Variant = colors.get(slot)
	if value is Color:
		return value
	return fallback


func has_color(slot: StringName) -> bool:
	return colors.get(slot) is Color


## Все ли обязательные слоты заданы.
func is_complete() -> bool:
	for slot: StringName in REQUIRED_SLOTS:
		if not has_color(slot):
			return false
	return true


## Имя для интерфейса: `display_name`, иначе `id`.
func title() -> String:
	return display_name if not display_name.is_empty() else String(id)


## Заданные слоты — для интерфейса и тестов, по алфавиту.
##
## Отдаём строки, а не `StringName`: сортировка массива `StringName` и конструктор
## `StringName(значение_из_словаря)` ведут себя по-разному на Windows и Linux — на CI
## (Linux) элементы приезжали склеенными («AccentMask»). Строки сортируются одинаково
## везде; в `StringName` их при необходимости переводит вызывающий.
func slots() -> PackedStringArray:
	var names := PackedStringArray()
	for key: Variant in colors.keys():
		names.append(String(key))
	names.sort()
	return names
