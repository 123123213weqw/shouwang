class_name ActiveControl extends Control
@onready var border: TextureRect = $Border
@onready var active_effect_sprite: TextureRect = $ActiveEffectSprite
@onready var cross_sprite: Control = $CrossSprite
@onready var charges_control: ChargesControl = $ChargesControl
@onready var main: Main = $/root/Main
@onready var trigger_effect_audio: AudioStreamPlayer = $TriggerEffectAudio

@export var active_color: Color
@export var disabled_color: Color
@onready var space_label: Label = $SpaceLabel

var is_charged : bool :
	get(): return charges_control.charges >= charges_control.max_charges

func update():
	border.material.set("shader_parameter/color", main.colors.current_color if is_charged else disabled_color)
	active_effect_sprite.material.set("shader_parameter/color", main.colors.current_color if is_charged else disabled_color)
	border.material.set("shader_parameter/displacement_power", 2.0 if is_charged else 0.5)
	active_effect_sprite.material.set("shader_parameter/displacement_power", 2.0 if is_charged else 0.5)
	space_label.modulate = main.colors.current_color
	# 按键提示跟着设备换：接着手柄的时侯技能是手柄的 A（README「操作」那张表），没接手柄才是空格
	var pad := get_node_or_null("/root/PadAdapter")
	space_label.text = "[A]" if pad != null and pad.has_pad() else "[空格]"
	charges_control.set_visible(not is_charged)
	space_label.set_visible(is_charged)
	
func _process(_delta):
	# 终点的门开了、技能还没充满：按钮上画一个大叉。图标画大了以后和叉叠在一起发花，画叉的时侯把图标藏起来，只留叉和格数
	var crossed: bool = main.end_portal_instance != null and main.end_portal_instance.is_active and not is_charged
	cross_sprite.set_visible(crossed)
	active_effect_sprite.visible = not crossed
