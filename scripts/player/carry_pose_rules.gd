class_name CarryPoseRules
extends RefCounted
## Чистые правила позы несения (DIA-65): режим, вес перехода, ограничение крена.
## Без узлов и скелета — покрыто юнит-тестом; применяет позу PlayerAnimator.

enum Mode { NONE, SOLO, PAIR }


## Режим позы по состоянию переноса: не несёт / несёт один / несёт вдвоём.
static func mode(carrying: bool, coop: bool) -> Mode:
	if not carrying:
		return Mode.NONE
	return Mode.PAIR if coop else Mode.SOLO


## Плавно подвинуть вес к цели: вверх — enter_seconds, вниз — exit_seconds.
static func approach(current: float, target: float, delta: float,
		enter_seconds: float, exit_seconds: float) -> float:
	var seconds := maxf(enter_seconds if target > current else exit_seconds, 0.001)
	return move_toward(current, target, delta / seconds)


## Крен корпуса пары от равновесия: ограничен pair_lean_max.
static func pair_roll(balance_x: float, gain: float, limit_degrees: float) -> float:
	return clampf(-balance_x * gain, -absf(limit_degrees), absf(limit_degrees))
