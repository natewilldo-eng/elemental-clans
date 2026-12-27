class_name SpyglassView
extends CanvasLayer
## S14-2: looking through the Mist Captain's spyglass: a round picture, black round about. The zoom itself is PlayerController's (`looking`).

var player: PlayerController
var _dark := ColorRect.new()


func _ready() -> void:
	layer = 1  # (under everything else on the screen)
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nuniform float wide = 1.78;\nvoid fragment() {\n\tvec2 p = (UV - 0.5) * vec2(wide, 1.0);\n\tfloat d = length(p);\n\tCOLOR = vec4(mix(vec3(0.0), vec3(0.42, 0.31, 0.14), smoothstep(0.475, 0.485, d) * (1.0 - smoothstep(0.49, 0.505, d))), smoothstep(0.42, 0.48, d));\n}\n"
	var m := ShaderMaterial.new()
	m.shader = sh
	_dark.material = m
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_dark)
	visible = false


func _process(_delta: float) -> void:
	visible = player != null and player.looking > 0.55 and player.sees_from_eyes()
	if visible:
		(_dark.material as ShaderMaterial).set_shader_parameter("wide", _dark.size.x / maxf(_dark.size.y, 1.0))
