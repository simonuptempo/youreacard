class_name YQCardView
extends SSCardView
## A Yass Queen card: the same character deck as See Saw and Dire Straights (2 to Ace,
## a character on each, personalized in My Cards; the Queens are you), with a royal back.

func _draw_back(r: Rect2, rad: int) -> void:
	draw_style_box(UI.box(Color("#4a1f3d"), rad, Color("#b0779c"), 3), r)
	CardGameEmblem.draw_mark(self, Rect2(r.size.x * 0.06, r.size.y * 0.24, r.size.x * 0.88, r.size.y * 0.52), "yass_queen")


## A phone sends a tap twice (a touch, then a click made from it): take only one.
func _gui_input(e: InputEvent) -> void:
	var click: bool = e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT
	var touch: bool = e is InputEventScreenTouch and e.pressed and not ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true)
	if click or touch:
		tapped.emit(self)
		accept_event()
