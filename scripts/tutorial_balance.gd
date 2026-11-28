extends Control
## Vector brass-and-walnut balance, with the player's painted portrait.
var displayed := 3.0
var motion: Tween
var portrait: AvatarView
var lives := 3:
	set(value):
		lives=value
		if not is_inside_tree(): return
		if motion and motion.is_valid(): motion.kill()
		motion=create_tween()
		motion.tween_method(_balance,displayed,float(value),0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	portrait=AvatarView.new()
	var face:=Profile.slot_face(Profile.me_slot)
	portrait.data=face if not face.is_empty() else {"portrait_path":"res://art/role-you.png"}
	portrait.size=Vector2(54,54)
	portrait.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(portrait)
	_balance(float(lives))
func _balance(value: float) -> void:
	displayed=value
	var tilt: float=(displayed-1.5)*9
	portrait.position=Vector2(8,58-tilt-53)
	queue_redraw()
func _draw() -> void:
	var tilt: float=(displayed-1.5)*9
	# Grounded shadow and walnut plinth.
	draw_style_box(UI.box(Color(0,0,0,.25),7),Rect2(36,92,146,8))
	draw_style_box(UI.box(Color("#4b352a"),5,Color("#9a7451"),1),Rect2(42,86,132,9))
	draw_line(Vector2(49,87),Vector2(168,87),Color("#c49a64"),1,true)
	# Faceted antique-brass fulcrum.
	draw_colored_polygon(PackedVector2Array([Vector2(107,45),Vector2(85,86),Vector2(129,86)]),Color("#b88c4d"))
	draw_colored_polygon(PackedVector2Array([Vector2(107,45),Vector2(107,86),Vector2(129,86)]),Color("#785b36"))
	draw_line(Vector2(107,47),Vector2(87,85),Color("#f0d294"),1.5,true)
	var left:=Vector2(24,58-tilt)
	var right:=Vector2(190,58+tilt)
	draw_line(left+Vector2(0,3),right+Vector2(0,3),Color("#372a23"),8,true)
	draw_line(left,right,Color("#ad814b"),6,true)
	draw_line(left-Vector2(0,2),right-Vector2(0,2),Color("#e7c48a"),1.5,true)
	draw_circle(Vector2(107,58),7,Color("#e5c484"))
	draw_circle(Vector2(107,58),3,Color("#735536"))
	# Three cylindrical weights remain in place as dim outlines when spent.
	for i in 3:
		var x:=151+i*16.0
		var y:=58+tilt*(x-107)/83-18
		var col:=Color("#d7b46f") if i<lives else Color("#3f4d54")
		draw_weight(self,Vector2(x-6,y),i<lives)

static func draw_weight(canvas: CanvasItem, pos: Vector2, active := true, earned := false) -> void:
	var col:=Color("#daaa64") if earned else Color("#d7b46f")
	if not active: col=Color("#3f4d54")
	canvas.draw_style_box(UI.box(col,3,Color("#ecd49f") if active else Color("#607078"),1),Rect2(pos,Vector2(12,18)))
	canvas.draw_line(pos+Vector2(3,3),pos+Vector2(3,14),col.lightened(.25),1,true)
	canvas.draw_arc(pos+Vector2(6,-2),3,PI,TAU,12,col,2,true)
