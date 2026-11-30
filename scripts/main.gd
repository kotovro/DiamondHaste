extends Node3D
## Корневая сцена: сборка зависимостей и больше ничего.
##
## Логика подключения и состояний сессии — `Main/Session` (SessionFlow), здесь только
## связи: единственное место, где известна автозагрузка Network, спавн персонажей через
## MultiplayerSpawner и перезагрузка сцены по концу сессии (game-flow.md §1–2).

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")

@onready var players: Node3D = $Players
@onready var overview_camera: Camera3D = $OverviewCamera
@onready var menu: Control = $UI/MainMenu
@onready var overlay: Control = $UI/SessionOverlay
@onready var hud: Hud = $UI/HUD
@onready var status_label: Label = $UI/HUD/Status
@onready var session: Session = $Session
@onready var level: LevelRoot = $Level
@onready var progress: ProgressStore = $Progress

var diamond: Diamond


func _ready() -> void:
	overview_camera.look_at(Vector3(0.0, 0.0, -2.0))
	hud.hide()

	# Алмаз — в группе; тревогу и сброс ведёт уровень, HUD и поза поимки слушают его.
	diamond = get_tree().get_first_node_in_group("diamond") as Diamond
	if diamond:
		hud.bind_diamond(diamond)
		level.bind_diamond(diamond)
	hud.bind_level(level)
	# Прогресс (DIA-7): маршрут из секций уровня, путь с учётом --profile; знак — по записи.
	progress.setup(_progress_path(), CheckpointRoute.new(_section_ids()), level)
	hud.bind_progress(progress)
	players.child_entered_tree.connect(_on_player_entered)

	# Точка сборки: сюда и только сюда приходят зависимости сессии.
	session.bind_network(Network)
	session.bind_level(level)
	session.bind_ui(menu, overlay)
	session.notice_requested.connect(overlay.show_notice)
	session.player_spawn_requested.connect(_spawn_player)
	session.player_remove_requested.connect(_remove_player)
	session.state_changed.connect(_on_session_state_changed)
	session.partner_changed.connect(_on_partner_changed)
	session.return_to_menu_requested.connect(_return_to_menu)

	_on_session_state_changed(session.state(), session.state())
	session.apply_command_line()



func _on_session_state_changed(state: int, previous: int) -> void:
	var in_level := state == SessionFlow.State.IN_GAME or state == SessionFlow.State.START_WAIT
	hud.visible = in_level
	# Обзорная камера остаётся, пока у машины нет своего персонажа (клиент до спавна):
	# иначе на этот промежуток во вьюпорте не остаётся ни одной камеры.
	overview_camera.current = not (in_level and _activate_local_view())
	_update_status()


## Камерой владеет компонент Camera своего персонажа: точка сборки только просит включить
## вид. true — свой персонаж найден и вид включён.
func _activate_local_view() -> bool:
	for node: Node in get_tree().get_nodes_in_group("players"):
		if node is Player and (node as Player).is_multiplayer_authority():
			(node as Player).view.set_active(true)
			return true
	return false

func _on_partner_changed(state: int) -> void:
	overlay.apply_state(session.state(), state)


## Персонаж появился (у хоста — сразу, у клиента — через спавнер); связываем после его _ready.
func _on_player_entered(node: Node) -> void:
	if node is Player:
		node.ready.connect(_on_player_ready.bind(node), CONNECT_ONE_SHOT)


func _on_player_ready(player: Player) -> void:
	if diamond:
		player.carry.bind_diamond(diamond)
	player.caught_feedback.bind_level(level)
	player.ragdoll.bind_level(level)
	if player.is_multiplayer_authority():
		player.view.set_active(true)
		hud.bind_status_source(player.carry)


func _spawn_player(id: int) -> void:
	if players.has_node(str(id)):
		return
	var player := PLAYER_SCENE.instantiate()
	player.name = str(id)
	players.add_child(player, true)
	print("[Main] Заспавнен игрок %d" % id)


func _remove_player(id: int) -> void:
	var player := players.get_node_or_null(str(id))
	if player:
		player.queue_free()


func _return_to_menu() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().reload_current_scene()


func _update_status() -> void:
	var role := tr("ui.role.host") if multiplayer.is_server() else tr("ui.role.client")
	var count := multiplayer.get_peers().size() + 1
	status_label.text = tr("ui.status") % [role, multiplayer.get_unique_id(), count]


## Маршрут чекпоинтов — section_id секций в порядке прохождения.
func _section_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for section: SectionRoot in level.sections():
		ids.append(section.section_id)
	return ids


## Путь файла прогресса: --profile <имя> → user://profiles/<имя>/progress.json (два окна).
func _progress_path() -> String:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--profile" and i + 1 < args.size():
			return "user://profiles/%s/progress.json" % args[i + 1]
	return "user://progress.json"
