class_name RoundModifier
extends Resource
## I09 (S21): one round modifier. Owner: S21. `ModifierManager.ALL` holds the starter set.
## `tuning` = "section.property" -> multiplier, applied to every live tuning copy through
## `GameSettings.set_overlay()` at ROLE_REVEAL and removed at LOBBY (same section names as `--tune=`).
## Effects that aren't numbers (fog, tiny mage look, wings) are keyed by `id` in ModifierManager / WorldManager.

@export var id: StringName
@export var label := ""
@export var blurb := ""
@export var tuning: Dictionary = {}


static func make(p_id: StringName, p_label: String, p_blurb: String, p_tuning: Dictionary = {}) -> RoundModifier:
	var m := RoundModifier.new()
	m.id = p_id
	m.label = p_label
	m.blurb = p_blurb
	m.tuning = p_tuning
	return m
