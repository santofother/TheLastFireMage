class_name RoundEndPanel
extends Control
## Round-end choices from the P1 playtest notes. Owner: S17. Child of Hud, outside its round root, so it also
## shows in the docks lobby.
## - RESULTS (between rounds): "round N of M · next round in N s". The next mage's round still starts by
##   itself when the results timer runs out. Host: NEXT ROUND NOW (MatchManager.skip_results) and END GAME
##   (MatchManager.end_game). Everyone: LEAVE LOBBY.
## - After the party (GameEvents.party_ended, back on the docks): FINAL STANDINGS. Host: PLAY AGAIN (same
##   lobby, new party through the docks countdown, nobody has to leave). Everyone: BACK TO THE DOCKS, LEAVE.
## S22: in results mode the countdown line and buttons sit in the HUD's results card footer (Hud.results); the
## final standings use the same ScoreSheet card. Falls back to a strip under the card if the HUD has no results.
## NET: local UI on every peer. Host buttons call server functions directly (the host is the server);
## LEAVE is local (NetworkManager.leave).
## Public API: `mode` (&"", &"results", &"final"), `info_text()`, `press(action)` with action
## &"next" / &"end" / &"again" / &"docks" / &"leave" (the buttons call it; tests too).

## What the panel shows now: &"" (hidden), &"results" or &"final".
var mode: StringName = &""

var _final_open := false
var _standings: Array = []
var _mouse_freed := false
var _final: ScoreSheet
var _info: Label
var _buttons: HBoxContainer
var _next_btn: Button
var _end_btn: Button
var _again_btn: Button
var _docks_btn: Button
var _leave_btn: Button


func _ready() -> void:
	name = "RoundEnd"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	GameEvents.party_ended.connect(_on_party_ended)
	GameEvents.phase_changed.connect(_on_phase)
	NetworkManager.session_ended.connect(func(_reason: String) -> void:
		_final_open = false
		_standings.clear())
	_apply(&"")


## Runs one button's action. Host-only actions do nothing on clients.
func press(action: StringName) -> void:
	var match_system := GameEvents.system(&"match") as MatchManager
	var host := match_system != null and Net.is_server(match_system)
	match action:
		&"next":
			if host:
				match_system.skip_results()
		&"end":
			if host:
				match_system.end_game()
		&"again":
			if not host:
				return
			var lobby := GameEvents.system(&"lobby")
			var started: bool = lobby.request_start() if lobby and lobby.has_method(&"request_start") else false
			if lobby == null:
				match_system.host_start()
				started = true
			if started:
				_final_open = false
		&"docks":
			_final_open = false
		&"leave":
			_final_open = false
			NetworkManager.leave("Left game")
	print("[Match] Round-end button ", action)


## The countdown / waiting line under the results (or under the final standings).
func info_text() -> String:
	return _info.text if _info else ""


func _process(_delta: float) -> void:
	var match_system := GameEvents.system(&"match") as MatchManager
	var phase: int = match_system.phase if match_system else Enums.Phase.LOBBY
	var want: StringName = &""
	if match_system != null and phase == Enums.Phase.RESULTS:
		want = &"results"
	elif _final_open and phase == Enums.Phase.LOBBY:
		want = &"final"
	if want != mode:
		_apply(want)
	elif mode == &"final" and _mouse_freed and DisplayServer.get_name() != "headless" \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# WHY: something else took the mouse back (e.g. the Esc menu closing): treat it as BACK TO THE DOCKS
		# instead of leaving buttons nobody can click.
		_mouse_freed = false
		_final_open = false
		_apply(&"")
	if mode != &"":
		_update(match_system)


func _on_party_ended(standings: Array) -> void:
	_standings = standings.duplicate()
	_final_open = true


func _on_phase(phase: int, _duration: float) -> void:
	if phase == Enums.Phase.ROLE_REVEAL or phase == Enums.Phase.HEAD_START:
		_final_open = false # a new party started (PLAY AGAIN, or the host's START ROUND)


func _apply(next: StringName) -> void:
	mode = next
	visible = next != &""
	_final.visible = next == &"final"
	if next == &"" and _info.get_parent() != _final.footer:
		# Park the line + buttons in our own hidden card, so they never linger in the HUD's results card.
		_info.reparent(_final.footer, false)
		_buttons.reparent(_final.footer, false)
	_free_mouse(next != &"")


func _update(match_system: MatchManager) -> void:
	var host := match_system != null and Net.is_server(match_system)
	var scoring := GameEvents.system(&"scoring")
	var party: bool = scoring != null and bool(scoring.get(&"party_active"))
	var last: bool = scoring != null and scoring.has_method(&"is_last_round") and scoring.is_last_round()
	if mode == &"results":
		var seconds := ceili(match_system.time_left)
		if party and not last:
			_info.text = "ROUND %d OF %d DONE  ·  NEXT ROUND IN %d s" % [scoring.round_index, scoring.round_total, seconds]
		elif party:
			_info.text = "LAST ROUND DONE  ·  FINAL STANDINGS IN %d s" % seconds
		else:
			_info.text = "BACK TO THE DOCKS IN %d s" % seconds
		if not host:
			_info.text += "\nWaiting for the host"
		_next_btn.text = "NEXT ROUND NOW" if party and not last else ("FINAL STANDINGS NOW" if party else "TO THE DOCKS NOW")
		_next_btn.visible = host
		_end_btn.visible = host and party and not last
		_again_btn.visible = false
		_docks_btn.visible = false
	else:
		var rows: Array = []
		var me := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 0
		for entry: Dictionary in _standings:
			var id := int(entry.get("peer_id", entry.get("id", 0)))
			rows.append({"name": String(entry.get("name", "?")), "role": -1, "alive": null, "kills": -1,
				"total": int(entry.get("total", 0)), "local": id != 0 and id == me})
		var champion := String(_standings[0].get("name", "")) if not _standings.is_empty() else ""
		_final.show_sheet({"title": "FINAL STANDINGS", "rows": rows,
			"subtitle": ("%s is the champion" % champion) if champion else "No rounds were finished."})
		_info.text = "Play again with the same lobby, or walk the docks." if host else "Waiting for the host to play again."
		_next_btn.visible = false
		_end_btn.visible = false
		_again_btn.visible = host
		_docks_btn.visible = true
	_leave_btn.text = "CLOSE LOBBY" if host else "LEAVE LOBBY"
	_place_info()


# Results mode: the line + buttons sit in the HUD results card's footer (or a strip if there is no card).
# Final mode: in the final standings card.
func _place_info() -> void:
	var hud := get_parent() as Hud
	var holder: Control = self
	if mode == &"final":
		holder = _final.footer
	elif hud != null and hud.results != null and hud.showing_results():
		holder = hud.results.footer
	if _info.get_parent() != holder:
		_info.reparent(holder, false)
		_buttons.reparent(holder, false)
	if holder == self:
		for c: Control in [_info, _buttons]:
			c.set_anchors_preset(Control.PRESET_TOP_LEFT)
			c.anchor_left = .2
			c.anchor_right = .8
		_info.anchor_top = .785
		_info.anchor_bottom = .845
		_buttons.anchor_top = .85
		_buttons.anchor_bottom = .9
		for c: Control in [_info, _buttons]:
			c.offset_left = 0
			c.offset_right = 0
			c.offset_top = 0
			c.offset_bottom = 0


func _free_mouse(free: bool) -> void:
	if DisplayServer.get_name() == "headless" or not NetworkManager.is_in_session():
		_mouse_freed = free
		return
	if free:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_mouse_freed = true
		return
	if not _mouse_freed:
		return
	_mouse_freed = false
	var menu := get_tree().root.find_child("Menu", true, false) as CanvasLayer
	var menu_open := menu != null and menu.get(&"_root") != null and (menu.get(&"_root") as Control).visible
	var lobby := GameEvents.system(&"lobby")
	var panel_open: bool = lobby != null and lobby.has_method(&"any_panel_open") and lobby.any_panel_open()
	if not menu_open and not panel_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _build() -> void:
	_final = ScoreSheet.new(620.0, 0.45)
	_final.name = "Final"
	add_child(_final)
	_info = Label.new()
	_info.name = "Info"
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_info.add_theme_font_override("font", UiStyle.title_font())
	_info.add_theme_font_size_override("font_size", 18)
	_info.add_theme_color_override("font_color", Color("ffb766"))
	_info.add_theme_color_override("font_shadow_color", Color.BLACK)
	_info.add_theme_constant_override("shadow_offset_x", 1)
	_info.add_theme_constant_override("shadow_offset_y", 2)
	_final.footer.add_child(_info)
	_buttons = HBoxContainer.new()
	_buttons.name = "Buttons"
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 14)
	_final.footer.add_child(_buttons)
	_next_btn = _button("NEXT ROUND NOW", &"next", true)
	_end_btn = _button("END GAME", &"end", false)
	_again_btn = _button("PLAY AGAIN", &"again", true)
	_docks_btn = _button("BACK TO THE DOCKS", &"docks", false)
	_leave_btn = _button("LEAVE LOBBY", &"leave", false)


func _button(text: String, action: StringName, primary: bool) -> Button:
	var b := Button.new()
	b.name = String(action).capitalize() + "Button"
	b.text = text
	b.custom_minimum_size = Vector2(190, 42)
	if primary:
		UiStyle.style_primary(b, 20)
	else:
		UiStyle.style_dark(b, 18)
	b.pressed.connect(press.bind(action))
	_buttons.add_child(b)
	return b
