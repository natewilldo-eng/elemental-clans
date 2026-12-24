class_name MealBar
extends CanvasLayer
## S7-5: what the local player has left from what they ate (FoodSync), as small words over the hearts: "Quick feet 3:20".

var food: FoodSync
var _label: Label


func setup(p_food: FoodSync) -> void:
	food = p_food
	layer = HeartsBar.HEARTS_LAYER
	_label = Label.new()
	_label.name = "Left"
	_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label.offset_left = 384.0  # over the hotbar's right end, as the hearts
	_label.offset_right = 384.0
	_label.offset_top = -(HeartsBar.BOTTOM + HeartsBar.HEART * 2.0 + 5.0)  # (over the loaves: HungerBar)
	_label.offset_bottom = _label.offset_top
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_color", Color(1.0, 0.93, 0.76))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_label.add_theme_constant_override("outline_size", 4)
	add_child(_label)


func _process(_delta: float) -> void:
	_label.visible = food != null and not food.mine.is_empty()
	if _label.visible:
		_label.text = text_for(food.mine)


static func text_for(left: Dictionary) -> String:
	var out := PackedStringArray()
	for effect in Meals.EFFECTS:
		if left.has(effect):
			var s := ceili(float(left[effect]))
			out.append(Strings.t("meal.left.%s" % effect, {"time": "%d:%02d" % [s / 60, s % 60]}))
	return "   ".join(out)
