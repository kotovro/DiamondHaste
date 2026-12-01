class_name MovementModifiers
extends RefCounted
## Композиция модификаторов движения персонажа (DIA-55).
##
## Контракт утиный (ARCHITECTURE.md, «Композиция»; T-31): поставщик — компонент в группе
## movement_modifiers у Player — обязан иметь методы
## speed_multiplier() -> float, can_jump() -> bool, can_interact_with_objects() -> bool.
## Соответствие доказывает контрактный тест, а не проверка has_method на лету.
## Множители перемножаются, запреты складываются логическим И.

static func speed_multiplier(providers: Array[Node]) -> float:
	var result := 1.0
	for provider in providers:
		if is_instance_valid(provider):
			result *= maxf(float(provider.call(&"speed_multiplier")), 0.0)
	return result


static func can_jump(providers: Array[Node]) -> bool:
	for provider in providers:
		if is_instance_valid(provider) and not provider.call(&"can_jump"):
			return false
	return true


static func can_interact_with_objects(providers: Array[Node]) -> bool:
	for provider in providers:
		if is_instance_valid(provider) and not provider.call(&"can_interact_with_objects"):
			return false
	return true
