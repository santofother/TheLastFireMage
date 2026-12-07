class_name BookPanel
extends PanelContainer
## The illustrated guidebook from the wardrobe stall. Owner: lobby (funky-physics).
## NET: local UI only.
## Public API: `open()`, `page`, `PAGES`, signal `closed`.

signal closed

const _ILLUSTRATIONS: Array[Texture2D] = [
	preload("res://game/lobby/art/book_1.png"),
	preload("res://game/lobby/art/book_2.png"),
	preload("res://game/lobby/art/book_3.png"),
	preload("res://game/lobby/art/book_4.png"),
	preload("res://game/lobby/art/book_5.png"),
	preload("res://game/lobby/art/book_6.png"),
	preload("res://game/lobby/art/book_7.png"),
	preload("res://game/lobby/art/book_8.png"),
]

## [title, text] per page, in the same order as the illustrations.
const PAGES := [
	["Welcome to the Docks!", "This sleepy seaside town has one tiny problem: one of you is secretly the FIRE MAGE.\n\nEveryone else is a villager. This book will help you survive. Probably."],
	["The Fire Mage", "The mage gets a knife, can set it on fire (Q / right-click) and blast a Fire Wave (F).\n\nVillagers can't hurt the mage. Villagers can run, hide, scream and be clever."],
	["Villagers: just survive", "You get a head start. Hide in barrels, sprint over rooftops and stay alive until the timer runs out.\n\nTalk to each other! It's proximity voice, so the mage can hear you too. Whisper."],
	["Chickens are POWER", "Every chicken the mage catches makes their fire hotter.\n\nVillagers: pick chickens up (E) and hide them. A hidden chicken is a sad, powerless mage."],
	["The Firestorm", "A ring of rune-fire squeezes the town. Stay inside it.\n\nThe mage has to keep their power up, or the storm cooks them too. Ha."],
	["Friends are for throwing", "E picks up a friend. LMB throws them: aim up to land them on a roof. G puts them down gently. Held? Mash SPACE to wriggle free.\n\nThe mage can grab you too... and a STUNNED mage can be grabbed and thrown in the sea."],
	["Slap. Flop. Repeat.", "F slaps whoever is in front of you. X makes you go limp (great for playing dead).\n\nRunning over fish is a bad idea. Trampolines are a great idea. Barrels roll."],
	["Down, but not out", "Badly hurt villagers fall down instead of dying. Hold E on them to get them back up before they bleed out.\n\nOr carry them somewhere safer first. You're a good friend."],
]

var page := 0
var _picture: TextureRect
var _title: Label
var _text: Label
var _number: Label
var _prev: Button
var _next: Button


func _init() -> void:
	name = "Book"
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_left = -560
	offset_right = 560
	offset_top = -330
	offset_bottom = 330
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("f4e4c1")
	paper.border_color = Color("6b4423")
	paper.set_border_width_all(6)
	paper.set_corner_radius_all(14)
	paper.set_content_margin_all(26)
	paper.shadow_color = Color(0, 0, 0, 0.45)
	paper.shadow_size = 14
	add_theme_stylebox_override("panel", paper)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	add_child(v)
	var spread := HBoxContainer.new()
	spread.add_theme_constant_override("separation", 30)
	spread.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(spread)
	_picture = TextureRect.new()
	_picture.custom_minimum_size = Vector2(560, 420)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	spread.add_child(_picture)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 16)
	spread.add_child(words)
	_title = Label.new()
	_title.add_theme_font_override("font", UiStyle.title_font())
	_title.add_theme_font_size_override("font_size", 40)
	_title.add_theme_color_override("font_color", Color("7a1f1f"))
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(_title)
	_text = Label.new()
	_text.add_theme_font_override("font", UiStyle.body_font())
	_text.add_theme_font_size_override("font_size", 22)
	_text.add_theme_color_override("font_color", Color("3b2a1e"))
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = 420
	words.add_child(_text)
	var nav := HBoxContainer.new()
	nav.alignment = BoxContainer.ALIGNMENT_CENTER
	nav.add_theme_constant_override("separation", 24)
	v.add_child(nav)
	_prev = Button.new()
	_prev.text = "‹  PREV"
	UiStyle.style_dark(_prev, 18)
	_prev.pressed.connect(func() -> void: _turn(-1))
	nav.add_child(_prev)
	_number = Label.new()
	_number.add_theme_font_override("font", UiStyle.italic_font())
	_number.add_theme_font_size_override("font_size", 18)
	_number.add_theme_color_override("font_color", Color("6b4423"))
	nav.add_child(_number)
	_next = Button.new()
	_next.text = "NEXT  ›"
	UiStyle.style_dark(_next, 18)
	_next.pressed.connect(func() -> void: _turn(1))
	nav.add_child(_next)
	var close := Button.new()
	close.name = "Close"
	close.text = "CLOSE BOOK"
	UiStyle.style_primary(close, 18)
	close.pressed.connect(func() -> void:
		visible = false
		closed.emit())
	nav.add_child(close)
	visible = false


func open() -> void:
	visible = true
	_show_page()


func _turn(step: int) -> void:
	page = clampi(page + step, 0, PAGES.size() - 1)
	_show_page()
	Sfx.play_ui(&"ui_click")


func _show_page() -> void:
	_picture.texture = _ILLUSTRATIONS[page]
	_title.text = PAGES[page][0]
	_text.text = PAGES[page][1]
	_number.text = "page %d of %d" % [page + 1, PAGES.size()]
	_prev.disabled = page == 0
	_next.disabled = page == PAGES.size() - 1
