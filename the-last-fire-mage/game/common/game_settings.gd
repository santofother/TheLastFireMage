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
	# Firestorm
	{"id": "storm_on", "label": "Firestorm runs", "tab": "Firestorm", "kind": "toggle",
		"help": "Off: no rings, no storm damage, no mage power drain (for testing)."},
	{"id": "circle", "label": "Final circle size", "tab": "Firestorm", "kind": "mult",
		"targets": [["FirestormTuning", "final_ring_fraction"]], "area": true},
	{"id": "storm", "label": "Storm damage", "tab": "Firestorm", "kind": "mult", "targets": [["FirestormTuning", "damage_per_second"]]},
]

## id -> value for every setting that differs from its default. Missing ids mean the default.
static var values: Dictionary = {}
static var _live: Array[Dictionary] = [] # {res, base: {prop: value}}
## Test-only extra definitions (settings_test adds a fake group here). Empty in the game.
static var _test_defs: Array[Dictionary] = []


## Every definition (DEFS plus test-only ones).
static func all_defs() -> Array[Dictionary]:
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
static func register(res: Tuning) -> void:
	var cls := _cls(res)
	var base := {}
	for d in all_defs():
		for t in d.get("targets", []):
			if t[0] == cls and t[1] in res:
				base[t[1]] = res.get(t[1])
	if base.is_empty():
		return
	_prune()
	_live.append({"res": res, "base": base})
	_apply_one(_live[-1])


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
	for d in all_defs():
		if not d.has("targets"):
			continue
		var f := factor(StringName(d["id"]))
		if bool(d.get("area", false)):
			f = f * f
		for t in d["targets"]:
			if t[0] == cls and e["base"].has(t[1]):
				res.set(t[1], type_convert(float(e["base"][t[1]]) * f, typeof(e["base"][t[1]])))


static func _cls(res: Tuning) -> String:
	var s: Script = res.get_script()
	return String(s.get_global_name()) if s else ""


static func _prune() -> void:
	_live = _live.filter(func(e: Dictionary) -> bool: return (e["res"] as Resource).get_reference_count() > 1)
