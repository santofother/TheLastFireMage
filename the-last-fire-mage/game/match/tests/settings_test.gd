extends Node
## Host settings (I18) regression. Owner: S21. Run by tools/tests/settings_test.sh.
## Host (`--settings-preset=Testing: no storm --setting=storm_on=off,speed=150%`): checks the CLI values, named
## presets (S21b: built-ins valid, save/load/delete in a test-only file, LOAD through the panel path), the group
## rules, the panel's tabs and search, then changes a value through the host panel path. Clients: the early one and a late joiner must
## end up with the host's values (CLI toggle off, speed factor applied to their own tuning, panel change).
## NET: host = server; clients only read.

var _fails := 0
var _match: MatchManager
var _joined := {}


func _ready() -> void:
	NetworkManager.player_registered.connect(func(id: int, _n: String) -> void: _joined[id] = true)
	add_child(load("res://game/main.tscn").instantiate())
	get_tree().create_timer(60.0).timeout.connect(func() -> void:
		print("[TEST] FAIL watchdog")
		get_tree().quit(1))
	_run.call_deferred()


func _run() -> void:
	await _until(func() -> bool: return GameEvents.system(&"match") != null and Players.local_player() != null, 1800)
	_match = GameEvents.system(&"match") as MatchManager
	if NetworkManager.args.has("host"):
		await _host()
	else:
		await _client()
	print("[TEST] SETTINGS %s PASSED" % ("HOST" if NetworkManager.args.has("host") else "CLIENT") if _fails == 0
		else "[TEST] SETTINGS FAILED (%d)" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _host() -> void:
	_check(not GameSettings.enabled(&"storm_on"), "CLI turned the storm off on the host")
	_check(is_equal_approx(GameSettings.factor(&"speed"), 1.5), "CLI '150%' set the speed factor")
	_check(GameSettings.enabled(&"made_up_id"), "unknown ids count as on")
	_check(is_equal_approx(GameSettings.factor(&"length"), 3.0), "CLI --settings-preset applied before --setting")
	await _presets()
	# Group rules with test-only defs (real sky/dead_view members are hidden meanwhile).
	GameSettings._test_only = true
	GameSettings._test_defs = [
		{"id": "t_a", "label": "Test A", "tab": "Debug", "kind": "toggle", "group": "sky"},
		{"id": "t_b", "label": "Test B", "tab": "Debug", "kind": "toggle", "default": false, "group": "sky"},
		{"id": "t_c", "label": "Test C", "tab": "Debug", "kind": "toggle", "group": "dead_view"},
		{"id": "t_d", "label": "Test D", "tab": "Debug", "kind": "toggle", "group": "dead_view"},
		{"id": "t_e", "label": "Test E", "tab": "Debug", "kind": "choice", "options": ["none", "x", "y"],
			"group": "sky", "group_options": ["y"]},
	]
	var notes := GameSettings.set_value(&"t_b", true)
	_check(GameSettings.enabled(&"t_b") and not GameSettings.enabled(&"t_a") and notes.size() == 1
		and notes[0].contains("Test A turned off"), "exclusive group keeps one on: %s" % [notes])
	notes = GameSettings.set_value(&"t_e", "x")
	_check(notes.is_empty() and GameSettings.enabled(&"t_b"), "a choice option outside group_options doesn't clash")
	notes = GameSettings.set_value(&"t_e", "y")
	_check(not GameSettings.enabled(&"t_b") and notes.size() == 1, "a group option turns the toggle off")
	GameSettings.set_value(&"t_c", false)
	notes = GameSettings.set_value(&"t_d", false)
	_check(GameSettings.enabled(&"t_d") and notes.size() == 1 and notes[0].contains("kept on"),
		"at_least_one group keeps the last member on")
	GameSettings.reset_tab("Debug")
	_check(GameSettings.enabled(&"t_a") and GameSettings.choice(&"t_e") == &"none", "RESET TAB restores defaults")
	GameSettings._test_defs = []
	GameSettings._test_only = false
	_check(not GameSettings.enabled(&"storm_on"), "RESET TAB left other tabs alone")
	# Panel: tabs and search.
	var panel = _match.get(&"_settings_panel")
	panel.select_tab("Villagers")
	var rows: Array = Array(panel.visible_ids())
	var want: Array = GameSettings.all_defs().filter(func(d: Dictionary) -> bool: return d.tab == "Villagers") \
			.map(func(d: Dictionary) -> String: return String(d.id))
	_check(rows == want and rows.slice(0, 4) == ["health", "fall", "speed", "stamina"] and not rows.has("storm"),
			"Villagers tab shows only its own rows, in order: %s" % [rows])
	panel.set_search("STORM")
	var found: Array = Array(panel.visible_ids())
	_check(found.has("storm_on") and found.has("storm") and not found.has("speed"), "search filters across tabs: %s" % [found])
	panel.set_search("")
	# Wait for the early client, then change a value the way the host panel does.
	await _until(func() -> bool: return Players.all().size() >= 2, 900)
	_match.call(&"_on_settings_changed", "stamina", 2.0)
	print("[TEST] settings flipped")
	_check(await _until(func() -> bool: return _joined.size() >= 3, 1200), "late client joined (%d peers)" % _joined.size())
	await _ticks(240) # let both clients check and leave


## S21b (I18): named presets. Ends with the same values it started with (the clients check those).
func _presets() -> void:
	GameSettings.presets_path = "user://settings_test_presets_%d.cfg" % OS.get_process_id()
	for n: String in GameSettings.BUILTIN_PRESETS:
		var raw: Dictionary = GameSettings.BUILTIN_PRESETS[n]
		var bad := raw.keys().filter(func(k: String) -> bool:
			var d := GameSettings.def(StringName(k))
			return d.is_empty() or GameSettings._coerce(d, raw[k]) == null)
		_check(bad.is_empty(), "built-in preset '%s' only uses known ids and valid values %s" % [n, bad])
	var start := GameSettings.values.duplicate()
	_check(GameSettings.save_preset("Mine"), "save the current settings as 'Mine'")
	_check(not GameSettings.save_preset("Default") and not GameSettings.save_preset("  "), "built-in and empty names refused")
	_check(Array(GameSettings.preset_names()).slice(0, 2) == ["Default", "Testing: no storm"]
		and GameSettings.preset_names().has("Mine"), "names: built-ins first, then yours %s" % [GameSettings.preset_names()])
	GameSettings.apply_preset("Classic (no extras)")
	_check(not GameSettings.enabled(&"juice") and GameSettings.choice(&"world_event") == &"off"
		and GameSettings.enabled(&"dead_overhead") and GameSettings.enabled(&"storm_on"), "Classic turns the extras off")
	_check(not GameSettings.apply_preset("Nope"), "an unknown preset changes nothing")
	_check(not GameSettings.enabled(&"juice"), "...and leaves the values alone")
	_match.call(&"_on_preset_requested", "Mine") # the host panel's LOAD path (broadcasts)
	_check(GameSettings.values == start, "loading 'Mine' restores what was saved %s" % [GameSettings.values])
	var panel = _match.get(&"_settings_panel")
	panel.refresh_presets("Mine")
	var pick: OptionButton = panel.get(&"_preset_pick")
	_check(String(pick.get_item_metadata(pick.selected)) == "Mine" and not (panel.get(&"_preset_delete") as Button).disabled,
		"panel lists 'Mine' and lets you delete it")
	_check(GameSettings.delete_preset("Mine") and not GameSettings.preset_names().has("Mine"), "delete your preset")
	_check(not GameSettings.delete_preset("Default"), "built-ins can't be deleted")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.presets_path))
	await get_tree().process_frame


func _client() -> void:
	var ok := await _until(func() -> bool: return is_equal_approx(GameSettings.factor(&"stamina"), 2.0), 1200)
	_check(ok, "host's panel change reached this client")
	_check(not GameSettings.enabled(&"storm_on"), "host CLI toggle (storm off) reached this client")
	_check(is_equal_approx(GameSettings.factor(&"speed"), 1.5), "host CLI factor reached this client")
	_check(is_equal_approx(GameSettings.factor(&"length"), 3.0), "host CLI preset reached this client")
	var base := (load("res://game/player/tuning_villager.tres") as PlayerTuning).walk_speed
	var me := Players.local_player()
	_check(is_equal_approx(me.tuning.walk_speed, base * 1.5), "speed factor applied to live tuning (%.2f vs %.2f)" % [me.tuning.walk_speed, base])


func _until(cond: Callable, frames: int) -> bool:
	for i in frames:
		if cond.call():
			return true
		await get_tree().process_frame
	return cond.call()


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(ok: bool, label: String) -> void:
	print("[TEST] ", "ok   " if ok else "FAIL ", label)
	if not ok:
		_fails += 1
