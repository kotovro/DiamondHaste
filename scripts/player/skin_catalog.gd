class_name SkinCatalog
extends Resource
## Каталог скинов персонажа: какие скины получают хост и клиент (DIA-XX).
##
## Хранится в `data/skins/catalog.tres`. Скин игрока выбирается по peer id: хост — 1,
## остальные — клиент. Каждый пир применяет скин локально (это презентация, не сеть):
## имя узла персонажа — тот же peer id на всех машинах, поэтому картинка совпадает.
##
## Свой скин добавляется без кода: новый `data/skins/<id>.tres` (CharacterSkin)
## и ссылка на него здесь.

## Скин хоста (peer id 1).
@export var host: CharacterSkin
## Скин остальных игроков (клиент).
@export var client: CharacterSkin


## Скин для peer id; `null`, если каталог пуст. Неизвестный id получает клиентский скин,
## чтобы персонаж не остался в «нулевой» раскраске.
func for_peer(peer_id: int) -> CharacterSkin:
	var chosen := host if peer_id == 1 else client
	if chosen != null:
		return chosen
	return host if host != null else client


func by_id(skin_id: StringName) -> CharacterSkin:
	for skin: CharacterSkin in all():
		if skin.id == skin_id:
			return skin
	return null


## Все скины каталога в порядке «хост, клиент»; пустые поля пропускаются.
func all() -> Array[CharacterSkin]:
	var result: Array[CharacterSkin] = []
	if host != null:
		result.append(host)
	if client != null:
		result.append(client)
	return result


## У всех скинов заданы обязательные слоты (тест содержимого).
func is_complete() -> bool:
	var skins := all()
	if skins.is_empty():
		return false
	for skin: CharacterSkin in skins:
		if not skin.is_complete():
			return false
	return true
