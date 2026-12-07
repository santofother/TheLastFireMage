extends SceneTree
## Renders an emote contact sheet (needs a window, not --headless). Owner: S20.
## Usage (from the repo root):
##   $GODOT --path the-last-fire-mage --script ../tools/emote/preview.gd -- --no-steam --out=/tmp/emotes.png
## Options: --emotes=0,3 (ids, default all), --times=0.6,1.3 (s into each emote), --skins=0,2,4 (villager skins),
## --side (camera from the side instead of 3/4 front), --focus=N (close-up on character N, left to right in
## world x: skins first, the mage last; --focus-y=0.8 frames the taller mage).
## --wheel saves a 1280x720 shot of the open wheel instead; --selfie (with --focus=N, --emotes=ID) saves what the
## Z front camera shows.
## Each row is one emote; each column a time; every tile shows the chosen villager skins plus the mage.

func _initialize() -> void:
	# WHY: a script error mid-run would leave the window open forever.
	create_timer(90.0).timeout.connect(func() -> void:
		print("[TEST] FAIL emote preview watchdog")
		quit(1))
	# WHY: typed game classes need the autoloads, which exist only after _initialize; load the stage late.
	(func() -> void: root.add_child(load("res://../tools/emote/preview_stage.gd").new())).call_deferred()
