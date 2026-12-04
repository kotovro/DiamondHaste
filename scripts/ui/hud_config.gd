class_name HudConfig
extends Resource
## Настройки HUD: длительность сообщения ленты, порог низкой выносливости, цвета и
## скорость затемнения (DIA-52, DIA-56). Всё, что подбирают на плейтесте, — в конфиге,
## а не в константах кода (T-37). Правится в data/hud_config.tres.

## Сколько секунд сообщение видно в ленте событий до затухания.
@export var event_seconds := 2.5
## Ниже этой доли выносливости полоска краснеет и подсказка предупреждает.
@export var low_stamina_ratio := 0.25
## Цвет полоски выносливости в норме и ниже порога.
@export var normal_color := Color(1, 1, 1)
@export var low_color := Color(1, 0.35, 0.3)
## Цвет шкалы равновесия при критическом крене (DIA-50); в норме — normal_color.
@export var balance_critical_color := Color(1, 0.3, 0.2)
## Длительность затемнения в конце тревоги и проявления после сброса, с.
@export var fade_seconds := 0.4
## Шкала прочности алмаза (DIA-71, DESIGN.md «Интерфейс»): сколько делений и в каком виде.
## true — плавная полоса, false — деления, которые гаснут целиком.
@export var durability_smooth := false
@export var durability_segments := 5
## Цвета шкалы прочности: горящее деление, погасшее, значок алмаза.
@export var durability_filled_color := Color(0.9, 0.28, 0.29)
@export var durability_empty_color := Color(0.24, 0.26, 0.33)
@export var durability_icon_color := Color(0.86, 0.93, 0.98)
