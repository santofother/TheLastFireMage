class_name WardrobePanel
extends PanelContainer
## Wardrobe stall UI: flip through villager looks (the change shows on your body right away) and open the
## guidebook. Owner: lobby (funky-physics). Lives in LobbyWorld's LobbyUI. NET: local UI; the skin itself
## replicates through Player.villager_skin (MatchManager.change_character).
## Public API: `open()`, signals `closed`, `book_requested`.

signal closed
signal book_requested

var _portrait: TextureRect
var _name: Label


func _init() -> void:
	name = "Wardrobe"
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	offset_left = 40
	offset_right = 460
	offset_top = -300
	offset_bottom = 300
	add_theme_stylebox_override("panel", UiStyle.panel())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	add_child(v)
	v.add_child(UiStyle.heading("WARDROBE", 40))
	v.add_child(UiStyle.caption("Spin the rack! Your new look shows on you right away."))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var prev := Button.new()
	prev.text = "‹"
	UiStyle.style_arrow(prev)
	prev.pressed.connect(_cycle.bind(-1))
	row.add_child(prev)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(240, 240)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	row.add_child(_portrait)
	var next := Button.new()
	next.text = "›"
	UiStyle.style_arrow(next)
	next.pressed.connect(_cycle.bind(1))
	row.add_child(next)
	_name = UiStyle.heading("", 26)
	v.add_child(_name)
	var read := Button.new()
	read.text = "READ THE GUIDEBOOK"
	UiStyle.style_dark(read, 18)
	read.pressed.connect(func() -> void: book_requested.emit())
	v.add_child(read)
	var done := Button.new()
	done.name = "Done"
	done.text = "LOOKING GOOD"
	UiStyle.style_primary(done, 22)
	done.pressed.connect(func() -> void:
		visible = false
		closed.emit())
	v.add_child(done)
	visible = false


func open() -> void:
	visible = true
	_refresh()


func _cycle(direction: int) -> void:
	var match_system := GameEvents.system(&"match") as MatchManager
	if match_system:
		match_system.change_character(direction)
	_refresh()


func _refresh() -> void:
	var local := Players.local_player()
	var skin := VillagerSkins.clamp_id(local.villager_skin if local else VillagerSkins.local)
	var match_system := GameEvents.system(&"match") as MatchManager
	_portrait.texture = match_system.portrait(skin) if match_system else null
	_name.text = "%s Villager" % VillagerSkins.NAMES[skin]
