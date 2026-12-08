extends PanelContainer
## Host-only "GAME SETTINGS" overlay opened from the lobby. Owner: menu-testing; S21 (I18) rebuilt it with tabs.
## Built from GameSettings.DEFS: a tab bar (GameSettings.TABS), a search box that filters by label across every tab,
## one row per setting (mult = percentage slider, toggle = switch, choice = dropdown), a notice line for group rules,
## and Reset tab / Reset all.
## S21b: a preset row (pick a preset + LOAD, type a name + SAVE, DELETE your own). Saving/deleting writes the
## host's own `user://` file directly (GameSettings.save_preset); loading goes through MatchManager so it's broadcast.
## Public API: signals `changed(id, value)`, `reset_requested(tab)` ("" = all tabs) and `preset_requested(name)`;
## `show_values(values)` mirrors the broadcast values without emitting; `show_notice(text)`; `select_tab(tab)`;
## `set_search(text)`; `visible_ids()` (rows currently shown, for tests); `refresh_presets(select)`.
## NET: UI only; MatchManager (server) turns the signals into GameSettings calls and a broadcast.

signal changed(id: String, value: Variant)
signal reset_requested(tab: String)
## The host picked a preset and pressed LOAD.
signal preset_requested(preset: String)

const MIN_PCT := 25.0
const MAX_PCT := 300.0

var _rows := {} # id -> {row, control, pct, tab, text}
var _tab_buttons := {}
var _tab := "Match"
var _search: LineEdit
var _notice: Label
var _notice_left := 0.0
var _preset_pick: OptionButton
var _preset_name: LineEdit
var _preset_delete: Button


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_left = -420
	offset_right = 420
	offset_top = -360
	offset_bottom = 360
	add_theme_stylebox_override("panel", UiStyle.panel())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	v.add_child(UiStyle.heading("GAME SETTINGS", 32))
	v.add_child(UiStyle.caption("Applies to the next round, for everyone. 100% = normal balance."))
	_search = LineEdit.new()
	_search.placeholder_text = "Search all settings..."
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_t: String) -> void: _refilter())
	v.add_child(_search)
	v.add_child(_make_preset_row())
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 4)
	var group := ButtonGroup.new()
	for tab in GameSettings.TABS:
		var b := Button.new()
		b.text = tab
		b.toggle_mode = true
		b.button_group = group
		b.pressed.connect(select_tab.bind(tab))
		_tab_buttons[tab] = b
		tabs.add_child(b)
	v.add_child(tabs)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	v.add_child(scroll)
	for d in GameSettings.all_defs():
		list.add_child(_make_row(d))
	_notice = Label.new()
	_notice.add_theme_color_override("font_color", Color(1.0, 0.78, 0.35))
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_notice)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	var reset_tab := Button.new()
	reset_tab.text = "RESET TAB"
	reset_tab.pressed.connect(func() -> void: reset_requested.emit(_tab))
	var reset_all := Button.new()
	reset_all.text = "RESET ALL"
	reset_all.pressed.connect(func() -> void: reset_requested.emit(""))
	var close := Button.new()
	close.text = "DONE"
	close.pressed.connect(func() -> void: visible = false)
	UiStyle.style_primary(close, 20)
	buttons.add_child(reset_tab)
	buttons.add_child(reset_all)
	buttons.add_child(close)
	v.add_child(buttons)
	visible = false
	select_tab("Match")


func _process(delta: float) -> void:
	if _notice_left > 0.0:
		_notice_left -= delta
		if _notice_left <= 0.0:
			_notice.text = ""


## Shows one tab (clears the search).
func select_tab(tab: String) -> void:
	_tab = tab
	if _tab_buttons.has(tab):
		(_tab_buttons[tab] as Button).set_pressed_no_signal(true)
	if _search and not _search.text.is_empty():
		_search.text = ""
	_refilter()


## Filters rows by label/help across every tab ("" = back to the current tab).
func set_search(text: String) -> void:
	_search.text = text
	_refilter()


## Ids of the rows shown right now.
func visible_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for id in _rows:
		if (_rows[id]["row"] as Control).visible:
			out.append(id)
	return out


## Shows a short host notice (group rules) for a few seconds.
func show_notice(text: String) -> void:
	_notice.text = text
	_notice_left = 5.0


## Mirrors externally set values into the controls without emitting `changed`.
func show_values(vals: Dictionary) -> void:
	for id in _rows:
		var r: Dictionary = _rows[id]
		var d := GameSettings.def(StringName(id))
		var v: Variant = vals.get(id, GameSettings.default_of(d))
		match String(d.get("kind", "mult")):
			"toggle":
				(r["control"] as CheckButton).set_pressed_no_signal(bool(v))
			"choice":
				var ob := r["control"] as OptionButton
				var idx := Array(d["options"]).find(String(v))
				if idx >= 0:
					ob.select(idx)
			_:
				var pct := int(round(float(v) * 100.0))
				(r["control"] as HSlider).set_value_no_signal(pct)
				(r["pct"] as Label).text = "%d%%" % pct


## Rebuilds the preset dropdown (built-ins, then the host's own) and selects `select` when it exists.
func refresh_presets(select := "") -> void:
	_preset_pick.clear()
	for n in GameSettings.preset_names():
		_preset_pick.add_item(n + ("" if GameSettings.is_builtin_preset(n) else "  (yours)"))
		_preset_pick.set_item_metadata(_preset_pick.item_count - 1, n)
	var idx := Array(GameSettings.preset_names()).find(select)
	_preset_pick.select(maxi(idx, 0))
	_on_preset_picked(_preset_pick.selected)


func _make_preset_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = "Preset"
	row.add_child(lbl)
	_preset_pick = OptionButton.new()
	_preset_pick.custom_minimum_size.x = 230
	_preset_pick.item_selected.connect(_on_preset_picked)
	row.add_child(_preset_pick)
	var load_btn := Button.new()
	load_btn.text = "LOAD"
	load_btn.tooltip_text = "Replace every setting with this preset (for everyone)."
	load_btn.pressed.connect(func() -> void:
		if _preset_pick.selected >= 0:
			preset_requested.emit(String(_preset_pick.get_item_metadata(_preset_pick.selected))))
	row.add_child(load_btn)
	_preset_delete = Button.new()
	_preset_delete.text = "DELETE"
	_preset_delete.tooltip_text = "Delete this preset (only your own)."
	_preset_delete.pressed.connect(func() -> void:
		var n := String(_preset_pick.get_item_metadata(_preset_pick.selected))
		if GameSettings.delete_preset(n):
			show_notice("Preset '%s' deleted" % n)
			refresh_presets())
	row.add_child(_preset_delete)
	_preset_name = LineEdit.new()
	_preset_name.placeholder_text = "Name for the current settings"
	_preset_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_preset_name)
	var save := Button.new()
	save.text = "SAVE"
	save.tooltip_text = "Save the current settings under this name (on this computer)."
	save.pressed.connect(func() -> void:
		var n := _preset_name.text.strip_edges()
		if GameSettings.is_builtin_preset(n):
			show_notice("'%s' is a built-in preset: pick another name" % n)
		elif GameSettings.save_preset(n):
			show_notice("Saved preset '%s'" % n)
			_preset_name.text = ""
			refresh_presets(n)
		elif not n.is_empty():
			show_notice("Couldn't save '%s'" % n))
	row.add_child(save)
	refresh_presets.call_deferred()
	return row


func _on_preset_picked(i: int) -> void:
	if i >= 0 and i < _preset_pick.item_count:
		_preset_delete.disabled = GameSettings.is_builtin_preset(String(_preset_pick.get_item_metadata(i)))


func _make_row(d: Dictionary) -> Control:
	var id := String(d["id"])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.tooltip_text = String(d.get("help", ""))
	var name_label := Label.new()
	name_label.text = d["label"]
	name_label.custom_minimum_size.x = 300
	name_label.tooltip_text = row.tooltip_text
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(name_label)
	var entry := {"row": row, "tab": d["tab"], "label": name_label,
		"text": (String(d["label"]) + " " + String(d.get("help", ""))).to_lower()}
	match String(d.get("kind", "mult")):
		"toggle":
			var c := CheckButton.new()
			c.button_pressed = bool(GameSettings.default_of(d))
			c.toggled.connect(func(on: bool) -> void: changed.emit(id, on))
			row.add_child(c)
			entry["control"] = c
		"choice":
			var ob := OptionButton.new()
			for o in d["options"]:
				ob.add_item(String(o).capitalize())
			ob.select(Array(d["options"]).find(String(GameSettings.default_of(d))))
			ob.custom_minimum_size.x = 240
			ob.item_selected.connect(func(i: int) -> void: changed.emit(id, String(d["options"][i])))
			row.add_child(ob)
			entry["control"] = ob
		_:
			var s := HSlider.new()
			s.min_value = MIN_PCT
			s.max_value = MAX_PCT
			s.step = 5
			s.value = 100
			s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			s.custom_minimum_size = Vector2(220, 28)
			var pct := Label.new()
			pct.custom_minimum_size.x = 64
			pct.text = "100%"
			s.value_changed.connect(func(val: float) -> void:
				pct.text = "%d%%" % int(val)
				changed.emit(id, val / 100.0))
			row.add_child(s)
			row.add_child(pct)
			entry["control"] = s
			entry["pct"] = pct
	_rows[id] = entry
	return row


func _refilter() -> void:
	var q := _search.text.strip_edges().to_lower() if _search else ""
	for id in _rows:
		var r: Dictionary = _rows[id]
		var show: bool = (String(r["text"]).contains(q)) if not q.is_empty() else r["tab"] == _tab
		(r["row"] as Control).visible = show
		var d := GameSettings.def(StringName(id))
		(r["label"] as Label).text = (String(d["label"]) + "  · " + String(r["tab"])) if not q.is_empty() else String(d["label"])
