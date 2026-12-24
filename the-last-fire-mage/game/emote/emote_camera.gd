class_name EmoteCamera
extends Camera3D
## Front view of your own character. Owner: S20. Built by Emotes for the local human only.
## Z (`emote_camera`) flips to it and back at any time (`toggle`). With the player's menu setting
## `auto_on_emote` (default off) it also swings to the front when you emote standing still and back when you
## move or the emote ends; a view you chose with Z stays until you press Z again.
## Takes the view (make_current) only when the player camera has it, orbits around the character to its front
## (never through the body), stays locked to the body's front (the mouse still turns you, so you can steer),
## and hands the view back with `player.camera.make_current()`. If another system takes the view, it lets go.
## NET: local only, visuals only.
##
## Public API: static `auto_on_emote` (menu setting), `toggle(player)`, `begin(player, manual)`, `end()`,
## `end_auto()`, `wants_front()`, `is_manual()`, `blend` (0 = player camera, 1 = front view).

const EASE_TIME := 0.5 # TUNE: s for the swing to the front and back
const DISTANCE := 1.15 # TUNE: player heights in front of the character (fills ~60 % of the screen)
const LOOK_HEIGHT := 0.62 # TUNE: player heights above the feet the camera looks at
const ELEVATION := 0.14 # TUNE: radians the camera sits above the look point
const WALL_MARGIN := 0.2 # metres kept between the camera and a wall it would clip into

## Player setting (Esc menu, saved): swing to the front automatically when emoting. Default off.
static var auto_on_emote := false

## 0 = at the player camera, 1 = in front of the character.
var blend := 0.0

var _player: Player
var _on := false
var _manual := false


func _ready() -> void:
	top_level = true


## Flips between the player camera and the front view (the Z key).
func toggle(player: Player) -> void:
	if wants_front():
		end()
	else:
		begin(player, true)


## Swings to the front of `player`, if the player camera has the view (or this camera already does).
## `manual` views stay until `end()`; automatic ones also end with `end_auto()`.
func begin(player: Player, manual: bool) -> void:
	_player = player
	if not current:
		if player == null or player.camera == null or not player.camera.current:
			return
		blend = 0.0
		_manual = false
		global_transform = player.camera.global_transform
		fov = player.camera.fov
		make_current()
	_on = true
	_manual = _manual or manual


## Swings back behind the player and returns the view.
func end() -> void:
	_on = false
	_manual = false


## Ends the front view only if it started automatically (emote ended, player moved).
func end_auto() -> void:
	if not _manual:
		end()


## True while the front view is wanted and this camera holds the view.
func wants_front() -> bool:
	return _on and current


## True when the player chose the front view with Z.
func is_manual() -> bool:
	return _on and _manual


func _process(delta: float) -> void:
	if not current or _player == null or not is_instance_valid(_player):
		_on = false
		_manual = false
		return
	blend = move_toward(blend, 1.0 if _on else 0.0, delta / EASE_TIME)
	var from := _player.camera.global_transform
	if blend <= 0.0 and not _on:
		global_transform = from
		_player.camera.make_current()
		return
	var target := _look_target()
	var front := _front_position(target)
	var k := smoothstep(0.0, 1.0, blend)
	# WHY: orbit around the character instead of a straight line, which would pass through its body.
	var a := from.origin - target
	var b := front - target
	var yaw_a := atan2(a.x, a.z)
	var yaw := yaw_a + wrapf(atan2(b.x, b.z) - yaw_a, -PI, PI) * k
	var radius := lerpf(Vector2(a.x, a.z).length(), Vector2(b.x, b.z).length(), k)
	var pos := target + Vector3(sin(yaw) * radius, lerpf(a.y, b.y, k), cos(yaw) * radius)
	var look := Basis.looking_at(target - pos, Vector3.UP) if not pos.is_equal_approx(target) else from.basis
	global_transform = Transform3D(from.basis.orthonormalized().slerp(look.orthonormalized(), k), pos)
	fov = _player.camera.fov


func _look_target() -> Vector3:
	return _player.visual_position() + Vector3.UP * _player.tuning.height * LOOK_HEIGHT # FIX(S25, Claude): no shake between ticks


func _front_position(target: Vector3) -> Vector3:
	var fwd := -_player.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD
	var want := target + (fwd * cos(ELEVATION) + Vector3.UP * sin(ELEVATION)) * _player.tuning.height * DISTANCE
	var query := PhysicsRayQueryParameters3D.create(target, want, 1 | 16, [_player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return want
	return target + (hit.position - target).normalized() * maxf(0.3, target.distance_to(hit.position) - WALL_MARGIN)


func _exit_tree() -> void:
	# WHY: Emotes is rebuilt on role changes; never leave the viewport without the player's camera.
	if current and _player != null and is_instance_valid(_player) and _player.camera != null \
			and _player.camera.is_inside_tree() and not _player.is_queued_for_deletion():
		_player.camera.make_current()
