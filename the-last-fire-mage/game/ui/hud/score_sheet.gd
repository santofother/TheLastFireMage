class_name ScoreSheet
extends Control
## One player table card in the menu look (UiStyle: plum panel, gold trim, serif caps). Owner: S22 (UI pass at
## the user's request). Used three ways: the round results (Hud "Results"), the hold-Tab scoreboard (Hud
## "Scoreboard") and the final party standings (RoundEndPanel). Full screen and mouse-transparent; the card is
## centred, with an optional dim backdrop. RoundEndPanel puts its countdown line and buttons in `footer`.
## Public API:
## - `show_sheet(data)`: data = {title, subtitle, note, accent: Color, text, show_round: bool,
##   rows: Array of {name, role (Enums.Role, -1 = none), alive (bool, or null = no status), kills (int, -1 = none),
##   round (int), total (int), local (bool), speaking (bool)}, awards: Array of {title, name, detail}}.
##   Rebuilds only when something changed, so calling it every HUD refresh is cheap.
## - `text`: plain-text copy of what is shown (tests and logs grep it). `footer`: VBoxContainer slot.
## NET: local UI on every peer.

const ROLE_TAGS := {Enums.Role.MAGE: ["MAGE", Color("b8431f")], Enums.Role.VILLAGER: ["VILLAGER", Color("587f42")],
	Enums.Role.SPECTATOR: ["SPECTATOR", Color("5a5778")]}
const MUTED := Color("d9bf93")
const ALIVE := Color("a8e08f")
const DEAD := Color("ff8a70")
const COLS := {"rank": 30, "role": 100, "status": 70, "kills": 56, "round": 70, "total": 70} # px at 1280x720

## Plain-text copy of the sheet (title, one line per player, awards).
var text := ""
## Slot at the bottom of the card (RoundEndPanel's countdown and buttons).
var footer: VBoxContainer

var _width := 760.0
var _panel: PanelContainer
var _title: Label
var _subtitle: Label
var _note: Label
var _header: HBoxContainer
var _rows: VBoxContainer
var _awards_box: VBoxContainer
var _awards: GridContainer
var _signature := ""


## `width`: card width in px (1280x720 canvas). `dim`: backdrop alpha behind the card (0 = none).
func _init(width := 760.0, dim := 0.0) -> void:
	_width = width
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if dim > 0.0:
		var shade := ColorRect.new()
		shade.name = "Dim"
		shade.color = Color(0.04, 0.02, 0.06, dim)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(shade)
	_build()


## Shows `data` (see the file header). Cheap when nothing changed.
func show_sheet(data: Dictionary) -> void:
	text = String(data.get("text", ""))
	_title.text = String(data.get("title", ""))
	var accent: Color = data.get("accent", UiStyle.GOLD)
	if _title.get_theme_color(&"font_color") != accent: # S25: an override lays the card out again
		_title.add_theme_color_override(&"font_color", accent)
	_subtitle.text = String(data.get("subtitle", ""))
	_subtitle.visible = not _subtitle.text.is_empty()
	_note.text = String(data.get("note", ""))
	_note.visible = not _note.text.is_empty()
	var rows: Array = data.get("rows", [])
	var show_round := bool(data.get("show_round", false))
	var awards: Array = data.get("awards", [])
	# WHY: the HUD calls this ten times a second; only rebuild the table when its content changed.
	var signature := var_to_str([rows, awards, show_round])
	if signature == _signature:
		return
	_signature = signature
	var compact := rows.size() > 7
	_fill_header(show_round, rows)
	for child in _rows.get_children():
		child.free()
	for i in rows.size():
		_rows.add_child(_row(rows[i], i, show_round, compact))
	if rows.is_empty():
		var none := _cell("No players yet.", 0, MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		none.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_rows.add_child(none)
	_awards_box.visible = not awards.is_empty()
	for child in _awards.get_children():
		child.free()
	_awards.columns = clampi(awards.size(), 1, 2 if awards.size() == 4 else 3)
	for a: Dictionary in awards:
		_awards.add_child(_award_card(a))


func _build() -> void:
	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	_panel.name = "Card"
	_panel.custom_minimum_size.x = _width
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := UiStyle.panel()
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 16
	style.content_margin_bottom = 18
	_panel.add_theme_stylebox_override(&"panel", style)
	center.add_child(_panel)
	var v := VBoxContainer.new()
	v.name = "V"
	v.add_theme_constant_override(&"separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(v)
	_title = UiStyle.heading("", 36)
	_title.name = "Title"
	v.add_child(_title)
	_subtitle = UiStyle.footer("", 18)
	_subtitle.name = "Subtitle"
	v.add_child(_subtitle)
	_note = UiStyle.caption("", 14)
	_note.name = "Note"
	_note.add_theme_color_override(&"font_color", MUTED)
	v.add_child(_note)
	v.add_child(_divider())
	_header = HBoxContainer.new()
	_header.name = "Header"
	_header.add_theme_constant_override(&"separation", 8)
	v.add_child(_header)
	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.add_theme_constant_override(&"separation", 3)
	v.add_child(_rows)
	_awards_box = VBoxContainer.new()
	_awards_box.name = "Awards"
	_awards_box.add_theme_constant_override(&"separation", 6)
	_awards_box.add_child(_divider("AWARDS"))
	_awards = GridContainer.new()
	_awards.add_theme_constant_override(&"h_separation", 8)
	_awards.add_theme_constant_override(&"v_separation", 6)
	_awards_box.add_child(_awards)
	v.add_child(_awards_box)
	footer = VBoxContainer.new()
	footer.name = "Footer"
	footer.add_theme_constant_override(&"separation", 8)
	v.add_child(footer)


func _fill_header(show_round: bool, rows: Array) -> void:
	for child in _header.get_children():
		child.free()
	var has_role := rows.any(func(r: Dictionary) -> bool: return int(r.get("role", -1)) >= 0)
	var has_status := rows.any(func(r: Dictionary) -> bool: return r.get("alive") != null)
	var has_kills := rows.any(func(r: Dictionary) -> bool: return int(r.get("kills", -1)) >= 0)
	_header.add_child(_head("#", COLS.rank, HORIZONTAL_ALIGNMENT_CENTER))
	var player := _head("PLAYER", 0, HORIZONTAL_ALIGNMENT_LEFT)
	player.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.add_child(player)
	if has_role:
		_header.add_child(_head("ROLE", COLS.role, HORIZONTAL_ALIGNMENT_CENTER))
	if has_status:
		_header.add_child(_head("STATUS", COLS.status, HORIZONTAL_ALIGNMENT_CENTER))
	if has_kills:
		_header.add_child(_head("KILLS", COLS.kills, HORIZONTAL_ALIGNMENT_CENTER))
	if show_round:
		_header.add_child(_head("ROUND", COLS.round, HORIZONTAL_ALIGNMENT_RIGHT))
	_header.add_child(_head("TOTAL", COLS.total, HORIZONTAL_ALIGNMENT_RIGHT))
	var pad := Control.new() # WHY: rows end with the same 2 px pad, so the columns line up
	pad.custom_minimum_size.x = 2
	_header.add_child(pad)
	_header.set_meta(&"cols", [has_role, has_status, has_kills])


func _row(r: Dictionary, index: int, show_round: bool, compact: bool) -> Control:
	var cols: Array = _header.get_meta(&"cols", [true, true, true])
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 0.92, 0.8, 0.06) if index % 2 == 0 else Color(1, 0.92, 0.8, 0.015)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 0
	sb.content_margin_right = 0
	if bool(r.get("local", false)):
		sb.bg_color = Color(0.95, 0.72, 0.35, 0.16)
		sb.border_color = UiStyle.GOLD_DARK
		sb.set_border_width_all(1)
	pc.add_theme_stylebox_override(&"panel", sb)
	pc.custom_minimum_size.y = 25 if compact else 30
	var h := HBoxContainer.new()
	h.add_theme_constant_override(&"separation", 8)
	pc.add_child(h)
	var fsize := 16 if compact else 18
	h.add_child(_cell(str(index + 1), COLS.rank, MUTED, HORIZONTAL_ALIGNMENT_CENTER, fsize))
	var name_box := HBoxContainer.new()
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.add_theme_constant_override(&"separation", 4)
	var dot := _cell("●" if bool(r.get("speaking", false)) else "", 14, Color("ffb766"), HORIZONTAL_ALIGNMENT_CENTER, 12)
	name_box.add_child(dot)
	var who := _cell(String(r.get("name", "?")), 0, UiStyle.CREAM, HORIZONTAL_ALIGNMENT_LEFT, fsize, UiStyle.body_font())
	who.clip_text = true
	who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.add_child(who)
	if bool(r.get("local", false)):
		name_box.add_child(_cell("YOU", 34, UiStyle.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, 12))
	h.add_child(name_box)
	if cols[0]:
		h.add_child(_role_tag(int(r.get("role", -1))))
	if cols[1]:
		var alive: Variant = r.get("alive")
		var status := "" if alive == null else ("ALIVE" if alive else "DEAD")
		h.add_child(_cell(status, COLS.status, ALIVE if alive == true else DEAD, HORIZONTAL_ALIGNMENT_CENTER, 13))
	if cols[2]:
		var kills := int(r.get("kills", -1))
		h.add_child(_cell("" if kills < 0 else str(kills), COLS.kills, UiStyle.CREAM, HORIZONTAL_ALIGNMENT_CENTER, fsize))
	if show_round:
		var pts := int(r.get("round", 0))
		h.add_child(_cell("%+d" % pts if pts != 0 else "0", COLS.round, Color("ffcf8a") if pts > 0 else MUTED,
			HORIZONTAL_ALIGNMENT_RIGHT, fsize))
	var total := _cell(str(int(r.get("total", 0))), COLS.total, UiStyle.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, fsize + 1)
	h.add_child(total)
	var pad := Control.new()
	pad.custom_minimum_size.x = 2
	h.add_child(pad)
	if r.get("alive") == false:
		pc.modulate = Color(1, 1, 1, 0.68)
	return pc


func _role_tag(role: int) -> Control:
	var holder := CenterContainer.new()
	holder.custom_minimum_size.x = COLS.role
	if not ROLE_TAGS.has(role):
		return holder
	var tag := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = ROLE_TAGS[role][1]
	sb.set_corner_radius_all(9)
	sb.content_margin_left = 9
	sb.content_margin_right = 9
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	tag.add_theme_stylebox_override(&"panel", sb)
	tag.add_child(_cell(ROLE_TAGS[role][0], 0, Color("fff4e0"), HORIZONTAL_ALIGNMENT_CENTER, 12))
	holder.add_child(tag)
	return holder


func _award_card(a: Dictionary) -> Control:
	var pc := PanelContainer.new()
	var sb := UiStyle.card(true)
	sb.set_content_margin_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.set_border_width_all(1)
	pc.add_theme_stylebox_override(&"panel", sb)
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override(&"separation", 0)
	pc.add_child(v)
	v.add_child(_cell(String(a.get("title", "")).to_upper(), 0, UiStyle.GOLD, HORIZONTAL_ALIGNMENT_CENTER, 13))
	var line := _cell("%s · %s" % [a.get("name", "?"), a.get("detail", "")], 0, UiStyle.CREAM, HORIZONTAL_ALIGNMENT_CENTER, 14,
		UiStyle.body_font())
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(line)
	return pc


func _divider(label := "") -> Label:
	var l := UiStyle.ornament(label, 13)
	l.add_theme_color_override(&"font_color", Color("b98745"))
	return l


func _head(caption: String, width: int, align: HorizontalAlignment) -> Label:
	return _cell(caption, width, MUTED, align, 12)


func _cell(value: String, width: int, color: Color, align: HorizontalAlignment, font_size := 16, font: Font = null) -> Label:
	var l := Label.new()
	l.text = value
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size.x = width
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override(&"font", font if font else UiStyle.title_font())
	l.add_theme_font_size_override(&"font_size", font_size)
	l.add_theme_color_override(&"font_color", color)
	l.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.45))
	l.add_theme_constant_override(&"shadow_offset_y", 1)
	return l
