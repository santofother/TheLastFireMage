class_name Bouncer
extends Area3D
## Trampoline / bouncy awning: a player who lands on (or walks onto) it is launched up, no fall damage.
## Owner: funky-physics. Layer 7 "triggers", mask players. Give it a CollisionShape3D child.
## NET: each owning peer bounces its own players (movement is owner-authoritative); every peer wobbles the
## optional `wobble` visual when anyone lands, so the effect looks the same everywhere.
## Public API: `speed_scale`, `wobble` (Node3D to squash), signal `bounced(player)` (owner peer).

signal bounced(player: Node)

## Multiplies FunkyTuning.bounce_speed (awnings are a bit softer than the trampoline).
@export var speed_scale := 1.0
## Visual squashed on each bounce (optional).
@export var wobble: Node3D

var _cooldown := {} # player instance id -> msec
var _squash := 0.0


func _ready() -> void:
	collision_layer = 64
	collision_mask = 2
	monitorable = false


func _physics_process(delta: float) -> void:
	var funky := GameEvents.system(&"funky") as FunkyManager
	var speed := (funky.tuning.bounce_speed if funky else 11.0) * speed_scale
	var now := Time.get_ticks_msec()
	for body in get_overlapping_bodies():
		var p := body as Player
		if p == null or p.carried_by_id != 0 or not p.is_alive:
			continue
		var id := p.get_instance_id()
		if now - int(_cooldown.get(id, 0)) < 350:
			continue
		var falling := p.velocity.y <= 0.5 if p.is_multiplayer_authority() else true
		if not falling:
			continue
		_cooldown[id] = now
		_squash = 1.0
		if p.is_multiplayer_authority():
			p.funk.bounce(speed)
			bounced.emit(p)
		Sfx.play_3d(&"jump_takeoff", global_position, &"SFX", 0.0, -2.0, 0.6)
	if wobble:
		_squash = move_toward(_squash, 0.0, delta * 3.0)
		var s := sin(_squash * PI * 3.0) * _squash * 0.25
		wobble.scale = Vector3(1.0 + s, 1.0 - s, 1.0 + s)
