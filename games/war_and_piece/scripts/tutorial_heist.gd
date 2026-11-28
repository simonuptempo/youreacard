extends "res://games/war_and_piece/scripts/game.gd"
## Isolated, playable example using the actual stack and steal-picker controls.
## Overrides startup and persistence: never loads, saves, or joins a real match.
signal lesson_changed(text: String)
func _ready() -> void:
	theme=UI.make_theme()
	g=WarState.new()
	g.setup(["You","Juno"],42)
	g.round_number=2
	g.events.clear()
	g.shields=[0,0]
	g.heist_order=[0,1,0]
	g.heist_step=0
	for p in 2:
		g.hand(p).clear()
		g.stock(p).clear()
	for rank in [10,8,5]:
		for suit in ["S","D"]:
			g.hand(0).append(GameTutorial.c(rank,suit))
	g.hand(1).append(GameTutorial.c(10,"H"))
	_layer=Control.new()
	_layer.position=Vector2(0,-218)
	add_child(_layer)
	_build_piece()
	_layer.get_node("Hand").size.y=290
	_layer.get_node("PieceLog").visible=false
	_main_btn.position=Vector2(36,690)
	_main_btn.size=Vector2(648,80)
	for child in _layer.get_children():
		if child is Panel and child.position.y==852: child.visible=false
		if child is Panel and child.position.y==218: child.size.y=600
	lesson_changed.emit("1. Tap your stack of 10s, just as you would in the game.")
func _abort_war_quotes() -> void: pass
func _sync_panels() -> void: pass
func _play_shield_voice() -> void: pass
func _run_computer() -> void: pass
func _inspect_group(rank: int) -> void:
	super._inspect_group(rank)
	lesson_changed.emit("2. Tap the 10 of Hearts in the yellow picker to steal it." if rank==10 else "No missing suit is available here. Cancel and try your 10s.")
func _heist_rank(rank: int, suit := "") -> void:
	if not g.apply({"t":"heist","p":0,"rank":rank,"suit":suit}): return
	# The normal rules resolve the heist; only the teaching feedback differs.
	_sync_piece()
	_main_btn.text="Heist complete"
	_main_btn.disabled=true
	lesson_changed.emit("You stole the 10 of Hearts. It is now in your stack. Replay to try again.")
func _done_piece() -> void:
	if g.piece_actor()==0:
		if is_instance_valid(_heist_picker) and not _heist_picker.get_meta("options",[]).is_empty(): _heist_rank(10,"H")
		else: _inspect_group(10)
