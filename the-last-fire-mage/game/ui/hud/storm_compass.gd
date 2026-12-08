class_name StormCompass
extends Control
## I30 storm compass (S21). Owner: S21. Child of the HUD root.
## When the local living player stands outside the ring the storm is closing to, a small arrow on the screen edge
## points at the safe zone, with the distance and "fire reaches you in N s" (from the current shrink speed).
## Public API: `active` (shown this frame), `text` (the line under the arrow), `refresh()` (tests call it).
## NET: local HUD only; reads FirestormManager.next_ring() / seconds_until_fire(). Setting `storm_compass`.

const EDGE := 70.0 # px from the screen edge
const EMBER := Color("ffb766")

## True while the compass is shown.
var active := false
## The line under the arrow ("32 m to safety · fire reaches you in 12 s").
var text := ""

var _label: Label
var _angle := 0.0
var _clock := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = Label.new()
	_label.add_theme_font_size_override(&"font_size", 18)
	_label.add_theme_color_override(&"font_color", EMBER)
	_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_label.add_theme_constant_override(&"outline_size", 6)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.custom_minimum_size.x = 260
	add_child(_label)
	visible = false


func _process(delta: float) -> void:
	_clock -= delta
	if _clock <= 0.0:
		_clock = 0.2
		refresh()
	if active:
		_place()
		queue_redraw()


## Recomputes `active`, `text` and the arrow direction for the local player.
func refresh() -> void:
	active = false
	var storm := GameEvents.system(&"firestorm") as FirestormManager
	var me := Players.local_player() as Player
	if storm == null or me == null or not me.is_alive or me.role == Enums.Role.SPECTATOR \
			or storm.stage <= 0 or not GameSettings.enabled(&"storm_compass"):
		visible = false
		return
	var ring := storm.next_ring()
	var center: Vector3 = ring["center"]
	var radius: float = ring["radius"]
	var flat := Vector2(me.global_position.x - center.x, me.global_position.z - center.z)
	var outside := flat.length() - radius
	if outside <= 0.0:
		visible = false
		return
	active = true
	visible = true
	var secs := storm.seconds_until_fire(me.global_position)
	var when := "the fire is on you" if secs <= 0.05 else (
		"fire reaches you in %d s" % ceili(secs) if secs < INF else "the fire waits at the ring")
	text = "%d m to safety · %s" % [ceili(outside), when]
	_label.text = text
	var cam := get_viewport().get_camera_3d()
	var to_safe := Vector3(center.x - me.global_position.x, 0.0, center.z - me.global_position.z)
	if cam:
		# Screen angle of the safe direction relative to where the camera faces (up = ahead).
		var fwd := -cam.global_basis.z
		fwd.y = 0.0
		var yaw_cam := atan2(fwd.x, -fwd.z)
		var yaw_safe := atan2(to_safe.x, -to_safe.z)
		_angle = wrapf(yaw_safe - yaw_cam, -PI, PI)


func _place() -> void:
	var half := size * 0.5
	var dir := Vector2(sin(_angle), -cos(_angle))
	var reach := Vector2(half.x - EDGE, half.y - EDGE)
	var t := minf(reach.x / maxf(0.001, absf(dir.x)), reach.y / maxf(0.001, absf(dir.y)))
	var tip := half + dir * t
	_label.position = tip - Vector2(_label.size.x * 0.5, -26.0 if dir.y < 0.0 else 56.0)
	set_meta(&"tip", tip)


func _draw() -> void:
	if not active or not has_meta(&"tip"):
		return
	var tip: Vector2 = get_meta(&"tip")
	var dir := Vector2(sin(_angle), -cos(_angle))
	var side := dir.orthogonal()
	var pts := PackedVector2Array([tip + dir * 18.0, tip - dir * 12.0 + side * 14.0, tip - dir * 4.0, tip - dir * 12.0 - side * 14.0])
	draw_colored_polygon(pts, EMBER)
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color.BLACK, 2.0)
