class_name Awards
extends RefCounted
## I11 awards (S21): per-round tallies and the pick of up to `MAX_SHOWN` awards for the results screen.
## Owner: S21. Used by ScoringManager (server tallies; the picked list is broadcast with `_rpc_awards`).
## Public API: `reset_round()`, `reset_party()`, `on_fall(id, dmg)`, `on_chicken(id)`, `on_slapped(id)`,
## `on_scream(id, peak)`, `on_villager_death(id, by_mage)`, `pick(names, survivor_hp) -> Array` of
## {title, name, detail}. NET: server only (the scream peaks are each client's own report, trusted: just for fun).

const MAX_SHOWN := 4 # TUNE
const CLOSE_ESCAPE_HP := 10.0 # TUNE: "Closest Escape" = survived with less than this

var falls := {} ## peer -> biggest fall damage this round
var chickens := {} ## peer -> chicken pickups this round
var slapped := {} ## peer -> times slapped this round
var screams := {} ## peer -> loudest mic peak this round (0..1)
var first_counts := {} ## peer -> rounds this party they were the Mage's first victim
var _first_this_round := 0


func reset_round() -> void:
	falls.clear()
	chickens.clear()
	slapped.clear()
	screams.clear()
	_first_this_round = 0


func reset_party() -> void:
	reset_round()
	first_counts.clear()


func on_fall(id: int, damage: float) -> void:
	falls[id] = maxf(float(falls.get(id, 0.0)), damage)


func on_chicken(id: int) -> void:
	chickens[id] = int(chickens.get(id, 0)) + 1


func on_slapped(id: int) -> void:
	slapped[id] = int(slapped.get(id, 0)) + 1


func on_scream(id: int, peak: float) -> void:
	screams[id] = clampf(peak, 0.0, 1.0)


func on_villager_death(id: int, by_mage: bool) -> void:
	if by_mage and _first_this_round == 0:
		_first_this_round = id
		first_counts[id] = int(first_counts.get(id, 0)) + 1


## Up to MAX_SHOWN awards that have a winner. `names` = peer -> display name; `survivor_hp` = villager alive at
## the end -> hp.
func pick(names: Dictionary, survivor_hp: Dictionary) -> Array:
	var out: Array = []
	var victim := _first_this_round
	if victim != 0:
		out.append(_award("Mage's Favourite Victim", names, victim,
			"first to fall" + ("" if int(first_counts.get(victim, 1)) < 2 else " (%d times)" % first_counts[victim])))
	var best := _top(falls, 1.0)
	if best != 0:
		out.append(_award("Longest Fall", names, best, "%d HP of fall damage" % roundi(falls[best])))
	best = _top(chickens, 1.0)
	if best != 0:
		out.append(_award("Chicken Hoarder", names, best, "%d chickens grabbed" % chickens[best]))
	best = _top(slapped, 1.0)
	if best != 0:
		out.append(_award("Most Slapped", names, best, "slapped %d times" % slapped[best]))
	best = _top(screams, 0.15)
	if best != 0:
		out.append(_award("Loudest Scream", names, best, "peak %d%%" % roundi(float(screams[best]) * 100.0)))
	var close := 0
	var close_hp := CLOSE_ESCAPE_HP
	for id in survivor_hp:
		if float(survivor_hp[id]) < close_hp:
			close_hp = float(survivor_hp[id])
			close = id
	if close != 0:
		out.append(_award("Closest Escape", names, close, "survived on %d HP" % maxi(1, ceili(close_hp))))
	return out.slice(0, MAX_SHOWN)


func _top(d: Dictionary, minimum: float) -> int:
	var best := 0
	var value := minimum - 0.0001
	for id in d:
		if float(d[id]) > value:
			value = float(d[id])
			best = id
	return best


func _award(title: String, names: Dictionary, id: int, detail: String) -> Dictionary:
	return {"title": title, "name": String(names.get(id, "Player %d" % id)), "detail": detail, "peer_id": id}
