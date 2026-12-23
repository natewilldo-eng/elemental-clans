class_name NpcBody
extends PersonFigure
## How an NPC looks: a PersonFigure in its own colours, with a name tag above. Moved by NpcSync; this node only draws and animates.
## It has no collision: players and the cat walk through it.

## The look of one NPC, as PersonFigure.build() takes it.
const LOOKS := {
	"wren_ellory": {"skin": Color(0.94, 0.78, 0.64), "hair": Color(0.45, 0.25, 0.12), "tunic": Color(0.85, 0.72, 0.45),
		"cloak": Color(0.27, 0.45, 0.3), "trousers": Color(0.35, 0.3, 0.25), "boots": Color(0.25, 0.18, 0.12),
		"eyes": Color(0.27, 0.5, 0.3), "figure": "girl", "style": "braids", "outfit": "tunic"},
}
const DEFAULT_LOOK := {"skin": Color(0.9, 0.75, 0.6), "hair": Color(0.3, 0.2, 0.1), "tunic": Color(0.6, 0.6, 0.7),
	"cloak": Color(0.35, 0.35, 0.5), "trousers": Color(0.3, 0.3, 0.3), "boots": Color(0.2, 0.15, 0.1)}
const TURN_SPEED := 6.0

## The way it should face (flat); it turns towards it smoothly.
var facing := Vector3.BACK
## S6-9: they are hoping for a hand with something: a mark over their head.
var asking := false:
	set(on):
		asking = on
		if on and _mark == null:
			_mark = name_tag("!", 2.62)
			_mark.pixel_size = 0.008
			_mark.modulate = Color(1.0, 0.82, 0.3)
			_mark.visibility_range_end = 40.0
			add_child(_mark)
		if _mark != null:
			_mark.visible = on

var _mark: Label3D


## Builds the figure for NPC `npc_id`, labelled `display_name` (and `role` under it). `own_look`: its colours, if
## they are not in LOOKS (villagers). Call before adding to the tree.
func setup(npc_id: String, display_name: String, own_look: Dictionary = {}, role: String = "") -> void:
	var look: Dictionary = own_look if not own_look.is_empty() else LOOKS.get(npc_id, DEFAULT_LOOK)
	build(look)
	var tag := name_tag(display_name if role == "" else "%s\n%s" % [display_name, role], 2.15)
	tag.visibility_range_end = 24.0 if role != "" else 0.0
	add_child(tag)


func _process(delta: float) -> void:
	super(delta)
	if facing.length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-facing.x, -facing.z), clampf(TURN_SPEED * delta, 0.0, 1.0))

