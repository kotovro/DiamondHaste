extends GdUnitTestSuite
## Общий канал презентации действий у персонажа (DIA-98, plan.md, «Тесты (для тест-инженера)» →
## tests/integration/test_player_action_presentation.gd; журнал T-59, T-60; decision-01..03 =
## A/A/A от 2026-12-10).
##
## Исходный баг DIA-98: поза «кладёт» у хоста не видна клиенту. Причина — аниматор читал
## локальный ActionSnapshot, а машина действий у чужого персонажа не тикает. Фича вводит
## общий канал: снимок Player.presentation(), сигнал presentation_changed и RPC
## Player._apply_action_presentation(action_id, active); прицел (T-56) переехал в тот же
## канал (T-61), поэтому у Player больше нет _apply_aim.
##
## Сеть в сьюте не поднимается — как в test_player_aim.gd: локальный пир (id 1) — хост,
## второй персонаж — узел «2». Доставку пакета проверить нечем, поэтому напарник получает
## ровно ту пару «id + active», которую владелец сейчас показывает (её и отправил бы RPC),
## прямым вызовом обработчика. Режим RPC и отсутствие полей в репликаторе сторожит
## test_net_replication_config.gd, живой путь «два окна, 150 мс» — qa-manual.md (H3).
##
## Тесты написаны по плану до кода: классов ActionPresentation/ActionPresentationConfig,
## метода presentation(), сигнала presentation_changed и RPC ещё нет. Пока их нет, тесты
## красные по понятной причине — «нет метода/сигнала канала», а не «сломан разбор проекта».
##
## Поза сравнивается отпечатком (Body/Pose + повороты костей), клип анимации заморожен
## (speed_scale = 0), чтобы разница поз была разницей слоёв аниматора, а не движением клипа.

const PLAYER_SCENE := preload("uid://dcmb4jjjgtljl")
const DIAMOND_SCENE := preload("uid://3gl05g0yqhqf")
const ACTION_CONFIG_PATH := "res://data/action_config.tres"
const PRESENTATION_CONFIG_PATH := "res://data/action_presentation_config.tres"

## Порог «поза изменилась», рад (как в test_player_animator_pose.gd).
const POSE_EPSILON := 0.01
## Клип локомоушена, который аниматор играет в покое (LOCOMOTION_CLIPS PlayerAnimator).
const IDLE_CLIP := "Idle"
## Клип, которым тест П3 подменяет запись: он уже есть в собранной библиотеке.
const CLIP_NAME := "Walk"
## Сколько кадров физики ждать, чтобы поза точно «доехала» до цели при 0,12 с входа.
const HOLD_FRAMES := 10
## Запас кадров сверх exit_seconds, чтобы поза успела погаснуть.
const EXIT_MARGIN_FRAMES := 10


## Уровень-двойник для регдолла: только сигналы, на которые подписывается PlayerRagdoll
## (как в test_player_ragdoll.gd).
class FakeLevel:
	extends Node

	signal alarm_started(cause: int, actor_id: int)
	signal section_reset(section_id: String)


var host_player: Player
var diamond: Diamond
var diamond_signals: SignalLog


func before_test() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	add_child(auto_free(TestWorld.make_floor(40.0)))
	# Напарник здесь не спавнится: часть кейсов проверяет поздний вход — второй персонаж
	# появляется после старта действия. Каждый тест зовёт _spawn_partner() сам.
	host_player = _spawn_player(1, Vector3.ZERO)
	diamond = auto_free(DIAMOND_SCENE.instantiate()) as Diamond
	diamond.position = Vector3(0.0, 0.25, -0.75)
	add_child(diamond)
	host_player.carry.bind_diamond(diamond)
	diamond_signals = SignalLog.watch(diamond)
	await TestWorld.physics_frames(self, 10)


func after_test() -> void:
	Input.action_release("throw_diamond")
	for action: String in ["move_forward", "move_back", "move_left", "move_right", "jump"]:
		Input.action_release(action)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# --- П1: поза укладки у напарника -------------------------------------------------


## Исходный баг DIA-98: поза «кладёт» у напарника включается событием канала и держится,
## пока действие активно, а не один кадр; по концу действия гаснет и поза возвращается.
func test_partner_sees_put_down_pose() -> void:
	if not _require_channel(host_player):
		return
	var partner := _spawn_partner()
	if not _require_channel(partner):
		return
	await TestWorld.physics_frames(self, 20)
	var base := _fingerprint_of(partner)
	var started := await _start_put_down()
	if not started:
		return
	_assert_pair(host_player, &"put_down", true, "владелец: локальная публикация на старте действия")
	if not _deliver_presentation(host_player, partner):
		return
	await _assert_pose_held(partner, base, "напарник, put_down")
	_assert_pair(partner, &"put_down", true, "напарник: активное действие из канала")
	# Действие доиграло (0,45 с из ActionConfig): владелец гасит снимок, событие гасит позу.
	await TestWorld.physics_frames(self, _frames_for_put_down() + EXIT_MARGIN_FRAMES)
	_assert_pair(host_player, &"put_down", false, "владелец: конец действия")
	if not _deliver_presentation(host_player, partner):
		return
	await TestWorld.physics_frames(self, _exit_frames(&"put_down") + EXIT_MARGIN_FRAMES)
	_assert_pair(partner, &"put_down", false, "напарник: конец действия из канала")
	var after := _fingerprint_of(partner)
	assert_float(_pose_delta(base, after)) \
		.override_failure_message("по завершении действия поза напарника возвращается в покой (П1)") \
		.is_less(POSE_EPSILON)


## П6: владелец видит то же, что напарник, и получает позу локально — без rpc и без задержки.
## Точка отсчёта — поза несения после того, как она набрала вес: иначе «поза изменилась»
## поймала бы позу несения DIA-65, а не позу действия.
func test_owner_sees_put_down_pose_locally() -> void:
	if not _require_channel(host_player):
		return
	var actions := host_player.get_node_or_null("Actions")
	assert_object(actions) \
		.override_failure_message("в scenes/player/player.tscn нет узла Actions (PlayerActions): план DIA-58, «Файлы»") \
		.is_not_null()
	if actions == null:
		return
	host_player.carry.pick_up()
	await TestWorld.physics_frames(self, 30)
	assert_bool(host_player.carry.is_carrying()) \
		.override_failure_message("подготовка: алмаз взят в руки") \
		.is_true()
	if not host_player.carry.is_carrying():
		return
	var base := _fingerprint_of(host_player)
	assert_bool(bool(actions.call(&"start", &"put_down"))) \
		.override_failure_message("подготовка: машина действий начала «положить»") \
		.is_true()
	await TestWorld.physics_frames(self, 2)
	# Снимок поставлен до rpc: у себя владелец не ждёт доставки (plan.md, «Что видит напарник»).
	_assert_pair(host_player, &"put_down", true, "владелец: снимок своей машины действий")
	# Владельцу остаётся меньше кадров действия, чем напарнику в соседнем кейсе: считаем
	# от позы несения, но ждём тот же вход (0,12 с из данных).
	await TestWorld.physics_frames(self, _enter_frames(&"put_down") + 4)
	var during := _fingerprint_of(host_player)
	assert_float(_pose_delta(base, during)) \
		.override_failure_message("владелец: поза «кладёт» включается локально, теми же кадрами, что у напарника") \
		.is_greater(POSE_EPSILON)
	await TestWorld.physics_frames(self, 6)
	var later := _fingerprint_of(host_player)
	assert_float(_pose_delta(base, later)) \
		.override_failure_message("владелец: поза держится несколько кадров, а не один (П6)") \
		.is_greater(POSE_EPSILON)


# --- П1: отмена по каждому правилу гасит позу напарника ---------------------------


## Тревога секции (LOCKED): поза гаснет, эффекта нет — алмаз остаётся в руках.
func test_partner_pose_returns_on_cancel() -> void:
	if not _require_channel(host_player):
		return
	var partner := _spawn_partner()
	if not _require_channel(partner):
		return
	await TestWorld.physics_frames(self, 20)
	var base := _fingerprint_of(partner)
	var started := await _start_put_down()
	if not started:
		return
	if not _deliver_presentation(host_player, partner):
		return
	await _assert_pose_on(partner, base, "напарник до отмены")
	host_player.set_controls_locked(true)
	await TestWorld.physics_frames(self, 4)
	_assert_pair(host_player, &"put_down", false, "владелец: тревога снимает действие (LOCKED)")
	host_player.set_controls_locked(false)
	if not _deliver_presentation(host_player, partner):
		return
	await TestWorld.physics_frames(self, _exit_frames(&"put_down") + EXIT_MARGIN_FRAMES)
	_assert_pair(partner, &"put_down", false, "напарник: отмена из канала")
	var after := _fingerprint_of(partner)
	assert_float(_pose_delta(base, after)) \
		.override_failure_message("отмена тревогой гасит позу напарника за exit_seconds") \
		.is_less(POSE_EPSILON)
	assert_int(diamond.carrier_id) \
		.override_failure_message("отмена — не эффект: алмаз остался в руках") \
		.is_equal(1)
	assert_int(diamond_signals.count("put_down")) \
		.override_failure_message("отмена не положила алмаз на пол") \
		.is_equal(0)


## Движение (MOVE): то же событие (id, false), поза гаснет, укладки не было.
func test_partner_pose_returns_on_move_cancel() -> void:
	if not _require_channel(host_player):
		return
	var partner := _spawn_partner()
	if not _require_channel(partner):
		return
	await TestWorld.physics_frames(self, 20)
	var base := _fingerprint_of(partner)
	var started := await _start_put_down()
	if not started:
		return
	if not _deliver_presentation(host_player, partner):
		return
	await _assert_pose_on(partner, base, "напарник до отмены")
	Input.action_press("move_forward")
	await TestWorld.physics_frames(self, 4)
	Input.action_release("move_forward")
	_assert_pair(host_player, &"put_down", false, "владелец: движение срывает действие (MOVE)")
	if not _deliver_presentation(host_player, partner):
		return
	await TestWorld.physics_frames(self, _exit_frames(&"put_down") + EXIT_MARGIN_FRAMES)
	var after := _fingerprint_of(partner)
	assert_float(_pose_delta(base, after)) \
		.override_failure_message("отмена движением гасит позу напарника") \
		.is_less(POSE_EPSILON)
	assert_int(diamond.carrier_id) \
		.override_failure_message("MOVE — отмена, а не эффект: алмаз в руках") \
		.is_equal(1)
	assert_int(diamond_signals.count("put_down")).is_equal(0)


## Потеря алмаза (LOST_ITEM): то же событие (id, false), поза гаснет.
func test_partner_pose_returns_on_lost_item_cancel() -> void:
	if not _require_channel(host_player):
		return
	var partner := _spawn_partner()
	if not _require_channel(partner):
		return
	await TestWorld.physics_frames(self, 20)
	var base := _fingerprint_of(partner)
	var started := await _start_put_down()
	if not started:
		return
	if not _deliver_presentation(host_player, partner):
		return
	await _assert_pose_on(partner, base, "напарник до отмены")
	# Алмаз в руках — событие потери: сеттер carrier_id испускает carrier_changed, правило
	# PlayerActions._cancel_reason снимает действие (DIA-84).
	diamond.carrier_id = 0
	await TestWorld.physics_frames(self, 4)
	_assert_pair(host_player, &"put_down", false, "владелец: потеря алмаза срывает действие (LOST_ITEM)")
	if not _deliver_presentation(host_player, partner):
		return
	await TestWorld.physics_frames(self, _exit_frames(&"put_down") + EXIT_MARGIN_FRAMES)
	var after := _fingerprint_of(partner)
	assert_float(_pose_delta(base, after)) \
		.override_failure_message("отмена потерей алмаза гасит позу напарника") \
		.is_less(POSE_EPSILON)
	assert_int(diamond_signals.count("put_down")) \
		.override_failure_message("LOST_ITEM — отмена: укладки на пол не было") \
		.is_equal(0)


# --- П2, П4: один обработчик на все действия, неизвестный id молчит ---------------


## П2: одно действие — один RPC на всё; T-56 заменён T-61, поэтому _apply_aim у Player нет.
func test_single_handler_for_all_actions() -> void:
	if not _require_channel(host_player):
		return
	var partner := _spawn_partner()
	await TestWorld.physics_frames(self, 10)
	var script := partner.get_script() as Script
	assert_object(script) \
		.override_failure_message("у персонажа нет скрипта Player") \
		.is_not_null()
	if script == null:
		return
	var has_handler := _script_has_method(script, &"_apply_action_presentation")
	assert_bool(has_handler) \
		.override_failure_message("у Player нет RPC _apply_action_presentation(action_id, active): один канал на все действия (П2, plan.md, «RPC»)") \
		.is_true()
	assert_bool(partner.has_method(&"_apply_aim")) \
		.override_failure_message("у Player остался _apply_aim: decision-01 = A и T-61 заменяют T-56 общим каналом — второго RPC нет") \
		.is_false()
	if not has_handler:
		return
	if not _apply_presentation(partner, &"put_down", true):
		return
	_assert_pair(partner, &"put_down", true, "put_down через общий обработчик")
	if not _apply_presentation(partner, &"dance", true):
		return
	_assert_pair(partner, &"dance", true, "другое действие — тот же обработчик, без второго RPC")


## П4: неизвестный id проходит по каналу (совместимость версий), но позу не меняет и не
## роняет ошибку: фильтр «есть запись / нет записи» живёт у наблюдателя, а не у канала.
func test_unknown_action_is_silent() -> void:
	if not _require_channel(host_player):
		return
	var partner := _spawn_partner()
	if not _require_channel(partner):
		return
	await TestWorld.physics_frames(self, 20)
	var base := _fingerprint_of(partner)
	if not _apply_presentation(partner, &"dance", true):
		return
	_assert_pair(partner, &"dance", true, "канал принимает неизвестный id как есть (сборки разных версий)")
	await TestWorld.physics_frames(self, HOLD_FRAMES)
	var during := _fingerprint_of(partner)
	assert_float(_pose_delta(base, during)) \
		.override_failure_message("П4: у неизвестного id нет записи — поза не меняется и SCRIPT ERROR не появляется") \
		.is_less(POSE_EPSILON)
	if not _apply_presentation(partner, &"dance", false):
		return
	await TestWorld.physics_frames(self, HOLD_FRAMES)
	_assert_pair(partner, &"dance", false, "конец неизвестного id")
	var after := _fingerprint_of(partner)
	assert_float(_pose_delta(base, after)) \
		.override_failure_message("П4: конец неизвестного id тоже ничего не меняет") \
		.is_less(POSE_EPSILON)


# --- Повторы: то же событие не перезапускает показ --------------------------------


## Повтор/задвоение пакета не перезапускает клип и не сбрасывает вес позы: правила канала
## возвращают null на ту же пару, поэтому presentation_changed не испускается, а поза стоит.
func test_duplicate_event_does_not_restart() -> void:
	if not _require_channel(host_player):
		return
	var partner := _spawn_partner()
	if not _require_channel(partner):
		return
	await TestWorld.physics_frames(self, 20)
	var base := _fingerprint_of(partner)
	var signals := SignalLog.watch(partner)
	if not _apply_presentation(partner, &"put_down", true):
		return
	await TestWorld.physics_frames(self, _enter_frames(&"put_down") + HOLD_FRAMES)
	var steady := _fingerprint_of(partner)
	assert_float(_pose_delta(base, steady)) \
		.override_failure_message("подготовка: первое событие включило позу") \
		.is_greater(POSE_EPSILON)
	var emitted := signals.count("presentation_changed")
	assert_int(emitted) \
		.override_failure_message("первое событие — ровно одна смена снимка") \
		.is_equal(1)
	if not _apply_presentation(partner, &"put_down", true):
		return
	assert_int(signals.count("presentation_changed")) \
		.override_failure_message("повтор пары не испускает presentation_changed: повтор не перезапускает клип (plan.md, «Требования к реестру»)") \
		.is_equal(emitted)
	await TestWorld.physics_frames(self, 3)
	var after := _fingerprint_of(partner)
	assert_float(_pose_delta(steady, after)) \
		.override_failure_message("повтор не сбрасывает вес позы: поза не «дёргается» заново (наблюдаем по позе, не по таймеру)") \
		.is_less(POSE_EPSILON)
	_assert_pair(partner, &"put_down", true, "после повтора действие всё ещё активно")


# --- П6, независимость двух персонажей --------------------------------------------


## П6: одинаковый снимок даёт одинаковый отпечаток позы — в аниматоре нет ветки
## «владелец/напарник». Оба персонажа не несут алмаз, анимация заморожена, база позы одна.
func test_owner_and_partner_pose_match() -> void:
	if not _require_channel(host_player):
		return
	var partner := _spawn_partner()
	if not _require_channel(partner):
		return
	var actions := host_player.get_node_or_null("Actions")
	assert_object(actions) \
		.override_failure_message("в scenes/player/player.tscn нет узла Actions (PlayerActions): план DIA-58, «Файлы»") \
		.is_not_null()
	if actions == null:
		return
	await TestWorld.physics_frames(self, 20)
	var host_base := _fingerprint_of(host_player)
	var partner_base := _fingerprint_of(partner)
	assert_float(_pose_delta(host_base, partner_base)) \
		.override_failure_message("опора: у двух персонажей одинаковая база позы (Idle на нулевом кадре, клип заморожен)") \
		.is_less(POSE_EPSILON)
	# Владельцу пару ставит своя машина действий, напарнику — то же событие канала.
	assert_bool(bool(actions.call(&"start", &"put_down"))) \
		.override_failure_message("подготовка: машина владельца начала «положить» (алмаз для этого не нужен)") \
		.is_true()
	if not _deliver_presentation(host_player, partner):
		return
	await TestWorld.physics_frames(self, _enter_frames(&"put_down") + HOLD_FRAMES)
	var host_pose := _fingerprint_of(host_player)
	var partner_pose := _fingerprint_of(partner)
	assert_float(_pose_delta(host_pose, partner_pose)) \
		.override_failure_message("П6: одинаковый снимок даёт одинаковый отпечаток позы у владельца и напарника") \
		.is_less(POSE_EPSILON)


## У каждого персонажа свой снимок и своя поза: событие одному не меняет снимок другого.
func test_same_action_for_both_players() -> void:
	if not _require_channel(host_player):
		return
	var partner := _spawn_partner()
	if not _require_channel(partner):
		return
	var actions := host_player.get_node_or_null("Actions")
	assert_object(actions) \
		.override_failure_message("в scenes/player/player.tscn нет узла Actions (PlayerActions): план DIA-58, «Файлы»") \
		.is_not_null()
	if actions == null:
		return
	await TestWorld.physics_frames(self, 10)
	assert_bool(bool(actions.call(&"start", &"put_down"))) \
		.override_failure_message("подготовка: у владельца своя машина начала «положить»") \
		.is_true()
	await TestWorld.physics_frames(self, 2)
	_assert_pair(host_player, &"put_down", true, "снимок владельца")
	if not _deliver_presentation(host_player, partner):
		return
	_assert_pair(partner, &"put_down", true, "снимок напарника")
	if not _apply_presentation(partner, &"dance", true):
		return
	_assert_pair(partner, &"dance", true, "напарник получил другое действие")
	_assert_pair(host_player, &"put_down", true, "снимок владельца не меняется от события напарнику: канал у каждого свой")
	if not _apply_presentation(partner, &"dance", false):
		return
	_assert_pair(host_player, &"put_down", true, "гашение у напарника не трогает владельца")


# --- Поздний вход: старая презентация не доигрывается -----------------------------


## Поздний подключившийся не получает презентацию задним числом: канал — разовое событие,
## а не состояние (plan.md, «Что видит напарник», game-flow.md §6). Здесь проверяется то,
## что можно собрать без сети: новый узел персонажа при идущем действии первого приходит
## с пустым снимком и не «доигрывает» старое.
func test_late_join_has_no_replay() -> void:
	if not _require_channel(host_player):
		return
	var started := await _start_put_down()
	if not started:
		return
	await TestWorld.physics_frames(self, _enter_frames(&"put_down") + 4)
	_assert_pair(host_player, &"put_down", true, "подготовка: у владельца действие идёт")
	var late := _spawn_partner()
	if not _require_channel(late):
		return
	var signals := SignalLog.watch(late)
	# Сразу после спавна снимок обязан быть пустым: догона нет.
	_assert_pair(late, &"", false, "поздний вход: снимок нового персонажа пуст")
	# И на первых кадрах не приходит ни одного активного события (старое не доигрывается).
	# Ждём меньше остатка «положить» (0,45 с), чтобы у владельца действие ещё шло.
	await TestWorld.physics_frames(self, 6)
	_assert_pair(late, &"", false, "поздний вход: идущая поза не появилась задним числом")
	var replayed_active := false
	for index in signals.count("presentation_changed"):
		var delivered: Variant = signals.args("presentation_changed", index)[0]
		if delivered != null and bool(delivered.get(&"active")):
			replayed_active = true
	assert_bool(replayed_active) \
		.override_failure_message("позднему входу не приходит ни одного активного презентационного события: старое не доигрывается") \
		.is_false()
	_assert_pair(host_player, &"put_down", true, "опора: у владельца действие всё ещё идёт")


# --- Регдолл и чужие оси ----------------------------------------------------------


## Регдолл: пока персонаж обмяк, цель веса позы — 0, иначе поза воюет с физикой падения.
## Наблюдаемая величина — Body/Pose (присед по Y и наклон по X): их пишет только аниматор.
func test_no_pose_weight_in_ragdoll() -> void:
	if not _require_channel(host_player):
		return
	var partner := _spawn_partner()
	if not _require_channel(partner):
		return
	await TestWorld.physics_frames(self, 20)
	if not _apply_presentation(partner, &"put_down", true):
		return
	await TestWorld.physics_frames(self, _enter_frames(&"put_down") + HOLD_FRAMES)
	assert_float(absf(partner.pose.rotation.x)) \
		.override_failure_message("подготовка: поза действия наклонила модель") \
		.is_greater(POSE_EPSILON)
	assert_float(absf(partner.pose.position.y)) \
		.override_failure_message("подготовка: поза действия присела") \
		.is_greater(POSE_EPSILON)
	var level := auto_free(FakeLevel.new()) as FakeLevel
	add_child(level)
	partner.ragdoll.bind_level(level)
	level.alarm_started.emit(
		SectionReset.Cause.PLAYER_CAUGHT, partner.get_multiplayer_authority())
	assert_bool(partner.ragdoll.is_limp()) \
		.override_failure_message("подготовка: поимка уронила персонажа в регдолл") \
		.is_true()
	await TestWorld.physics_frames(self, _exit_frames(&"put_down") + EXIT_MARGIN_FRAMES + 10)
	assert_float(absf(partner.pose.rotation.x)) \
		.override_failure_message("регдолл: наклон позы действия уходит в 0 — поза не воюет с физикой падения") \
		.is_less(POSE_EPSILON)
	assert_float(absf(partner.pose.position.y)) \
		.override_failure_message("регдолл: присед позы действия уходит в 0") \
		.is_less(POSE_EPSILON)


## DIA-80: аниматор пишет только свои оси. Body.rotation реплицируется, а .z Body/Pose держит
## CaughtFeedback (наклон от тревоги) — поза действия не имеет права их трогать.
func test_pose_does_not_touch_foreign_axes() -> void:
	if not _require_channel(host_player):
		return
	var partner := _spawn_partner()
	if not _require_channel(partner):
		return
	await TestWorld.physics_frames(self, 20)
	# Чужой наклон по Z, как его ставит CaughtFeedback по событию тревоги.
	partner.pose.rotation.z = 0.4
	var body_rotation := partner.body.rotation
	var pose_position := partner.pose.position
	if not _apply_presentation(partner, &"put_down", true):
		return
	await TestWorld.physics_frames(self, _enter_frames(&"put_down") + HOLD_FRAMES)
	assert_float(absf(partner.pose.rotation.x)) \
		.override_failure_message("подготовка: поза действия включилась (наклон по X)") \
		.is_greater(POSE_EPSILON)
	assert_bool(partner.body.rotation.is_equal_approx(body_rotation)) \
		.override_failure_message("DIA-80: PlayerAnimator не трогает Body.rotation — поворот тела реплицируется") \
		.is_true()
	assert_float(partner.pose.rotation.z) \
		.override_failure_message("DIA-80: .z Body/Pose остаётся за CaughtFeedback — поза действия его не переписывает") \
		.is_equal_approx(0.4, 0.0001)
	assert_float(partner.pose.position.x) \
		.override_failure_message("DIA-80: position.x Body/Pose не трогается") \
		.is_equal_approx(pose_position.x, 0.0001)
	assert_float(partner.pose.position.z) \
		.override_failure_message("DIA-80: position.z Body/Pose не трогается") \
		.is_equal_approx(pose_position.z, 0.0001)


# --- П3: клип из записи реестра ---------------------------------------------------


## П3: новая анимация — данные, а не код. Если у записи задан clip, аниматор играет его;
## если clip пуст (заглушки в data/action_presentation_config.tres) — накладывает позу и
## клип локомоушена не подменяет.
func test_animator_plays_clip_from_record() -> void:
	if not _require_channel(host_player):
		return
	var custom := _config_with_clip(&"put_down", CLIP_NAME)
	if custom == null:
		return
	var clip_player := PLAYER_SCENE.instantiate() as Player
	clip_player.name = "3"
	clip_player.position = Vector3(3.0, 0.0, 0.0)
	if not _attach_presentation_config(clip_player, custom):
		clip_player.free()
		return
	add_child(auto_free(clip_player))
	if not _require_channel(clip_player):
		return
	var animation := clip_player.get_node_or_null("AnimationPlayer") as AnimationPlayer
	assert_object(animation) \
		.override_failure_message("у персонажа нет узла AnimationPlayer: клип записи играть нечем") \
		.is_not_null()
	if animation == null:
		return
	await TestWorld.physics_frames(self, 10)
	assert_str(animation.current_animation) \
		.override_failure_message("подготовка: до события играет клип локомоушена (Idle)") \
		.is_equal(IDLE_CLIP)
	if not _apply_presentation(clip_player, &"put_down", true):
		return
	await TestWorld.physics_frames(self, _enter_frames(&"put_down") + 6)
	assert_str(animation.current_animation) \
		.override_failure_message("П3: запись с непустым clip — аниматор играет клип из записи, а не позу") \
		.is_equal(CLIP_NAME)
	if not _apply_presentation(clip_player, &"put_down", false):
		return
	await TestWorld.physics_frames(self, _exit_frames(&"put_down") + EXIT_MARGIN_FRAMES)
	assert_str(animation.current_animation) \
		.override_failure_message("после конца действия возвращается локомоушен: клип записи не остаётся играть") \
		.is_equal(IDLE_CLIP)
	# Пустой clip (заглушка из данных): клип локомоушена не подменяется, поза накладывается.
	var pose_partner := _spawn_player(2, Vector3(1.5, 0.0, 0.0), false)
	if not _require_channel(pose_partner):
		return
	var partner_animation := pose_partner.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if partner_animation == null:
		assert_object(partner_animation) \
			.override_failure_message("у напарника нет узла AnimationPlayer") \
			.is_not_null()
		return
	await TestWorld.physics_frames(self, 10)
	var base := _fingerprint_of(pose_partner)
	if not _apply_presentation(pose_partner, &"put_down", true):
		return
	await TestWorld.physics_frames(self, _enter_frames(&"put_down") + HOLD_FRAMES)
	assert_str(partner_animation.current_animation) \
		.override_failure_message("пустой clip: аниматор играет позу и не подменяет клип локомоушена") \
		.is_equal(IDLE_CLIP)
	assert_float(_pose_delta(base, _fingerprint_of(pose_partner))) \
		.override_failure_message("пустой clip: поза-заглушка всё равно накладывается (DIA-83 в данных)") \
		.is_greater(POSE_EPSILON)


# --- Риск: пересборка машины действий не рвёт канал --------------------------------


## PlayerActions пересобирает ActionState по сеттеру config; канал подписан на сигналы
## компонента, а не на машину, поэтому пересборка его не рвёт (plan.md, «Риски»).
func test_presentation_survives_actions_config_reload() -> void:
	if not _require_channel(host_player):
		return
	var actions := host_player.get_node_or_null("Actions")
	assert_object(actions) \
		.override_failure_message("в scenes/player/player.tscn нет узла Actions (PlayerActions): план DIA-58, «Файлы»") \
		.is_not_null()
	if actions == null:
		return
	var data_config := _load_data_config()
	if data_config == null:
		return
	host_player.carry.pick_up()
	await TestWorld.physics_frames(self, 20)
	if not host_player.carry.is_carrying():
		assert_bool(host_player.carry.is_carrying()) \
			.override_failure_message("подготовка: алмаз в руках") \
			.is_true()
		return
	actions.set(&"config", data_config.duplicate())
	await TestWorld.physics_frames(self, 2)
	assert_bool(bool(actions.call(&"start", &"put_down"))) \
		.override_failure_message("после пересборки машина снова принимает действие") \
		.is_true()
	await TestWorld.physics_frames(self, 2)
	_assert_pair(host_player, &"put_down", true, "канал публикует старт после пересборки ActionState")
	await TestWorld.physics_frames(self, _frames_for_put_down() + EXIT_MARGIN_FRAMES)
	_assert_pair(host_player, &"put_down", false, "канал публикует конец после пересборки ActionState")


# --- Помощники: персонажи и канал --------------------------------------------------


func _spawn_player(peer_id: int, at: Vector3, freeze_animation := true) -> Player:
	var player := auto_free(PLAYER_SCENE.instantiate()) as Player
	player.name = str(peer_id)
	player.position = at
	add_child(player)
	if freeze_animation:
		_freeze_animation(player)
	return player


## Второй персонаж теста: не-владелец (authority 2 при локальном id 1).
func _spawn_partner() -> Player:
	var partner := _spawn_player(2, Vector3(1.5, 0.0, 0.0))
	partner.carry.bind_diamond(diamond)
	return partner


func _freeze_animation(player: Player) -> void:
	var animation := player.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if animation != null:
		animation.speed_scale = 0.0


## Есть ли у персонажа контракт канала T-31/T-59: снимок и сигнал смены.
func _require_channel(player: Player) -> bool:
	var has_snapshot := player.has_method(&"presentation")
	assert_bool(has_snapshot) \
		.override_failure_message("у Player нет presentation() -> ActionPresentation: снимок общего канала (plan.md, «Сигналы», T-59)") \
		.is_true()
	if not has_snapshot:
		return false
	var has_signal := player.has_signal(&"presentation_changed")
	assert_bool(has_signal) \
		.override_failure_message("у Player нет сигнала presentation_changed(presentation): на него подписан PlayerAnimator (plan.md, «Сигналы»)") \
		.is_true()
	return has_signal


func _presentation(player: Player) -> RefCounted:
	var value: Variant = player.call(&"presentation")
	assert_object(value) \
		.override_failure_message("Player.presentation() -> ActionPresentation (контракт T-31, как CarryStatus/ActionSnapshot)") \
		.is_not_null()
	return value as RefCounted


func _pres_action_id(presentation: RefCounted) -> StringName:
	return StringName(presentation.get(&"action_id"))


func _pres_active(presentation: RefCounted) -> bool:
	return bool(presentation.get(&"active"))


## Проверить пару снимка. context — чей снимок и почему ожидание такое (идёт в сообщение).
func _assert_pair(player: Player, action_id: StringName, active: bool, context: String) -> void:
	var presentation := _presentation(player)
	if presentation == null:
		return
	assert_str(String(_pres_action_id(presentation))) \
		.override_failure_message("%s: action_id = «%s»" % [context, action_id]) \
		.is_equal(String(action_id))
	if active:
		assert_bool(_pres_active(presentation)) \
			.override_failure_message("%s: active = true" % context) \
			.is_true()
	else:
		assert_bool(_pres_active(presentation)) \
			.override_failure_message("%s: active = false" % context) \
			.is_false()


## Прямой вызов обработчика RPC — то, что выполнит машина напарника, приняв пакет.
func _apply_presentation(player: Player, action_id: StringName, active: bool) -> bool:
	var present := player.has_method(&"_apply_action_presentation")
	assert_bool(present) \
		.override_failure_message("у Player нет RPC _apply_action_presentation(action_id, active): общий канал презентации действий (plan.md, «RPC», T-59)") \
		.is_true()
	if not present:
		return false
	player.call(&"_apply_action_presentation", action_id, active)
	return true


## Доставить напарнику ровно ту пару, которую владелец сейчас показывает: сеть в сьюте не
## поднимается, поэтому пакет заменён прямым вызовом обработчика с payload из снимка.
func _deliver_presentation(from_player: Player, to_player: Player) -> bool:
	var presentation := _presentation(from_player)
	if presentation == null:
		return false
	return _apply_presentation(to_player, _pres_action_id(presentation), _pres_active(presentation))


## Поза по событию включилась (ждут ровно вход по enter_seconds): для кейсов, где дальше
## действие отменяется и долго ждать нельзя — иначе «положить» доиграет само за 0,45 с.
func _assert_pose_on(target: Player, base: Array, context: String) -> void:
	await TestWorld.physics_frames(self, _enter_frames(&"put_down") + 4)
	var during := _fingerprint_of(target)
	assert_float(_pose_delta(base, during)) \
		.override_failure_message("%s: поза действия включается по событию канала" % context) \
		.is_greater(POSE_EPSILON)


## Поза по событию включается и ДЕРЖИТСЯ несколько кадров (не один) без дребезга между ними.
func _assert_pose_held(target: Player, base: Array, context: String) -> void:
	await TestWorld.physics_frames(self, _enter_frames(&"put_down") + 4)
	var during := _fingerprint_of(target)
	assert_float(_pose_delta(base, during)) \
		.override_failure_message("%s: поза действия включается по событию канала" % context) \
		.is_greater(POSE_EPSILON)
	await TestWorld.physics_frames(self, HOLD_FRAMES)
	var later := _fingerprint_of(target)
	assert_float(_pose_delta(base, later)) \
		.override_failure_message("%s: поза держится несколько кадров физики, а не один (исходный баг DIA-98)" % context) \
		.is_greater(POSE_EPSILON)
	assert_float(_pose_delta(during, later)) \
		.override_failure_message("%s: между кадрами поза не дёргается" % context) \
		.is_less(POSE_EPSILON)


# --- Помощники: старт действия -----------------------------------------------------


## Подготовка «положить»: алмаз в руках и действие, начатое машиной владельца (не прямым
## применением эффекта). Так канал получает настоящий старт по сигналу PlayerActions.
func _start_put_down() -> bool:
	var actions := host_player.get_node_or_null("Actions")
	assert_object(actions) \
		.override_failure_message("в scenes/player/player.tscn нет узла Actions (PlayerActions): план DIA-58, «Файлы»") \
		.is_not_null()
	if actions == null:
		return false
	host_player.carry.pick_up()
	await TestWorld.physics_frames(self, 30)
	assert_bool(host_player.carry.is_carrying()) \
		.override_failure_message("подготовка: алмаз взят в руки") \
		.is_true()
	if not host_player.carry.is_carrying():
		return false
	var started := bool(actions.call(&"start", &"put_down"))
	assert_bool(started) \
		.override_failure_message("подготовка: машина действий начала «положить»") \
		.is_true()
	return started


# --- Помощники: числа из данных ----------------------------------------------------


func _frames_for(seconds: float) -> int:
	return maxi(1, ceili(seconds * float(Engine.physics_ticks_per_second)))


func _enter_frames(action_id: StringName) -> int:
	return _frames_for(_record_seconds(action_id, "enter_seconds"))


func _exit_frames(action_id: StringName) -> int:
	return _frames_for(_record_seconds(action_id, "exit_seconds"))


## Тайминг записи реестра: −1 означает «взять default_*sec из конфига» (plan.md, «Реестр»).
func _record_seconds(action_id: StringName, field: String) -> float:
	assert_bool(FileAccess.file_exists(PRESENTATION_CONFIG_PATH)) \
		.override_failure_message("нет %s: реестр презентации действий (plan.md, «Файлы», T-60)" % PRESENTATION_CONFIG_PATH) \
		.is_true()
	if not FileAccess.file_exists(PRESENTATION_CONFIG_PATH):
		return 0.0
	var config := load(ResourceUID.path_to_uid(PRESENTATION_CONFIG_PATH)) as Resource
	assert_object(config) \
		.override_failure_message("%s — ресурс ActionPresentationConfig" % PRESENTATION_CONFIG_PATH) \
		.is_not_null()
	if config == null:
		return 0.0
	var record: Variant = config.call(&"record", action_id)
	assert_object(record) \
		.override_failure_message("в реестре нет записи «%s»: позу действия нечем показать (П3)" % action_id) \
		.is_not_null()
	if record == null:
		return 0.0
	var seconds := float(record.get(field))
	if is_equal_approx(seconds, -1.0):
		var default_field := "default_enter_seconds" if field == "enter_seconds" else "default_exit_seconds"
		return float(config.get(default_field))
	return seconds


func _load_data_config() -> Resource:
	assert_bool(FileAccess.file_exists(ACTION_CONFIG_PATH)) \
		.override_failure_message("нет %s: числа и правила действий (DIA-58)" % ACTION_CONFIG_PATH) \
		.is_true()
	if not FileAccess.file_exists(ACTION_CONFIG_PATH):
		return null
	var config := load(ResourceUID.path_to_uid(ACTION_CONFIG_PATH)) as Resource
	assert_object(config).is_not_null()
	return config


func _frames_for_put_down() -> int:
	var config := _load_data_config()
	if config == null:
		return 0
	return _frames_for(float(config.get(&"put_down_seconds")))


# --- Помощники: реестр в сцене (П3) ------------------------------------------------


## Копия реестра с непустым clip у записи: данные, а не код — правка копии, оригинал не трогаем.
func _config_with_clip(action_id: StringName, clip: String) -> Resource:
	assert_bool(FileAccess.file_exists(PRESENTATION_CONFIG_PATH)) \
		.override_failure_message("нет %s: реестр презентации действий (plan.md, «Файлы», T-60)" % PRESENTATION_CONFIG_PATH) \
		.is_true()
	if not FileAccess.file_exists(PRESENTATION_CONFIG_PATH):
		return null
	var config := load(ResourceUID.path_to_uid(PRESENTATION_CONFIG_PATH)) as Resource
	assert_object(config) \
		.override_failure_message("%s — ресурс ActionPresentationConfig" % PRESENTATION_CONFIG_PATH) \
		.is_not_null()
	if config == null:
		return null
	# Глубокая копия: иначе правка записи изменила бы данные для всех тестов (load кэширует).
	var custom := config.duplicate(true) as Resource
	assert_object(custom) \
		.override_failure_message("ActionPresentationConfig дублируется: тесту нужна своя запись") \
		.is_not_null()
	if custom == null:
		return null
	var records: Variant = custom.get(&"records")
	assert_bool(records is Array) \
		.override_failure_message("records — Array[ActionPresentationRecord] (plan.md, «Реестр»)") \
		.is_true()
	if not (records is Array):
		return null
	var record_list: Array = records
	for record: Variant in record_list:
		if record == null:
			continue
		if StringName(record.get(&"action_id")) == action_id:
			record.set(&"clip", clip)
			return custom
	assert_bool(false) \
		.override_failure_message("в реестре нет записи «%s»: клип не к чему привязать (П3)" % action_id) \
		.is_true()
	return null


## У Animator в сцене есть экспорт presentation_config, и в него кладётся тестовый реестр.
func _attach_presentation_config(player: Player, config: Resource) -> bool:
	var animator := player.get_node_or_null("Animator")
	assert_object(animator) \
		.override_failure_message("у персонажа нет узла Animator (PlayerAnimator): позу и клип рисовать некому") \
		.is_not_null()
	if animator == null:
		return false
	var present := _has_property(animator, "presentation_config")
	assert_bool(present) \
		.override_failure_message("у PlayerAnimator нет экспорта presentation_config: реестр не подключён к сцене (plan.md, «Файлы» → player.tscn)") \
		.is_true()
	if not present:
		return false
	animator.set(&"presentation_config", config)
	return true


# --- Помощники: поза и скрипты ------------------------------------------------------


## Отпечаток позы: Body/Pose и повороты всех костей скелета (как в test_player_animator_pose).
func _fingerprint_of(target: Player) -> Array:
	var values: Array = [target.pose.transform]
	var skeleton := _find_skeleton(target)
	if skeleton == null:
		return values
	for index in skeleton.get_bone_count():
		values.append(skeleton.get_bone_pose_rotation(index))
	return values


## Максимальное отличие двух отпечатков: угол поворота (рад) и смещение Body/Pose.
func _pose_delta(first: Array, second: Array) -> float:
	var result := 0.0
	var first_pose := first[0] as Transform3D
	var second_pose := second[0] as Transform3D
	result = maxf(result, first_pose.origin.distance_to(second_pose.origin))
	result = maxf(result, first_pose.basis.get_rotation_quaternion()
		.angle_to(second_pose.basis.get_rotation_quaternion()))
	for index in range(1, mini(first.size(), second.size())):
		result = maxf(result, (first[index] as Quaternion).angle_to(second[index] as Quaternion))
	return result


func _find_skeleton(node: Node) -> Skeleton3D:
	for child: Node in node.find_children("*", "Skeleton3D", true, false):
		return child as Skeleton3D
	return null


## Script.has_method() в Godot 4.7 истинен только для static/встроенных методов, поэтому
## смотрим список методов скрипта (как test_hud_action_hint.gd).
func _script_has_method(script: Script, method: StringName) -> bool:
	for entry: Dictionary in script.get_script_method_list():
		if StringName(entry.get("name", "")) == method:
			return true
	return false


func _has_property(object: Object, property_name: String) -> bool:
	for info: Dictionary in object.get_property_list():
		if String(info.get("name", "")) == property_name:
			return true
	return false
