class_name GameSettings
extends RefCounted
## Host settings (lobby "GAME SETTINGS"): balance multipliers, feature toggles and choices. Owner: head engineer
## (S21 rewrote it for I18; was menu-testing's multipliers).
## Public API:
## - `DEFS`: one entry per setting: `id`, `label`, `tab` (one of `TABS`), `kind` (`mult` · `toggle` · `choice`),
##   optional `default` (mult 1.0, toggle true, choice options[0]), `options` (choice), `group` (see `GROUPS`),
##   `group_options` (choice: which options count as "on" for the group), `help`, and for mults `targets` =
##   [[TuningClassName, property], ...] plus `area` (factor applied to a radius as f^2).
## - `values` (id -> Variant, only ids that differ from their default), `value(id)`, `factor(id)`, `enabled(id)`,
##   `choice(id)`, `set_values(d)` (all peers, from the host), `set_value(id, v)` (server: enforces groups and
##   returns notices), `reset_tab(tab)`, `reset()`, `apply_cli(text)` (`--setting=id=value[,id=value]`),
##   `register(tuning)` (called by Tuning.load_tuning so freshly loaded tuning picks the factors up).
## - Named presets (S21b, I18): `preset_names()`, `preset_values(name)`, `is_builtin_preset(name)`,
##   `save_preset(name)` / `delete_preset(name)` (the host's own `user://` file, `presets_path`), server
##   `apply_preset(name)` (replaces every value). Built-ins in `BUILTIN_PRESETS` can't be saved over or deleted.
##   CLI `--settings-preset=Name` (applied before `--setting=`).
## NET: the server's MatchManager broadcasts `values` to every peer (rpc `_rpc_settings`, also in the late-join
## snapshot); all peers apply locally. Groups are enforced on the server only; clients just display.
## WHY: tuning resources are loaded once per node, so factors are applied in place on every live copy
## (base values are remembered at load time) rather than by reloading systems.

const TABS: PackedStringArray = ["Match", "Mage", "Villagers", "Firestorm", "Dead players", "World", "Modifiers", "Debug"]

## CONTRACT: group rules. `one` = turning a member on turns the others off; `at_least_one` = the last member that
## is on can't be turned off. `label` names the group in the host's notice.
const GROUPS := {
	"sky": {"rule": "one", "label": "sky setting"},
	"dead_view": {"rule": "at_least_one", "label": "dead-player view"},
}

const DEFS: Array[Dictionary] = [
	# Match
	{"id": "length", "label": "Total match length", "tab": "Match", "kind": "mult", "targets": [["MatchTuning", "hunt_time"],
		["FirestormTuning", "start_time"], ["FirestormTuning", "final_hold_time"]]},
	{"id": "headstart", "label": "Hiding head start", "tab": "Match", "kind": "mult",
		"targets": [["MatchTuning", "head_start_time"]]},
	# Mage
	{"id": "mage_dmg", "label": "Mage damage", "tab": "Mage", "kind": "mult", "targets": [["MageCombatTuning", "knife_damage"],
		["MageCombatTuning", "ignite_damage"], ["MageCombatTuning", "wave_damage"], ["MageCombatTuning", "wave_player_damage"]]},
	{"id": "chicken", "label": "Power per chicken", "tab": "Mage", "kind": "mult", "targets": [["PowerTuning", "per_chicken"]]},
	# Villagers
	{"id": "health", "label": "Player health", "tab": "Villagers", "kind": "mult", "targets": [["PlayerTuning", "max_hp"]]},
	{"id": "fall", "label": "Fall damage", "tab": "Villagers", "kind": "mult", "targets": [["PlayerTuning", "fall_damage_scale"]]},
	{"id": "speed", "label": "Movement speed", "tab": "Villagers", "kind": "mult",
		"targets": [["PlayerTuning", "walk_speed"], ["PlayerTuning", "sprint_speed"]]},
	{"id": "stamina", "label": "Stamina", "tab": "Villagers", "kind": "mult", "targets": [["PlayerTuning", "max_stamina"]]},
	# Phase 1 features (S21)
	{"id": "awards", "label": "Awards on the results screen", "tab": "Match", "kind": "toggle",
		"help": "I11: Longest Fall, Chicken Hoarder, Loudest Scream... after each round."},
	{"id": "juice", "label": "Hit feel (juice)", "tab": "Match", "kind": "toggle",
		"help": "I17: damage pulse, knife kick and hit-stop, stunned players go limp."},
	{"id": "death_ragdoll", "label": "Dead bodies go limp (ragdoll)", "tab": "Match", "kind": "toggle",
		"help": "I17: a body tumbles away from the killer instead of playing the death pose."},
	{"id": "champion_crown", "label": "Champion's crown", "tab": "Match", "kind": "toggle",
		"help": "I27: the party leader wears a crown everyone can see."},
	{"id": "mage_power_look", "label": "Mage shows its power", "tab": "Mage", "kind": "toggle",
		"help": "I12: sparks, scorched footprints, rune trail and heat shimmer by power tier."},
	{"id": "last_stand", "label": "Last stand", "tab": "Villagers", "kind": "toggle",
		"help": "I13: the last villager runs faster and the dead hear them everywhere."},
	{"id": "last_stand_speed", "label": "Last stand speed bonus", "tab": "Villagers", "kind": "mult",
		"targets": [["MatchTuning", "last_stand_speed_bonus"]]},
	{"id": "hide_muffle", "label": "Hiding muffles your voice", "tab": "Villagers", "kind": "toggle",
		"help": "I06: crouched under cover, your voice is muffled (still audible)."},
	{"id": "chicken_coop", "label": "Chicken coop + chicken throw", "tab": "Villagers", "kind": "toggle",
		"help": "I03: lock a carried chicken in the coop for points; a thrown chicken stuns the Mage."},
	{"id": "coop_points", "label": "Coop points", "tab": "Villagers", "kind": "mult", "targets": [["ScoringTuning", "coop_points"]]},
	{"id": "last_words", "label": "Last words", "tab": "Dead players", "kind": "toggle",
		"help": "I26: for 3 s after you die, everyone hears you at any distance."},
	{"id": "storm_compass", "label": "Storm compass", "tab": "Firestorm", "kind": "toggle",
		"help": "I30: outside the next ring, an arrow points to safety with the time until the fire reaches you."},
	# Phase 2 features (S21)
	{"id": "modifier", "label": "Round modifier", "tab": "Modifiers", "kind": "choice", "options": ["none", "random",
		"chicken_chaos", "fog_night", "low_gravity", "tiny_mage", "last_villager_wings", "chicken_rebirth"], "group": "sky",
		"group_options": ["fog_night"], "help": "I09: one twist per round, named in the round-start banner."},
	{"id": "friend_launch", "label": "Launch a friend", "tab": "Villagers", "kind": "toggle",
		"help": "I16: carrying a villager, press jump to throw them high (they flop and land safe)."},
	{"id": "launch_height", "label": "Launch height", "tab": "Villagers", "kind": "mult",
		"targets": [["FunkyTuning", "launch_up"], ["FunkyTuning", "cannon_speed"]]},
	{"id": "chicken_hat", "label": "Chicken hat", "tab": "Villagers", "kind": "toggle",
		"help": "I22: Q/RMB with a chicken puts it on your head; from far away the Mage sees a chicken."},
	{"id": "harbor_cannon", "label": "Harbour cannon", "tab": "World", "kind": "toggle",
		"help": "I20: one villager climbs in, another fires them across town. Mages can't use it."},
	{"id": "day_night", "label": "Day turns to night", "tab": "World", "kind": "toggle", "group": "sky",
		"help": "I21: the sun sets over the round and lanterns light up."},
	{"id": "start_time", "label": "Round starts at", "tab": "World", "kind": "choice", "options": ["morning", "dawn", "noon"]},
	{"id": "end_time", "label": "Round ends at", "tab": "World", "kind": "choice", "options": ["night", "dusk", "midnight"]},
	{"id": "water_waves", "label": "Waves and scenery", "tab": "World", "kind": "toggle",
		"help": "I19: moving sea with shore foam, bobbing boats, land and ships beyond the town. Detail follows graphics quality."},
	# Phase 3 features (S21)
	{"id": "whisper_shout", "label": "Whisper and shout", "tab": "Match", "kind": "toggle",
		"help": "I04: hold Alt to whisper (short range), hold T to shout (long range; the Mage sees a ring)."},
	{"id": "late_join", "label": "Join during a round", "tab": "Match", "kind": "toggle",
		"help": "I29: join any time and watch until the next round; a returning player keeps their party points."},
	{"id": "ember_ears", "label": "Ember Ears (key 1)", "tab": "Mage", "kind": "toggle",
		"help": "I05: for a few seconds the Mage hears every villager from much further away."},
	{"id": "creepy_broadcast", "label": "Creepy broadcast (key 5)", "tab": "Mage", "kind": "toggle",
		"help": "I25: once per round the Mage's voice reaches everyone for up to 10 s."},
	{"id": "mage_disguise", "label": "Disguise (key 2)", "tab": "Mage", "kind": "toggle",
		"help": "I23: the Mage looks like a (tall) villager for 8 s; attacking ends it."},
	{"id": "fire_rune", "label": "Fire-trap rune (key 3, tier 2)", "tab": "Mage", "kind": "toggle",
		"help": "I14: up to 2 glowing runes on the ground; a villager stepping on one is slowed and burned."},
	{"id": "flare", "label": "Flare (key 4, tier 3)", "tab": "Mage", "kind": "toggle",
		"help": "I15: villagers within 8 m of the burst glow through walls for 3 s on the Mage's screen."},
	{"id": "ember_mark", "label": "Ember mark (tier 3, passive)", "tab": "Mage", "kind": "toggle",
		"help": "I24: a villager the Mage hits trails embers for 10 s."},
	{"id": "dead_seagull", "label": "Dead players can be seagulls", "tab": "Dead players", "kind": "toggle",
		"group": "dead_view", "help": "I07: fly, squawk, steal chickens and poop on the Mage (blur + short stun)."},
	{"id": "dead_overhead", "label": "Dead players can watch from overhead", "tab": "Dead players", "kind": "toggle",
		"group": "dead_view", "help": "The glass layer above the town. H switches between the two."},
	{"id": "seagull_poop_cooldown", "label": "Seagull poop cooldown", "tab": "Dead players", "kind": "mult",
		"targets": [["SpectatorTuning", "poop_cooldown"]]},
	# Phase 5 features (S21)
	{"id": "escape_boat", "label": "Escape boat", "tab": "Villagers", "kind": "toggle",
		"help": "I01: carry boat parts to any mooring; the boat comes for whoever is aboard. Escapers score full survival + 100."},
	{"id": "boat_call_stage", "label": "Boat comes at storm ring", "tab": "Villagers", "kind": "choice",
		"options": ["final", "2", "3"], "help": "The earliest ring the boat can be called at (once every part is in)."},
	{"id": "boat_parts", "label": "Boat parts needed", "tab": "Villagers", "kind": "choice",
		"options": ["3", "4", "5", "6", "7"], "default": "5"},
	{"id": "bucket_brigade", "label": "Bucket brigade", "tab": "Firestorm", "kind": "toggle",
		"help": "I02: fill a bucket at the sea, a mooring or a well, throw it at the storm edge: the fire waits 5 s (max 15 s per ring)."},
	{"id": "bucket_tub", "label": "Big tubs at the wells", "tab": "Firestorm", "kind": "toggle",
		"help": "I02: a full tub is slow for one villager but fast for two walking together, and holds the fire twice as long."},
	{"id": "bucket_delay", "label": "Seconds per bucket", "tab": "Firestorm", "kind": "mult",
		"targets": [["ObjectiveTuning", "bucket_delay"]]},
	# Phase 6 features (S21)
	{"id": "world_event", "label": "World event at 3:00", "tab": "World", "kind": "choice",
		"options": ["random", "off", "high_tide", "fog_bank", "festival_firework"],
		"help": "I10: one per round with a 10 s warning: the tide floods the low streets, a fog bank, or fireworks that show every villager."},
	{"id": "lobby_games", "label": "Lobby games", "tab": "Match", "kind": "toggle",
		"help": "I28: trampoline height records and a fish-slap ring on the docks while you wait."},
	{"id": "parkour_routes", "label": "Rooftop planks", "tab": "World", "kind": "toggle",
		"help": "Parkour v2: a ledge catch when you fall just short of a ledge, plus extra rooftop planks and crate stairs where they don't block the town's own routes."},
	# Firestorm
	{"id": "storm_on", "label": "Firestorm runs", "tab": "Firestorm", "kind": "toggle",
		"help": "Off: no rings, no storm damage, no mage power drain (for testing)."},
	{"id": "circle", "label": "Final circle size", "tab": "Firestorm", "kind": "mult",
		"targets": [["FirestormTuning", "final_ring_fraction"]], "area": true},
	{"id": "storm", "label": "Storm damage", "tab": "Firestorm", "kind": "mult", "targets": [["FirestormTuning", "damage_per_second"]]},
]

## Read-only presets offered to every host (name -> {id: value}; missing ids = default). "Classic" turns every
## S21 extra off so a round plays like before the backlog (dead players keep the overhead view).
const BUILTIN_PRESETS := {
	"Default": {},
	"Testing: no storm": {"storm_on": false, "length": 3.0},
	"Classic (no extras)": {"awards": false, "juice": false, "death_ragdoll": false, "champion_crown": false, "mage_power_look": false,
		"last_stand": false, "hide_muffle": false, "chicken_coop": false, "last_words": false, "storm_compass": false,
		"friend_launch": false, "chicken_hat": false, "harbor_cannon": false, "water_waves": false,
		"whisper_shout": false, "ember_ears": false, "creepy_broadcast": false, "mage_disguise": false,
		"fire_rune": false, "flare": false, "ember_mark": false, "dead_seagull": false, "escape_boat": false,
		"bucket_brigade": false, "world_event": "off", "lobby_games": false, "parkour_routes": false,
		"day_night": false, "late_join": false},
	"Chaos night": {"modifier": "chicken_chaos", "start_time": "dawn", "end_time": "midnight",
		"world_event": "festival_firework", "launch_height": 1.5, "chicken": 1.5, "fall": 0.5},
}

## Where the host's own presets live (ConfigFile: one section per preset, keys = setting ids). Tests point it
## elsewhere so they never touch the player's file.
static var presets_path := "user://settings_presets.cfg"

## id -> value for every setting that differs from its default. Missing ids mean the default.
static var values: Dictionary = {}
static var _live: Array[Dictionary] = [] # {res, base: {prop: value}, section}
## Round-modifier multipliers {"section.prop": mult}, set with `set_overlay()`. All peers.
static var overlay: Dictionary = {}
## Test-only extra definitions (settings_test adds a fake group here). Empty in the game.
static var _test_defs: Array[Dictionary] = []
static var _test_only := false # tests: hide the real DEFS (group rules against test-only members)


## Every definition (DEFS plus test-only ones).
static func all_defs() -> Array[Dictionary]:
	if _test_only:
		return _test_defs
	if _test_defs.is_empty():
		return DEFS
	var out: Array[Dictionary] = DEFS.duplicate()
	out.append_array(_test_defs)
	return out


## The definition for `id`, or {} when unknown.
static func def(id: StringName) -> Dictionary:
	var key := String(id)
	for d in all_defs():
		if d["id"] == key:
			return d
	return {}


## Default value of a definition.
static func default_of(d: Dictionary) -> Variant:
	if d.has("default"):
		return d["default"]
	match String(d.get("kind", "mult")):
		"toggle":
			return true
		"choice":
			return String(d["options"][0])
	return 1.0


## Current value (default when untouched or unknown).
static func value(id: StringName) -> Variant:
	var key := String(id)
	if values.has(key):
		return values[key]
	var d := def(id)
	return default_of(d) if not d.is_empty() else null


## Factor for a mult setting (1.0 when untouched).
static func factor(id: StringName) -> float:
	var v: Variant = value(id)
	return float(v) if v is float or v is int else 1.0


## True when a toggle is on (unknown ids count as on, so a missing def never hides a feature).
static func enabled(id: StringName) -> bool:
	var v: Variant = value(id)
	return bool(v) if v is bool else true


## Selected option of a choice setting ("" when unknown).
static func choice(id: StringName) -> StringName:
	var v: Variant = value(id)
	return StringName(String(v)) if v != null else &""


## Registers a freshly loaded tuning copy and applies the current factors to it.
static func register(res: Tuning, section := "") -> void:
	var cls := _cls(res)
	var base := {}
	for d in all_defs():
		for t in d.get("targets", []):
			if t[0] == cls and t[1] in res:
				base[t[1]] = res.get(t[1])
	_prune()
	# WHY: every copy is kept (even with no settings targets) so a round modifier's overlay can reach it.
	_live.append({"res": res, "base": base, "section": section})
	_apply_one(_live[-1])


## Round-modifier multipliers on top of the host settings: {"section.prop": mult} (e.g. {"chicken.count": 5.0}).
## Replaces the previous overlay and re-applies every live tuning; `{}` undoes it. All peers (I09).
static func set_overlay(d: Dictionary) -> void:
	overlay = d.duplicate()
	_reapply()


## Replaces every value (e.g. from the host) and re-applies the factors to every live tuning. All peers.
static func set_values(d: Dictionary) -> void:
	values = {}
	for key in d:
		var dd := def(StringName(String(key)))
		if dd.is_empty():
			continue
		var v: Variant = _coerce(dd, d[key])
		if v != null and v != default_of(dd):
			values[String(key)] = v
	_reapply()
	print("[Game] settings ", values)


## NET: server. Sets one value and enforces its group. Returns the host notices ("X turned off: ...").
static func set_value(id: StringName, v: Variant) -> PackedStringArray:
	var notices := PackedStringArray()
	var d := def(id)
	if d.is_empty():
		return notices
	var coerced: Variant = _coerce(d, v)
	if coerced == null:
		return notices
	var group := String(d.get("group", ""))
	var rule := String(GROUPS.get(group, {}).get("rule", ""))
	var glabel := String(GROUPS.get(group, {}).get("label", "setting"))
	if rule == "at_least_one" and not _is_on(d, coerced) and _is_on(d, value(id)):
		var others_on := false
		for o in all_defs():
			if o["id"] != d["id"] and String(o.get("group", "")) == group and _is_on(o, value(StringName(o["id"]))):
				others_on = true
		if not others_on:
			notices.append("%s kept on: you need at least one %s" % [d["label"], glabel])
			return notices
	_store(d, coerced)
	if rule == "one" and _is_on(d, coerced):
		for o in all_defs():
			if o["id"] == d["id"] or String(o.get("group", "")) != group:
				continue
			if _is_on(o, value(StringName(o["id"]))):
				_store(o, _off_value(o))
				notices.append("%s turned off: only one %s at a time" % [o["label"], glabel])
	_reapply()
	return notices


## NET: server. Back to defaults for one tab.
static func reset_tab(tab: String) -> void:
	for d in all_defs():
		if d["tab"] == tab:
			values.erase(String(d["id"]))
	_reapply()


## Back to defaults everywhere.
static func reset() -> void:
	set_values({})


## Applies `id=value[,id=value]` (CLI `--setting=`). Values: a number for mults (1.5 or 150%), on/off/true/false
## for toggles, an option name for choices. Returns the notices from group rules. Unknown ids are logged.
static func apply_cli(text: String) -> PackedStringArray:
	var notices := PackedStringArray()
	for pair in text.split(",", false):
		var kv := pair.split("=", true, 1)
		if kv.size() != 2 or def(StringName(kv[0].strip_edges())).is_empty():
			print("[Game] unknown setting '", pair, "'")
			continue
		notices.append_array(set_value(StringName(kv[0].strip_edges()), kv[1].strip_edges()))
	if not text.is_empty():
		print("[Game] settings from CLI ", values)
	return notices


## Every preset name: built-ins first (in `BUILTIN_PRESETS` order), then the host's own, sorted.
static func preset_names() -> PackedStringArray:
	var out := PackedStringArray(BUILTIN_PRESETS.keys())
	var own := Array(_preset_file().get_sections())
	own.sort()
	for n: String in own:
		if not out.has(n):
			out.append(n)
	return out


## True for the read-only presets shipped with the game.
static func is_builtin_preset(preset: String) -> bool:
	return BUILTIN_PRESETS.has(preset)


## A preset's non-default values ({} when unknown). Ids the game no longer knows are dropped.
static func preset_values(preset: String) -> Dictionary:
	var raw := {}
	if BUILTIN_PRESETS.has(preset):
		raw = BUILTIN_PRESETS[preset]
	else:
		var cf := _preset_file()
		if cf.has_section(preset):
			for key in cf.get_section_keys(preset):
				raw[key] = cf.get_value(preset, key)
	var out := {}
	for key in raw:
		var d := def(StringName(String(key)))
		if d.is_empty():
			continue
		var v: Variant = _coerce(d, raw[key])
		if v != null and v != default_of(d):
			out[String(key)] = v
	return out


## Saves `vals` (default: the current values) as the host's own preset. Refuses empty names and built-in names.
## Saving an existing name replaces it. Returns true when written.
static func save_preset(preset: String, vals: Dictionary = values) -> bool:
	preset = preset.strip_edges()
	if preset.is_empty() or is_builtin_preset(preset):
		return false
	var cf := _preset_file()
	if cf.has_section(preset):
		cf.erase_section(preset)
	cf.set_value(preset, "_saved", true) # WHY: an all-default preset would otherwise leave no section behind
	for key in vals:
		cf.set_value(preset, String(key), vals[key])
	var ok := cf.save(presets_path) == OK
	print("[Game] preset saved '%s' %s" % [preset, "ok" if ok else "FAILED"])
	return ok


## Deletes one of the host's own presets. Built-ins can't be deleted. Returns true when it existed.
static func delete_preset(preset: String) -> bool:
	if is_builtin_preset(preset):
		return false
	var cf := _preset_file()
	if not cf.has_section(preset):
		return false
	cf.erase_section(preset)
	return cf.save(presets_path) == OK


## NET: server. Replaces every value with the preset's. Returns false when the preset is unknown.
static func apply_preset(preset: String) -> bool:
	if not preset_names().has(preset):
		print("[Game] unknown preset '", preset, "'")
		return false
	set_values(preset_values(preset))
	print("[Game] preset applied '", preset, "'")
	return true


static func _preset_file() -> ConfigFile:
	var cf := ConfigFile.new()
	if FileAccess.file_exists(presets_path):
		cf.load(presets_path)
	return cf


static func _store(d: Dictionary, v: Variant) -> void:
	var key := String(d["id"])
	if v == default_of(d):
		values.erase(key)
	else:
		values[key] = v


static func _is_on(d: Dictionary, v: Variant) -> bool:
	match String(d.get("kind", "mult")):
		"toggle":
			return bool(v)
		"choice":
			var opts: Array = d.get("group_options", [])
			return String(v) in opts if not opts.is_empty() else String(v) != String(default_of(d))
	return false


static func _off_value(d: Dictionary) -> Variant:
	if String(d.get("kind", "")) == "toggle":
		return false
	var dv: Variant = default_of(d)
	return dv if not _is_on(d, dv) else String(d["options"][0])


## Converts text/bool/number into the def's type, or null when it doesn't fit.
static func _coerce(d: Dictionary, v: Variant) -> Variant:
	match String(d.get("kind", "mult")):
		"toggle":
			if v is bool:
				return v
			var s := String(str(v)).to_lower()
			if s in ["on", "true", "1", "yes"]:
				return true
			if s in ["off", "false", "0", "no"]:
				return false
			return null
		"choice":
			var s := String(str(v))
			return s if s in Array(d["options"]).map(func(o: Variant) -> String: return String(o)) else null
	if v is float or v is int:
		return float(v)
	var t := String(str(v)).strip_edges()
	if t.ends_with("%") and t.trim_suffix("%").is_valid_float():
		return t.trim_suffix("%").to_float() / 100.0
	return t.to_float() if t.is_valid_float() else null


static func _reapply() -> void:
	_prune()
	for e in _live:
		_apply_one(e)


static func _apply_one(e: Dictionary) -> void:
	var res: Tuning = e["res"]
	var cls := _cls(res)
	var section := String(e.get("section", ""))
	var base: Dictionary = e["base"]
	var mult := {}
	for key: String in overlay:
		var parts := key.split(".", true, 1)
		if parts.size() == 2 and parts[0] == section and parts[1] in res:
			if not base.has(parts[1]):
				base[parts[1]] = res.get(parts[1]) # first time a modifier touches it: remember the base
			mult[parts[1]] = float(overlay[key])
	for d in all_defs():
		if not d.has("targets"):
			continue
		var f := factor(StringName(d["id"]))
		if bool(d.get("area", false)):
			f = f * f
		for t in d["targets"]:
			if t[0] == cls and base.has(t[1]):
				mult[t[1]] = float(mult.get(t[1], 1.0)) * f
	for prop: String in base:
		var v: Variant = base[prop]
		if typeof(v) == TYPE_BOOL:
			continue
		res.set(prop, type_convert(float(v) * float(mult.get(prop, 1.0)), typeof(v)))


static func _cls(res: Tuning) -> String:
	var s: Script = res.get_script()
	return String(s.get_global_name()) if s else ""


static func _prune() -> void:
	_live = _live.filter(func(e: Dictionary) -> bool: return (e["res"] as Resource).get_reference_count() > 1)
