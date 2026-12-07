class_name EmoteWheel
extends Control
## Hold-B emote wheel for the local player. Owner: S20. Built by Emotes on the local human's player only.
## The mouse stays captured: while open, mouse motion moves a virtual pointer (and is eaten, so the camera
## holds still) and releasing B picks the slice under it. Freeing the mouse (Esc menu, lobby panels) closes
## it without picking. NET: local UI only.
##
## Public API: signal `chosen(id)`, `is_open`, `hovered` (slice or -1), `can_open` (Callable -> bool),
## `open()`, `close(pick)`, `point_at(offset)` (tests), `needs_captured_mouse`,
## static `slice_at(pointer, count, deadzone) -> int`.

## The player let go of B over slice `id` (an EmoteDefs.Id).
signal chosen(id: int)

const DEADZONE := 26.0 # TUNE: px from the centre that picks nothing
const FONT_SIZE := 17
const BASE := Color(0.09, 0.06, 0.05, 0.8)
const HOVER := Color(0.96, 0.48, 0.14, 0.94)
const EDGE := Color(1.0, 0.78, 0.5, 0.45)
const TEXT := Color(1.0, 0.95, 0.86)
const SHADOW := Color(0.05, 0.02, 0.0, 0.9)

## True while B is held and the wheel shows.
var is_open := false
## Slice under the pointer, or -1 in the dead zone.
var hovered := -1
## Asked before opening; return false to refuse (dead, stunned...).
var can_open: Callable
## Close (and refuse to open) while the mouse is free. Tests and the preview tool turn it off.
var needs_captured_mouse := true

var _pointer := Vector2.ZERO
var _show := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## Opens the wheel with the pointer centred.
func open() -> void:
	is_open = true
	_pointer = Vector2.ZERO
	hovered = -1


## Closes the wheel; with `pick`, emits `chosen` for the hovered slice.
func close(pick: bool) -> void:
	if not is_open:
		return
	is_open = false
	if pick and hovered >= 0:
		Sfx.play_ui(&"ui_confirm")
		chosen.emit(hovered)


## Moves the virtual pointer by `offset` pixels (what mouse motion does).
func point_at(offset: Vector2) -> void:
	_pointer = (_pointer + offset).limit_length(_radius())
	var next := slice_at(_pointer, EmoteDefs.COUNT, DEADZONE)
	if next != hovered and next >= 0:
		Sfx.play_ui(&"ui_click")
	hovered = next


## Slice under `pointer` (pixels from the centre, screen y down): 0 at the top, then clockwise.
static func slice_at(pointer: Vector2, count: int, deadzone: float) -> int:
	if pointer.length() < deadzone or count <= 0:
		return -1
	var step := TAU / count
	var angle := atan2(pointer.x, -pointer.y)
	return int(floor(fposmod(angle + step * 0.5, TAU) / step)) % count


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"emote"):
		if not is_open and _mouse_ok() \
				and (not can_open.is_valid() or can_open.call()):
			open()
	elif event.is_action_released(&"emote"):
		close(true)
	elif is_open and event is InputEventMouseMotion:
		point_at((event as InputEventMouseMotion).relative)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if is_open and not _mouse_ok():
		close(false)
	_show = move_toward(_show, 1.0 if is_open else 0.0, delta * 9.0)
	visible = _show > 0.0
	if visible:
		queue_redraw()


func _mouse_ok() -> bool:
	return not needs_captured_mouse or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func _radius() -> float:
	return clampf(minf(size.x, size.y) * 0.25, 130.0, 260.0)


func _draw() -> void:
	var c := size * 0.5
	var grow := lerpf(0.86, 1.0, ease(_show, 0.4))
	var outer := _radius() * grow
	var inner := outer * 0.36
	var step := TAU / EmoteDefs.COUNT
	var gap := 0.018
	var a := _show
	for i in EmoteDefs.COUNT:
		var a0 := (i - 0.5) * step + gap
		var a1 := (i + 0.5) * step - gap
		var pts := PackedVector2Array()
		for k in 11:
			pts.append(c + _dir(lerpf(a0, a1, k / 10.0)) * outer)
		for k in 11:
			pts.append(c + _dir(lerpf(a1, a0, k / 10.0)) * inner)
		var fill := HOVER if i == hovered else BASE
		draw_colored_polygon(pts, Color(fill, fill.a * a))
		pts.append(pts[0])
		draw_polyline(pts, Color(EDGE, EDGE.a * a), 1.5, true)
		var mid := c + _dir(i * step) * (inner + outer) * 0.5
		_label(mid, EmoteDefs.label(i), a, i == hovered)
	draw_circle(c, inner - 6.0, Color(BASE, BASE.a * a))
	draw_arc(c, inner - 6.0, 0.0, TAU, 48, Color(EDGE, EDGE.a * a), 1.5, true)
	_label(c, EmoteDefs.label(hovered) if hovered >= 0 else "Emotes", a, hovered >= 0)
	if hovered < 0:
		_text(c + Vector2(0, 20), "release B", 12, Color(TEXT, 0.6 * a))
	draw_line(c, c + _pointer * grow, Color(TEXT, 0.35 * a), 2.0, true)
	draw_circle(c + _pointer * grow, 5.0, Color(TEXT, 0.9 * a))


func _dir(angle: float) -> Vector2:
	return Vector2(sin(angle), -cos(angle))


func _label(at: Vector2, text: String, a: float, big: bool) -> void:
	var lines := text.split(" ") if text.length() > 9 else PackedStringArray([text])
	var size_px := FONT_SIZE + (2 if big else 0)
	var line_h := size_px + 2.0
	for j in lines.size():
		_text(at + Vector2(0, (j - (lines.size() - 1) * 0.5) * line_h), lines[j], size_px, Color(TEXT, a))


func _text(center: Vector2, text: String, size_px: int, color: Color) -> void:
	var font := get_theme_default_font()
	var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px)
	var pos := center + Vector2(-sz.x * 0.5, font.get_ascent(size_px) - sz.y * 0.5)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 4, Color(SHADOW, SHADOW.a * color.a))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)
