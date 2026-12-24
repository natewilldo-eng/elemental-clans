extends "res://tests/base_test.gd"
## S7-17: the one look of all windows (HavenLook): words can be read on what they stand on.


## How far apart two colours are in brightness (WCAG contrast; 4.5 is easy to read).
func _contrast(a: Color, b: Color) -> float:
	var la := a.srgb_to_linear().get_luminance() + 0.05
	var lb := b.srgb_to_linear().get_luminance() + 0.05
	return maxf(la, lb) / minf(la, lb)


func test_words_can_be_read() -> void:
	for on: Color in [HavenLook.PAPER, HavenLook.PAGE, HavenLook.TAN]:
		assert_true(_contrast(HavenLook.INK, on) > 7.0, "ink on %s" % on)
	for c: Color in [HavenLook.TITLE, HavenLook.WARN]:
		assert_true(_contrast(c, HavenLook.PAPER) > 4.5, "%s on paper" % c)
	assert_true(_contrast(HavenLook.CREAM, HavenLook.LEATHER) > 4.5, "a pressed button")
	assert_true(_contrast(HavenLook.CREAM, HavenLook.DARK) > 7.0, "a slot, a chip")


func test_a_window_takes_the_look_and_so_does_what_is_in_it() -> void:
	var panel := PanelContainer.new()
	var button := Button.new()
	panel.add_child(button)
	HavenLook.dress(panel, 12)
	host.add_child(panel)
	assert_eq((panel.get_theme_stylebox("panel") as StyleBoxFlat).bg_color, HavenLook.PAPER)
	assert_eq(panel.get_theme_stylebox("panel").content_margin_left, 12.0)
	assert_eq((button.get_theme_stylebox("normal") as StyleBoxFlat).bg_color, HavenLook.TAN)
	assert_eq(button.get_theme_color("font_color"), HavenLook.INK)
	assert_eq(HavenLook.night().get_color("font_color", "Label"), HavenLook.CREAM, "cream words on dark screens")
	panel.free()


func test_the_chosen_slot_stands_out() -> void:
	var s := SlotView.new(0, false)
	host.add_child(s)
	var plain := s.get_theme_stylebox("panel") as StyleBoxFlat
	s.set_mark("selected")
	var chosen := s.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(chosen.border_color, HavenLook.GOLD)
	assert_true(plain.border_color != chosen.border_color)
	s.set_mark("held")
	assert_true((s.get_theme_stylebox("panel") as StyleBoxFlat).border_color != HavenLook.GOLD)
	s.set_mark("")
	assert_eq(s.get_theme_stylebox("panel"), plain, "and back")
	s.free()
