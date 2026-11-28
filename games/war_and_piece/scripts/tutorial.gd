extends GameTutorial
## How to Play War and Piece, step by step with animations.

const CARD := Vector2(132, 185)
const SMALL := Vector2(96, 134)


func _init() -> void:
	game_name = "War and Piece"
	accent = Color("#d6b57a")
	bg_color = Color("#14252c")
	panel_color = Color("#283c44")
	menu_scene = "res://games/war_and_piece/scenes/main.tscn"
	play_scene = "res://games/war_and_piece/scenes/game.tscn"
	steps = [
		["WIN CARDS. BUILD SETS.", "Collect the most of the 13 sets."],
		["1 · WAR", "Both flip a card. The higher card takes both. Ace is highest."],
		["TIE? GO TO WAR!", "Each adds 3 face-down + 1 face-up. Higher card takes the whole pile."],
		["2 · PIECE TOGETHER SETS", "When a deck runs out, Piece begins. Four suits of one rank make a set."],
		["TAKE A HEIST", "Steal a missing suit from a stack. Shields block one heist."],
		["KEEP GOING TO WIN", "War, then Piece, until all 13 sets are banked. Most sets wins!"],
	]


func _build_step(i: int) -> void:
	match i:
		0: _intro()
		1: _war()
		2: _tie()
		3: _piece()
		4: _heist()
		5: _finish()


## The deck splits in two: half for you, half for your opponent.
func _intro() -> void:
	label("YOUR DECK",Vector2(70,24),Vector2(250,34),20,UI.MUTED)
	label("OPPONENT",Vector2(400,24),Vector2(250,34),20,UI.MUTED)
	for k in 10:
		var v:=card(WarCardView,c(2,"S"),Vector2(280,72),Vector2(150,210),true)
		var mine:=k%2==0
		move(v,Vector2((125 if mine else 435)+(k/2)*4,96-(k/2)*4),0.15+k*.1,.45)
	pop(label("One deck. Two phases. Win cards in War, then turn your winnings into complete sets.",Vector2(60,374),Vector2(600,100),25),1.3)
	pop(bar("01   WAR",Vector2(60,530),Vector2(280,62),Color("#91734b")),1.5)
	pop(bar("02   PIECE",Vector2(380,530),Vector2(280,62),Color("#4d887e")),1.7)
	label("Flip cards.
Higher rank wins.",Vector2(60,612),Vector2(280,86),24)
	label("Collect four suits.
Bank the set.",Vector2(380,612),Vector2(280,86),24)

func _war() -> void:
	label("YOU",Vector2(90,24),Vector2(220,34),20,UI.MUTED)
	label("OPPONENT",Vector2(410,24),Vector2(220,34),20,UI.MUTED)
	var mine:=card(WarCardView,c(9,"S"),Vector2(118,90),Vector2(180,252),true)
	var theirs:=card(WarCardView,c(13,"H"),Vector2(422,90),Vector2(180,252),true)
	flip(mine,c(9,"S"),.4)
	flip(theirs,c(13,"H"),.8)
	label("vs",Vector2(320,185),Vector2(80,60),28,UI.MUTED)
	var win:=bar("KING WINS BOTH CARDS",Vector2(150,390),Vector2(420,60),Color("#91734b"))
	pop(win,1.3)
	pop(label("Your opponent's King beats your 9. Both cards go to their winnings.",Vector2(60,500),Vector2(600,100),25),1.6)
	label("RANK ORDER",Vector2(60,660),Vector2(600,28),18,UI.MUTED)
	bar("2  3  4  5  6  7  8  9  10  J  Q  K  A",Vector2(50,708),Vector2(620,58),Color("#405462"),UI.TEXT,23)

func _tie() -> void:
	label("OPPONENT",Vector2(40,20),Vector2(200,30),19,UI.MUTED,HORIZONTAL_ALIGNMENT_LEFT)
	label("YOU",Vector2(40,310),Vector2(200,30),19,UI.MUTED,HORIZONTAL_ALIGNMENT_LEFT)
	for row in 2:
		var y:=66+row*290
		pop(card(WarCardView,c(7,"C" if row==0 else "D"),Vector2(40,y),SMALL),row*.12)
		for k in 3:
			pop(card(WarCardView,c(2,"S"),Vector2(186+k*96,y),Vector2(86,120),true),.6+k*.25)
		var face:=c(4,"H") if row==0 else c(11,"S")
		var last:=card(WarCardView,face,Vector2(510,y),Vector2(120,168),true)
		flip(last,face,1.7+row*.3)
	label("TIED 7s",Vector2(28,245),Vector2(130,30),18,accent)
	label("3 FACE DOWN",Vector2(180,245),Vector2(280,30),18,UI.MUTED)
	label("1 FACE UP",Vector2(500,245),Vector2(140,30),18,UI.MUTED)
	pop(bar("YOUR JACK TAKES THE ENTIRE PILE",Vector2(60,560),Vector2(600,60),Color("#4d887e")),2.5)
	pop(label("Keep the cards in view: the Jack beats the 4, so you win every card shown. Another tie starts another war.",Vector2(60,680),Vector2(600,110),24),2.7)

func _piece() -> void:
	label("ONE RANK · FOUR SUITS",Vector2(40,30),Vector2(640,40),22,UI.MUTED)
	for k in 4:
		pop(card(WarCardView,c(8,"SHDC"[k]),Vector2(38+k*166,110),CARD),k*.2)
	pop(bar("SET COMPLETE   ✓",Vector2(160,350),Vector2(400,60),Color("#4d887e")),1.1)
	pop(label("When a deck runs out, Piece begins. Your won cards become your hand. Four suits of the same rank make a set.",Vector2(60,470),Vector2(600,120),24),1.3)
	pop(label("Complete sets bank automatically. Once banked, they are safe for the rest of the game.",Vector2(60,670),Vector2(600,90),24),1.6)

func _heist() -> void:
	var guide:=label("1. Tap your stack of 10s, just as you would in the game.",Vector2(40,4),Vector2(640,76),25,accent)
	var demo:=preload("res://games/war_and_piece/scripts/tutorial_heist.gd").new()
	demo.name="HeistDemo"
	demo.position=Vector2(36,100)
	demo.size=Vector2(720,620)
	demo.scale=Vector2(0.9,0.9)
	demo.lesson_changed.connect(func(text): guide.text=text)
	stage.add_child(demo)
	label("This is a practice example of the real controls. Shields block one heist automatically, then are used up.",Vector2(60,720),Vector2(600,100),23)


func _finish() -> void:
	for k in 4:
		pop(card(WarCardView,c(11,"SHDC"[k]),Vector2(38+k*166,40),CARD),k*.15)
	pop(bold("13 sets. One winner.",Vector2(40,280),Vector2(640,60),36,accent),.8)
	pop(label("Alternate War and Piece until all 13 sets are banked. The player with the most sets wins.",Vector2(60,390),Vector2(600,100),25),1.0)
	for k in 4:
		pop(bar("WAR" if k%2==0 else "PIECE",Vector2(40+k*170,560),Vector2(150,56),Color("#91734b") if k%2==0 else Color("#4d887e")),1.2+k*.15)
	pop(label("Make the crew yours: add yourself, your friends and your pets in My Cards.",Vector2(60,690),Vector2(600,90),24),1.8)
