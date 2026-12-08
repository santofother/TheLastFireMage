extends SceneTree
## Tiles images into one contact sheet (no Python imaging on this Mac). Owner: S22.
## Public API: CLI `Godot --headless --script ../tools/art/contact_sheet.gd -- --out=/abs/sheet.png --cell=256 (or 400x250)
## --cols=4 /abs/a.png /abs/b.png ...` (absolute paths, or res:// paths).
## NET: offline authoring tool.


func _init() -> void:
	var out := ""
	var cell := Vector2i(256, 256)
	var cols := 4
	var files: PackedStringArray = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--cell="):
			var c := arg.trim_prefix("--cell=").split("x")
			cell = Vector2i(int(c[0]), int(c[c.size() - 1]))
		elif arg.begins_with("--cols="):
			cols = int(arg.trim_prefix("--cols="))
		elif not arg.begins_with("--"):
			files.append(arg)
	if out.is_empty() or files.is_empty():
		push_error("[Art] usage: --out=PATH [--cell=N] [--cols=N] FILES...")
		quit(1)
		return
	var rows := ceili(float(files.size()) / cols)
	var sheet := Image.create(cell.x * mini(cols, files.size()), cell.y * rows, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.12, 0.1, 0.12))
	for i in files.size():
		var img := Image.load_from_file(files[i])
		if img == null or img.is_empty():
			push_error("[Art] Could not read " + files[i])
			continue
		img.convert(Image.FORMAT_RGBA8)
		var scale := minf(float(cell.x) / img.get_width(), float(cell.y) / img.get_height())
		img.resize(maxi(1, int(img.get_width() * scale)), maxi(1, int(img.get_height() * scale)), Image.INTERPOLATE_LANCZOS)
		var at := Vector2i((i % cols) * cell.x + (cell.x - img.get_width()) / 2,
			(i / cols) * cell.y + (cell.y - img.get_height()) / 2)
		sheet.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), at)
	var err := sheet.save_png(out) if out.ends_with(".png") else sheet.save_jpg(out, 0.8)
	print("[Art] Contact sheet ", out, ": ", err)
	quit(0 if err == OK else 1)
