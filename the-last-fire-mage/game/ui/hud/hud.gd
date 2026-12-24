## In-round presentation. Owner: S08. Public API: GameEvents.system(&"hud"), `round_end` (S17 RoundEndPanel),
## `results` / `scoreboard` (S22 ScoreSheet cards: round results and hold-Tab scoreboard), `showing_results()`.
## Reads events and replicated state; never changes gameplay. NET: local on every peer.
class_name Hud
extends CanvasLayer

const INK := Color("ecede8")
const EMBER := Color("ffb766")
var _root: Control
var _labels: Dictionary = {}
var _blind: ColorRect
var _health_meter: ProgressBar
var _stamina: VBoxContainer
var _stamina_meter: ProgressBar
var _meter: ProgressBar
var _marks: Control
var _threshold: ColorRect
var _status_bar: ProgressBar
var _status_fill: StyleBoxFlat
var _phase := Enums.Phase.LOBBY
var _role := Enums.Role.NONE
var _remaining := 0.0
var _roles: Dictionary = {}
var _scores: Dictionary = {}
var _dead: Dictionary = {}
var _kills: Dictionary = {}
var _feed: Array[Dictionary] = []
var _carry: StringName = &""
var _power := 0.0
var _tier := 0
var _multiplier := 1.0
var _required := 0.0
var _warning_left := 0.0
var _warning_stage := 0
var _next_left := 0.0 ## seconds until the next shrink begins (0 = none scheduled)
var _flash_clock := 0.0 ## storm status is shown for STORM_FLASH_ON s every STORM_FLASH_EVERY s, from this clock
const STORM_FLASH_EVERY := 30.0 ## TUNE: s between storm status flashes
const STORM_FLASH_ON := 3.0 ## TUNE: s each flash stays on screen
const ROLE_BANNER_TIME := 5.0 ## TUNE: s the small "you are ..." banner shows when a round starts (S17: no reveal screen)
var _banner_left := 0.0
var _result := "" # plain-text results (tests read results.text); "" = no results card
var _winner := 0
var _reason := ""
var _party: Array = [] # final standings while the party results card is up
var _round_base: Dictionary = {} # S22: peer_id -> total at the start of this round, for the ROUND column
var _round_base_ok := false
## S22: results card (round results, or party standings) and the hold-Tab scoreboard. RoundEndPanel puts its
## countdown and buttons in `results.footer`.
var results: ScoreSheet
var scoreboard: ScoreSheet
## S17: results countdown + NEXT ROUND / END GAME / PLAY AGAIN / LEAVE buttons (also shown on the docks).
var round_end: RoundEndPanel
var _local: Node
var _poll := 0.0
var _marks_layout: Array = [] # S25: what the power meter's marks were last built from
var _warning_size := 0

func _enter_tree() -> void:
	GameEvents.register_system(&"hud", self)

## S21: I30 storm compass and I17 juice (local overlays under the round HUD).
var compass: StormCompass
var juice: Juice
## S21: I04 whisper/shout indicator + Mage shout rings + I25 broadcast banner; I07 seagull poop splat.
var voice_reach: VoiceReach
var splat_fx: Splat
var _last_stand_seen := 0


func _ready() -> void:
	_build()
	compass = StormCompass.new()
	compass.name = "StormCompass"
	_root.add_child(compass)
	juice = Juice.new()
	juice.name = "Juice"
	_root.add_child(juice)
	voice_reach = VoiceReach.new()
	voice_reach.name = "VoiceReach"
	_root.add_child(voice_reach)
	splat_fx = Splat.new()
	splat_fx.name = "Splat"
	_root.add_child(splat_fx)
	# S22: the cards draw over the overlays above; who is talking stays readable on top.
	_root.move_child(scoreboard, -1)
	_root.move_child(results, -1)
	_root.move_child(_labels.Speaking, -1)
	GameEvents.phase_changed.connect(_on_phase)
	GameEvents.role_assigned.connect(_on_role)
	GameEvents.local_player_ready.connect(_on_local)
	GameEvents.carry_changed.connect(_on_carry)
	GameEvents.interact_prompt_changed.connect(_on_prompt)
	GameEvents.power_changed.connect(_on_power)
	GameEvents.firestorm_warning.connect(_on_warning)
	GameEvents.firestorm_stage.connect(_on_storm)
	GameEvents.player_died.connect(_on_death)
	GameEvents.player_revived.connect(_on_revive)
	GameEvents.score_changed.connect(_on_score)
	GameEvents.round_ended.connect(_on_result)
	GameEvents.party_ended.connect(_on_party)
	NetworkManager.session_ended.connect(_on_session_end)
	_local = Players.local_player()
	var match_system := GameEvents.system(&"match")
	if match_system:
		for id in match_system.roles:
			_on_role(id, match_system.roles[id])
		_on_phase(match_system.phase, match_system.time_left)
	_refresh()

func _build() -> void:
	_root = Control.new()
	_root.name = "RoundHUD"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_blind = ColorRect.new()
	_blind.color = Color("080b11")
	_blind.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blind.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_blind)
	_label("Phase", Rect2(.34, .035, .32, .08), 28, HORIZONTAL_ALIGNMENT_CENTER)
	_label("Role", Rect2(.035, .05, .27, .09), 26)
	_label("Objective", Rect2(.035, .145, .34, .05), 18) # S21 I01: boat parts / boat call
	_label("Reveal", Rect2(.25, .19, .5, .06), 24, HORIZONTAL_ALIGNMENT_CENTER) # S17: small role banner, not a screen
	_label("Blind", Rect2(.2, .5, .6, .16), 24, HORIZONTAL_ALIGNMENT_CENTER)
	_label("Warning", Rect2(.3, .12, .4, .06), 18, HORIZONTAL_ALIGNMENT_CENTER)
	_label("Feed", Rect2(.71, .05, .26, .23), 18, HORIZONTAL_ALIGNMENT_RIGHT)
	_label("Speaking", Rect2(.035, .25, .25, .24), 18)
	_label("Health", Rect2(.035, .63, .25, .05), 20)
	_health_meter = ProgressBar.new()
	_health_meter.name = "HealthMeter"
	_health_meter.show_percentage = false
	_health_meter.anchor_left = .035
	_health_meter.anchor_right = .285
	_health_meter.anchor_top = .69
	_health_meter.anchor_bottom = .715
	_health_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_health_meter)
	_label("Extras", Rect2(.035, .72, .7, .04), 16) # S21: Mage extras (keys 1-5) and the passive ember mark
	_label("Power", Rect2(.035, .76, .42, .055), 20)
	_meter = ProgressBar.new()
	_meter.name = "PowerMeter"
	_meter.show_percentage = false
	_meter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_meter.anchor_left = .035
	_meter.anchor_right = .455
	_meter.anchor_top = .825
	_meter.anchor_bottom = .85
	_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_meter)
	_marks = Control.new()
	_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter.add_child(_marks)
	_threshold = ColorRect.new()
	_threshold.color = Color("ff5a54")
	_threshold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.add_child(_threshold)
	_label("Carry", Rect2(.035, .82, .4, .08), 24)
	_label("Cooldowns", Rect2(.035, .87, .85, .045), 18)
	_label("Prompt", Rect2(.3, .68, .4, .07), 24, HORIZONTAL_ALIGNMENT_CENTER)
	_label("Hint", Rect2(.7, .91, .27, .05), 16, HORIZONTAL_ALIGNMENT_RIGHT)
	_labels.Hint.text = "Hold Tab · scoreboard     V · speak"
	# S22: table cards instead of the old centred text blocks (they overlapped the HUD and the buttons).
	scoreboard = ScoreSheet.new(720.0, 0.3)
	scoreboard.name = "Scoreboard"
	scoreboard.visible = false
	_root.add_child(scoreboard)
	results = ScoreSheet.new(780.0, 0.55)
	results.name = "Results"
	results.visible = false
	_root.add_child(results)
	_root.resized.connect(_layout_meter)
	_build_stamina()
	_build_status()
	round_end = RoundEndPanel.new()
	add_child(round_end)

# Centre-screen state line + bar: revive progress (reviver), bleed-out clock (downed), stun.
func _build_status() -> void:
	_label("Status", Rect2(.3, .55, .4, .06), 24, HORIZONTAL_ALIGNMENT_CENTER)
	_status_bar = ProgressBar.new()
	_status_bar.name = "StatusBar"
	_status_bar.show_percentage = false
	_status_bar.step = 0.0
	_status_bar.max_value = 1.0
	_status_bar.anchor_left = .38
	_status_bar.anchor_right = .62
	_status_bar.anchor_top = .615
	_status_bar.anchor_bottom = .635
	_status_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track := StyleBoxFlat.new()
	track.bg_color = Color("17251feb")
	track.set_corner_radius_all(3)
	_status_fill = StyleBoxFlat.new()
	_status_fill.set_corner_radius_all(3)
	_status_bar.add_theme_stylebox_override("background", track)
	_status_bar.add_theme_stylebox_override("fill", _status_fill)
	_root.add_child(_status_bar)

func _refresh_status() -> void:
	var player := _local as Player if is_instance_valid(_local) else null
	var text := ""
	var fraction := -1.0
	if player != null and player.is_alive and player.tuning != null:
		var interactor := player.get_ability(&"Interactor")
		var hold := float(interactor.call("hold_progress")) if interactor and interactor.has_method("hold_progress") else 0.0
		if player.health.is_downed:
			text = "DOWNED · BEING REVIVED" if player.being_revived \
				else "DOWNED · BLEEDING OUT IN %d s" % ceili(player.bleed_out_left)
			fraction = player.bleed_out_left / maxf(player.tuning.bleed_out_time, 0.01)
			_status_fill.bg_color = Color("ff5a54")
		elif hold > 0.0:
			text = "REVIVING…"
			fraction = hold
			_status_fill.bg_color = Color("9ee391")
		elif player.stun_time_left() > 0.0:
			text = "STUNNED"
	_labels.Status.text = text
	_labels.Status.visible = text != "" and not _card_up()
	_status_bar.visible = fraction >= 0.0 and not _card_up()
	_status_bar.value = clampf(fraction, 0.0, 1.0)

func _build_stamina() -> void:
	# Separate from the round panel so the same meter is visible in Explore Town.
	_stamina = VBoxContainer.new()
	_stamina.name = "Stamina"
	_stamina.anchor_left = 1.0
	_stamina.anchor_right = 1.0
	_stamina.anchor_top = 1.0
	_stamina.anchor_bottom = 1.0
	_stamina.offset_left = -242
	_stamina.offset_right = -26
	_stamina.offset_top = -106
	_stamina.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Label.new()
	label.text = "STAMINA"
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", INK)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamina.add_child(label)
	_stamina_meter = ProgressBar.new()
	_stamina_meter.name = "Meter"
	_stamina_meter.show_percentage = false
	_stamina_meter.step = 0.0
	_stamina_meter.custom_minimum_size.y = 10
	_stamina_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track := StyleBoxFlat.new()
	track.bg_color = Color("17251feb")
	track.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("9ee391")
	fill.set_corner_radius_all(3)
	_stamina_meter.add_theme_stylebox_override("background", track)
	_stamina_meter.add_theme_stylebox_override("fill", fill)
	_stamina.add_child(_stamina_meter)
	add_child(_stamina)

func _refresh_stamina() -> void:
	var player := _local as Player if is_instance_valid(_local) else null
	var exploring := _phase == Enums.Phase.LOBBY and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var in_round := _phase in [Enums.Phase.HEAD_START, Enums.Phase.HUNT] and not _blind.visible
	_stamina.visible = player != null and player.is_alive and not player.health.is_downed and (exploring or in_round)
	if _stamina.visible:
		_stamina_meter.max_value = player.tuning.max_stamina
		_stamina_meter.value = player.stamina

func _label(key: String, rect: Rect2, size: int, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, panel: bool = false) -> void:
	var label := Label.new()
	label.name = key
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.anchor_left = rect.position.x
	label.anchor_top = rect.position.y
	label.anchor_right = rect.end.x
	label.anchor_bottom = rect.end.y
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", EMBER if key in ["Role", "Warning", "Power"] else INK)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	if panel:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("101923f5")
		style.content_margin_left = 24
		style.content_margin_right = 24
		style.border_color = EMBER
		style.set_border_width_all(2)
		label.add_theme_stylebox_override("normal", style)
	_root.add_child(label)
	_labels[key] = label

func _process(delta: float) -> void:
	_remaining = maxf(0, _remaining - delta)
	_warning_left = maxf(0, _warning_left - delta)
	_banner_left = maxf(0, _banner_left - delta)
	_next_left = maxf(0, _next_left - delta)
	_flash_clock += delta
	for entry in _feed:
		entry.left -= delta
	while not _feed.is_empty() and _feed[0].left <= 0:
		_feed.pop_front()
	var match_system := GameEvents.system(&"match")
	if match_system:
		_remaining = match_system.time_left
	_poll -= delta
	if _poll <= 0:
		_poll = .1
		_refresh()
		var objectives := GameEvents.system(&"objectives") as ObjectiveManager
		_labels.Objective.text = objectives.status_text(_local) if objectives and is_instance_valid(_local) else ""
	var board := _root.visible and Input.is_action_pressed("scoreboard")
	if board != scoreboard.visible:
		scoreboard.visible = board
		_refresh() # S22: the HUD steps aside for the scoreboard card too
	results.visible = not _result.is_empty() and not scoreboard.visible
	_refresh_stamina()
	_refresh_status()

func _local_id() -> int:
	if is_instance_valid(_local):
		return int(_local.get("peer_id"))
	# WHY: a session-end power reset can arrive after the local player and peer are removed.
	return multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 0

func _name_for(id: int) -> String:
	if id == 0:
		return "Firestorm / environment"
	if NetworkManager.player_names.has(id):
		return str(NetworkManager.player_names[id])
	var p := Players.get_player(id) # S22: bots are not in player_names ("Player 1000000" on the results)
	return String(p.get(&"display_name")) if p else "Player %d" % id

func _on_local(player: Node) -> void:
	_local = player
	_role = int(player.get("role"))
	_refresh()

func _on_role(id: int, role: int) -> void:
	_roles[id] = role
	if id == _local_id():
		_role = role
	_refresh()

func _on_phase(phase: int, duration: float) -> void:
	_phase = phase
	_remaining = duration
	if phase == Enums.Phase.HEAD_START:
		_banner_left = ROLE_BANNER_TIME
		_round_base = _scores.duplicate()
		_round_base_ok = true
	elif phase != Enums.Phase.HUNT:
		_banner_left = 0.0
	if phase == Enums.Phase.LOBBY or phase == Enums.Phase.ROLE_REVEAL:
		_dead.clear()
		_kills.clear()
		_feed.clear()
		_carry = &""
		_power = 0
		_tier = 0
		_multiplier = 1
		_required = 0
		_warning_left = 0
		_next_left = 0
		_warning_stage = 0
		_result = ""
		_party.clear()
		_labels.Prompt.text = ""
		if phase == Enums.Phase.LOBBY:
			_round_base_ok = false
			_roles.clear()
			_role = Enums.Role.NONE
	_refresh()

func _on_carry(id: int, kind: StringName) -> void:
	if id == _local_id():
		_carry = kind
		_refresh()

func _on_prompt(text: String) -> void:
	_labels.Prompt.text = text

func _on_power(id: int, power: float, tier: int, multiplier: float) -> void:
	if id == _local_id():
		_power = power
		_tier = tier
		_multiplier = multiplier
		_refresh()

func _on_warning(stage: int, seconds: float) -> void:
	_flash_clock = 0.0
	_warning_stage = stage
	_warning_left = seconds
	_refresh()

func _on_storm(stage: int, _center: Vector3, _radius: float, required: float, seconds: float) -> void:
	_required = required
	_next_left = seconds
	_flash_clock = 0.0
	_warning_stage = stage
	_warning_left = 0
	_refresh()

func _on_death(id: int, killer: int, cause: StringName) -> void:
	_dead[id] = true
	if killer != 0 and killer != id:
		_kills[killer] = int(_kills.get(killer, 0)) + 1
	_feed.append({"text": "%s → %s · %s" % [_name_for(killer), _name_for(id), String(cause).replace("_", " ")], "left": 8.0})
	if _feed.size() > 4:
		_feed.pop_front()
	_refresh()

func _on_revive(id: int) -> void:
	_dead.erase(id)
	_refresh()

func _on_score(id: int, total: int) -> void:
	_scores[id] = total
	_refresh()

func _on_result(winner: int, reason: String) -> void:
	_winner = winner
	_reason = reason
	_party.clear()
	_result = "%s\n%s" % [_result_title(), _reason_text()]
	_refresh()

func _on_party(standings: Array) -> void:
	_party = standings.duplicate()
	_result = "PARTY RESULTS"
	for entry in standings:
		_result += "\n%s · %d points" % [entry.name, entry.total]
	_refresh()

func _on_session_end(_reason: String) -> void:
	_scores.clear()
	_on_phase(Enums.Phase.LOBBY, 0)

func _summary() -> String:
	var lines := PackedStringArray()
	var ids := _roles.keys()
	for id in _scores:
		if not ids.has(id):
			ids.append(id)
	ids.sort()
	for id in ids:
		lines.append("%s · %s · %s · %d kills · %d pts" % [_name_for(id), Enums.role_name(int(_roles.get(id, 0))), "dead" if _dead.has(id) else "alive", int(_kills.get(id, 0)), int(_scores.get(id, 0))])
	return "\n".join(lines)

func _refresh() -> void:
	if not is_instance_valid(_root):
		return
	_root.visible = _phase != Enums.Phase.LOBBY
	var seconds := ceili(_remaining)
	_labels.Phase.text = "%s  ·  %02d:%02d" % [Enums.phase_name(_phase).replace("HeadStart", "HEAD START").replace("RoleReveal", "ROLE REVEAL").to_upper(), seconds / 60, seconds % 60]
	_labels.Role.text = "YOU ARE THE %s" % Enums.role_name(_role).to_upper()
	_labels.Reveal.text = _role_banner()
	_labels.Reveal.modulate.a = clampf(_banner_left, 0.0, 1.0)
	_blind.visible = _role == Enums.Role.MAGE and _phase in [Enums.Phase.ROLE_REVEAL, Enums.Phase.HEAD_START]
	_labels.Blind.text = ("YOU ARE THE MAGE · BLINDED\nVillagers are hiding. Hunt begins in %d s" % seconds) + modifier_line("\n") \
		if _blind.visible else ""
	var health := _local.get_node_or_null("Health") as Health if is_instance_valid(_local) else null
	_health_meter.visible = health != null
	_labels.Health.visible = health != null
	if health:
		_health_meter.max_value = maxf(1.0, health.max_hp)
		_health_meter.value = health.hp
		_labels.Health.text = "HEALTH %.0f / %.0f" % [health.hp, health.max_hp]
	var mage := _role == Enums.Role.MAGE
	_labels.Power.visible = mage
	_meter.visible = mage
	_labels.Cooldowns.visible = mage and _phase != Enums.Phase.RESULTS # S17: room for the round-end buttons
	_labels.Carry.visible = _role == Enums.Role.VILLAGER and _phase != Enums.Phase.RESULTS
	_labels.Carry.text = "CARRYING · %s" % String(_carry).capitalize() if _carry != &"" else "HANDS EMPTY"
	_labels.Power.text = "POWER %.1f · TIER %d · ×%.2f" % [_power, _tier + 1, _multiplier]
	if _power < _required:
		_labels.Power.text += "   /   STORM NEEDS %.1f" % _required
	_layout_meter()
	var cooldowns := PackedStringArray()
	var abilities: Node = _local.call("get_ability", &"MageAbilities") if is_instance_valid(_local) and _local.has_method("get_ability") else null
	# S13: each ability shows its keybind (read from the InputMap so rebinding stays correct).
	var binds := {&"knife": &"primary", &"ignite": &"ability_1", &"fire_wave": &"ability_2", &"locate": &"ability_3"}
	for ability in [&"knife", &"ignite", &"fire_wave", &"locate"]:
		var left := float(abilities.call("cooldown_left", ability)) if abilities else 0.0
		cooldowns.append("[%s] %s · %s" % [_key_names(binds[ability]), String(ability).replace("_", " ").capitalize(), "READY" if left <= 0 else "%.1fs" % left])
	# S21: Mage extras (keys 1-5) the host left on.
	var extras := PackedStringArray()
	if abilities and abilities.has_method(&"extra_state"):
		for extra: StringName in MageAbilities.EXTRAS:
			var state := String(abilities.call(&"extra_state", extra))
			if state != "OFF":
				extras.append("[%d] %s · %s" % [int(MageAbilities.EXTRAS[extra][0]), String(extra).capitalize(), state])
		if GameSettings.enabled(&"ember_mark"): # I24: passive, no key
			var tier := int((abilities as MageAbilities).tuning.ember_mark_tier)
			extras.append("Ember mark · %s" % ("ON" if int(abilities.get(&"_power_tier")) + 1 >= tier else "TIER %d" % tier))
	_labels.Cooldowns.text = "   ".join(cooldowns)
	_labels.Extras.text = "   ".join(extras)
	_labels.Warning.text = _storm_text()
	var feed := PackedStringArray()
	for entry in _feed:
		feed.append(entry.text)
	_labels.Feed.text = "\n".join(feed)
	var speakers := PackedStringArray()
	if VoiceManager.local_speaking:
		speakers.append("● %s (you)" % _name_for(_local_id()))
	# WHY: reuse the packet timestamps that already drive VoiceManager's world indicators.
	var voice_state: Dictionary = VoiceManager.get("_speakers")
	for id in voice_state:
		if Time.get_ticks_msec() / 1000.0 - float(voice_state[id].last) < VoiceManager.SPEAKING_TIMEOUT:
			speakers.append("● %s" % _name_for(id))
	_labels.Speaking.text = "\n".join(speakers)
	_update_sheets()
	_hide_for_results()

## S22: true while the results card is up (the in-round HUD steps aside for it).
func showing_results() -> bool:
	return not _result.is_empty() and (_phase == Enums.Phase.RESULTS or not _party.is_empty())


func _card_up() -> bool:
	return showing_results() or (scoreboard != null and scoreboard.visible)


const REASONS := {"mage_died": "The Mage has fallen", "all_dead": "Every villager burned",
	"timeout": "The villagers outlasted the fire", "escaped": "The villagers escaped by boat",
	"mage_left": "The Mage fled the town"}


func _result_title() -> String:
	return "MAGE WINS" if _winner == Enums.Winner.MAGE else "VILLAGERS WIN"


func _reason_text() -> String:
	return String(REASONS.get(_reason, _reason.replace("_", " ").capitalize()))


func _speaking_ids() -> Array:
	var ids := []
	if VoiceManager.local_speaking:
		ids.append(_local_id())
	var voice_state: Dictionary = VoiceManager.get("_speakers")
	for id in voice_state:
		if Time.get_ticks_msec() / 1000.0 - float(voice_state[id].last) < VoiceManager.SPEAKING_TIMEOUT:
			ids.append(id)
	return ids


# One row per player for the cards, best total first.
func _sheet_rows(with_round: bool) -> Array:
	var ids := _roles.keys()
	for id in _scores:
		if not ids.has(id):
			ids.append(id)
	var talking := _speaking_ids()
	var rows: Array = []
	for id: int in ids:
		var total := int(_scores.get(id, 0))
		rows.append({"name": _name_for(id), "role": int(_roles.get(id, -1)),
			"alive": (not _dead.has(id)) if _roles.has(id) else null, "kills": int(_kills.get(id, 0)),
			"round": total - int(_round_base.get(id, 0)) if with_round else 0, "total": total,
			"local": id == _local_id(), "speaking": talking.has(id)})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["total"] > b["total"] if a["total"] != b["total"] else String(a["name"]) < String(b["name"]))
	return rows


func _update_sheets() -> void:
	results.visible = not _result.is_empty() # _process hides it again while Tab shows the scoreboard
	var seconds := ceili(_remaining)
	var notes := PackedStringArray()
	var scoring := GameEvents.system(&"scoring")
	if scoring != null and bool(scoring.get(&"party_active")) and int(scoring.get(&"round_total")) > 0:
		notes.append("ROUND %d OF %d" % [int(scoring.get(&"round_index")), int(scoring.get(&"round_total"))])
	notes.append("%s %02d:%02d" % [Enums.phase_name(_phase).replace("HeadStart", "Head start").replace("RoleReveal", "Roles").to_upper(),
		seconds / 60, seconds % 60])
	var mod := modifier_line("")
	if not mod.is_empty():
		notes.append(mod.get_slice(" · ", 0))
	if NetworkManager.ping_ms >= 0:
		notes.append("PING %d ms" % NetworkManager.ping_ms)
	if scoreboard.visible: # S25: built when Tab opens it (_process refreshes then), not behind the scenes
		scoreboard.show_sheet({"title": "SCOREBOARD", "note": "  ·  ".join(notes), "rows": _sheet_rows(false),
			"text": "SCOREBOARD\n\n" + _summary()})
	if not _party.is_empty():
		var rows: Array = []
		for entry: Dictionary in _party:
			var id := int(entry.get("peer_id", entry.get("id", 0)))
			rows.append({"name": String(entry.get("name", "?")), "role": -1, "alive": null, "kills": -1,
				"total": int(entry.get("total", 0)), "local": id != 0 and id == _local_id()})
		results.show_sheet({"title": "PARTY RESULTS", "subtitle": "Final standings", "rows": rows, "text": _result})
	elif not _result.is_empty():
		var mage_won := _winner == Enums.Winner.MAGE
		var awards: Array = []
		var score_sys := scoring as ScoringManager
		if score_sys:
			awards = score_sys.last_awards
		results.show_sheet({"title": _result_title(), "subtitle": _reason_text(), "note": modifier_line(""),
			"accent": Color("ff8a4c") if mage_won else UiStyle.GOLD, "rows": _sheet_rows(_round_base_ok),
			"show_round": _round_base_ok, "awards": awards, "text": _result + "\n\n" + _summary() + awards_text()})


# S22: while the results card (or the Tab scoreboard) is up, the in-round HUD (health, power, cooldowns, prompts, feed) steps aside so
# nothing overlaps the card (P1 playtest screenshot: power bar and awards under the buttons).
func _hide_for_results() -> void:
	if not _card_up():
		for key in ["Phase", "Role", "Objective", "Reveal", "Warning", "Feed", "Prompt", "Hint", "Extras", "Blind"]:
			_labels[key].visible = true
		return
	for key in ["Phase", "Role", "Objective", "Reveal", "Warning", "Feed", "Prompt", "Hint", "Health", "Extras",
			"Power", "Carry", "Cooldowns", "Status", "Blind"]:
		_labels[key].visible = false
	_health_meter.visible = false
	_meter.visible = false
	_status_bar.visible = false
	if compass:
		compass.visible = false


## I11 (S21): the awards block under the results ("" until the server sent them, or with awards off).
func awards_text() -> String:
	var scoring := GameEvents.system(&"scoring") as ScoringManager
	if scoring == null or scoring.last_awards.is_empty():
		return ""
	var lines := PackedStringArray(["", "", "AWARDS"])
	for a: Dictionary in scoring.last_awards:
		lines.append("%s · %s (%s)" % [String(a["title"]).to_upper(), a["name"], a["detail"]])
	return "\n".join(lines)


## S17: one non-blocking line at round start instead of the old ROLE_REVEAL screen. The blinded mage
## reads its role on the blind screen, so the banner is for villagers.
func _role_banner() -> String:
	# I13 (S21): the last-stand banner reuses this line for everyone.
	var m := GameEvents.system(&"match") as MatchManager
	if m and m.last_stand_id != 0:
		if _last_stand_seen != m.last_stand_id:
			_last_stand_seen = m.last_stand_id
			_banner_left = 5.0
		if _banner_left > 0:
			return "LAST STAND · YOU ARE THE LAST VILLAGER · RUN!" if m.last_stand_id == _local_id() \
				else "LAST STAND · %s IS THE LAST VILLAGER" % _name_for(m.last_stand_id).to_upper()
	elif m:
		_last_stand_seen = 0
	if _banner_left <= 0 or _role != Enums.Role.VILLAGER:
		return ""
	return "YOU ARE A VILLAGER · HIDE BEFORE THE MAGE WAKES" + modifier_line("\n")


## I07 (S21): seagull poop on this peer's screen for `seconds`.
## S21: a short line in the kill feed (objectives, bucket brigade). Every peer, local display only.
func feed(text: String, seconds := 6.0) -> void:
	_feed.append({"text": text, "left": seconds})


func splat(seconds: float) -> void:
	splat_fx.splat(seconds)


## I09 (S21): "<sep>MODIFIER: NAME · blurb" for this round's modifier, or "" when there is none.
func modifier_line(sep: String) -> String:
	var mods := GameEvents.system(&"modifiers") as ModifierManager
	var m := mods.current() if mods else null
	return "%sMODIFIER: %s · %s" % [sep, m.label.to_upper(), m.blurb] if m else ""


## Short display names of the inputs bound to an action, e.g. "RMB/Q".
func _key_names(action: StringName) -> String:
	var names := PackedStringArray()
	for event in InputMap.action_get_events(action):
		if event is InputEventMouseButton:
			names.append({1: "LMB", 2: "RMB", 3: "MMB"}.get(event.button_index, "Mouse%d" % event.button_index))
		elif event is InputEventKey:
			var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
			names.append(OS.get_keycode_string(code))
	return "/".join(names)

func _layout_meter() -> void:
	if not is_instance_valid(_meter):
		return
	var thresholds := PackedFloat32Array([0, 3, 6, 10])
	var power_system := GameEvents.system(&"power")
	if power_system and power_system.get("tuning"):
		thresholds = power_system.tuning.tier_thresholds
	_meter.max_value = maxf(12, maxf(_required, _power) * 1.15)
	if not thresholds.is_empty():
		_meter.max_value = maxf(_meter.max_value, thresholds[-1] * 1.2)
	_meter.value = _power
	# S25: the marks were rebuilt ten times a second; now only when something they depend on changed.
	var layout := [thresholds, _meter.max_value, _meter.size, _required]
	if layout == _marks_layout:
		return
	_marks_layout = layout
	for child in _marks.get_children():
		if child != _threshold:
			child.free()
	for value in thresholds:
		var mark := Label.new()
		mark.text = "│\n%.0f" % value
		mark.add_theme_font_size_override("font_size", 14)
		mark.position = Vector2(value / _meter.max_value * _meter.size.x - 3, -5)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_marks.add_child(mark)
	_threshold.visible = _required > 0
	_threshold.position = Vector2(_required / _meter.max_value * _meter.size.x, -4)
	_threshold.size = Vector2(3, _meter.size.y + 8)


# S25: a theme override lays the label out again even with the same value.
func _set_warning_size(size: int) -> void:
	if size != _warning_size:
		_warning_size = size
		_labels.Warning.add_theme_font_size_override("font_size", size)


## Storm status line. Danger (taking damage now) always shows, larger; otherwise the ring status only flashes
## for STORM_FLASH_ON s every STORM_FLASH_EVERY s (and right when a ring or warning starts). Power is only
## mentioned to a mage who is below the requirement; villagers never see it.
func _storm_text() -> String:
	var storm := GameEvents.system(&"firestorm") as FirestormManager
	var active := storm != null and storm.stage > 0 and _phase == Enums.Phase.HUNT
	if active and is_instance_valid(_local) and bool(_local.get("is_alive")):
		var danger := ""
		if _role == Enums.Role.MAGE and _power < _required:
			danger = "⚠ POWER TOO LOW — LOSING %d HP/s · NEED %.1f" % [int(storm.tuning.mage_damage_per_second), _required]
		elif _role != Enums.Role.MAGE and not storm.is_inside((_local as Node3D).global_position):
			danger = "🔥 IN THE FIRESTORM — LOSING %d HP/s · RUN INSIDE THE ZONE" % int(storm.tuning.damage_per_second)
		if not danger.is_empty():
			_set_warning_size(22)
			return danger
	_set_warning_size(18)
	if fmod(_flash_clock, STORM_FLASH_EVERY) >= STORM_FLASH_ON:
		return ""
	var rings := storm.ring_count() if storm else 0
	var ring := (" · RING %d/%d" % [_warning_stage, rings]) if rings > 0 and _warning_stage > 0 else ""
	if _warning_left > 0:
		return "FIRESTORM SHRINKS IN %d s%s" % [ceili(_warning_left), ring]
	if _next_left > 0 and _warning_stage > 0:
		return "FIRESTORM%s · NEXT SHRINK IN %d s" % [ring, ceili(_next_left)]
	return "FIRESTORM · FINAL ZONE" if _warning_stage > 0 else ""
