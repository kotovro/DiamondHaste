class_name CharacterSkinApplier
extends Node
## Компонент персонажа: накладывает `CharacterSkin` на меши модели.
##
## Модель — импортированный `.glb`, его материалы общие для всех экземпляров персонажа,
## поэтому перекрашивать их напрямую нельзя: при первом применении каждый материал
## копируется и ставится как `surface override material` этого экземпляра. Повторное
## применение перекрашивает те же копии (не размножает материалы) — перекраска при
## смене скина в меню безопасна. Слот материала — его `resource_name` из `.glb`.

## Модель, скины которой красим; по умолчанию родитель. Ставится в сцене персонажа.
@export var model: Node3D

var _skin: CharacterSkin
## `"<instance_id>:<surface>"` → копия материала экземпляра.
var _overrides: Dictionary = {}


func _enter_tree() -> void:
	if _skin != null:
		apply(_skin)


func _exit_tree() -> void:
	# Копии материалов живут только пока экземпляр в дереве: снимаем при выходе,
	# чтобы рендерер не держал override-материалы за пределами жизни персонажа.
	_drop_overrides()


## Применить скин. `null` — вернуть материалы модели как в `.glb`.
func apply(skin: CharacterSkin) -> void:
	_skin = skin
	for mesh: MeshInstance3D in meshes():
		_apply_mesh(mesh)


func current() -> CharacterSkin:
	return _skin


## Идентификатор текущего скина; пустой, если скин не применён.
func skin_id() -> StringName:
	return _skin.id if _skin != null else &""


## Меши модели: сам `model`, если это меш, и все вложенные.
func meshes() -> Array[MeshInstance3D]:
	var root: Node = model
	if root == null:
		root = get_parent()
	var result: Array[MeshInstance3D] = []
	if root == null:
		return result
	if root is MeshInstance3D:
		result.append(root as MeshInstance3D)
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		result.append(node as MeshInstance3D)
	return result


## Слот поверхности (`Mask`, `Accent`, …) — имя материала из `.glb`.
func slot_of(mesh: MeshInstance3D, surface: int) -> StringName:
	if mesh == null or mesh.mesh == null or surface < 0:
		return &""
	if surface >= mesh.mesh.get_surface_count():
		return &""
	var material := mesh.mesh.surface_get_material(surface)
	if material == null:
		return &""
	return StringName(material.resource_name)


## Подсветить персонажа свечением: цвета скина не меняются, поверх добавляется
## испускаемый цвет (`energy` — сила свечения). Так «поимка» мигает, но маска, полосы и
## перчатки остаются узнаваемыми; раньше общий жёлтый материал закрывал весь скин.
func set_flash(color: Color, energy: float) -> void:
	var amount := maxf(energy, 0.0)
	for key: String in _overrides:
		var material: BaseMaterial3D = _overrides[key]
		if material == null:
			continue
		material.emission_enabled = amount > 0.001
		material.emission = color
		material.emission_energy_multiplier = amount


## Убрать свечение: вернуть скин как был.
func clear_flash() -> void:
	for key: String in _overrides:
		var material: BaseMaterial3D = _overrides[key]
		if material == null:
			continue
		material.emission_enabled = false
		material.emission_energy_multiplier = 0.0


## Снять перекраску: у всех поверхностей снова материалы из `.glb`.
func clear() -> void:
	_drop_overrides()
	_skin = null


func _drop_overrides() -> void:
	for mesh: MeshInstance3D in meshes():
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			if mesh.get_surface_override_material(surface) != null:
				mesh.set_surface_override_material(surface, null)
	_overrides.clear()


func _apply_mesh(mesh: MeshInstance3D) -> void:
	if mesh.mesh == null:
		return
	for surface in mesh.mesh.get_surface_count():
		var slot := slot_of(mesh, surface)
		if slot == &"":
			continue
		var override := _override_for(mesh, surface)
		if override == null:
			continue
		if _skin != null and _skin.has_color(slot):
			override.albedo_color = _skin.color_for(slot)


func _override_for(mesh: MeshInstance3D, surface: int) -> BaseMaterial3D:
	var key := "%d:%d" % [mesh.get_instance_id(), surface]
	if _overrides.has(key):
		return _overrides[key]
	var base := mesh.mesh.surface_get_material(surface)
	if base == null:
		return null
	var copy := base.duplicate() as BaseMaterial3D
	if copy == null:
		return null
	copy.resource_name = base.resource_name
	_overrides[key] = copy
	mesh.set_surface_override_material(surface, copy)
	return copy
