class_name HudMessage
extends RefCounted
## Сообщение HUD: ключ локализации, аргументы и канал показа (DIA-52).
##
## Форматтер решает «что показать» (ключ + аргументы), но не переводит: ключи и
## аргументы-ключи (StringName) переводит только узел Hud через tr().

## Куда вид показывает сообщение.
enum Channel { FEED, DURABILITY, HINT }

var key: StringName
var args: Array
var channel: Channel


static func of(message_key: StringName, message_args: Array = [],
		message_channel: Channel = Channel.FEED) -> HudMessage:
	var message := HudMessage.new()
	message.key = message_key
	message.args = message_args.duplicate()
	message.channel = message_channel
	return message
