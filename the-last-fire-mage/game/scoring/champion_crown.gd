class_name ChampionCrown
extends Node
## I27 champion's crown (S21). Owner: S21. Child of ScoringManager on every peer.
## When a round starts, whoever leads the party scoreboard (strictly ahead, more than 0 points) wears a gold crown
## on their head for the whole round, seen by everyone. Removed when the round ends.
## Public API: `wearer_id` (0 = nobody), `static leader_of(standings) -> int`.
## NET: local on every peer, computed from the replicated party totals (ScoringManager.standings()), so every
## peer picks the same leader without an RPC. Setting `champion_crown`.

## Peer wearing the crown this round (0 = nobody).
var wearer_id := 0
var _crown: Node3D


func _ready() -> void:
	GameEvents.phase_changed.connect(_on_phase)


## Leader of `standings` (best first), or 0 when nobody is strictly ahead with more than 0 points.
static func leader_of(standings: Array) -> int:
	if standings.is_empty() or int(standings[0]["total"]) <= 0:
		return 0
	if standings.size() > 1 and int(standings[1]["total"]) >= int(standings[0]["total"]):
		return 0
	return int(standings[0]["peer_id"])


func _on_phase(phase: int, _duration: float) -> void:
	if phase == Enums.Phase.HEAD_START:
		_wear(leader_of((get_parent() as ScoringManager).standings()) if GameSettings.enabled(&"champion_crown") else 0)
	elif phase == Enums.Phase.LOBBY:
		_wear(0)


func _wear(id: int) -> void:
	if is_instance_valid(_crown):
		_crown.queue_free()
	_crown = null
	wearer_id = id
	var p := Players.get_player(id) as Player
	if p == null:
		wearer_id = 0
		return
	print("[Score] crown on ", p.display_name)
	_crown = _make_crown()
	var visual := p.get_node_or_null(^"MageVisual") as Node3D
	if visual == null or not visual.visible:
		visual = p.get_node_or_null(^"VillagerVisual") as Node3D
	var sk := visual.find_child("Skeleton3D", true, false) as Skeleton3D if visual else null
	var head := sk.find_bone("head") if sk else -1
	if head >= 0:
		var att := BoneAttachment3D.new()
		att.bone_name = "head"
		sk.add_child(att)
		att.add_child(_crown)
		_crown.position = Vector3(0, 0.2, 0)
		_crown = att
	else:
		p.add_child(_crown)
		_crown.position = Vector3(0, p.tuning.height + 0.08, 0)


func _make_crown() -> Node3D:
	var root := Node3D.new()
	root.name = "ChampionCrown"
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(1.0, 0.78, 0.2)
	gold.metallic = 0.8
	gold.roughness = 0.3
	gold.emission_enabled = true
	gold.emission = Color(0.5, 0.35, 0.05)
	var band := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.13
	cyl.bottom_radius = 0.12
	cyl.height = 0.07
	cyl.radial_segments = 10
	cyl.material = gold
	band.mesh = cyl
	root.add_child(band)
	for i in 5:
		var spike := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(0.07, 0.09, 0.02)
		prism.material = gold
		spike.mesh = prism
		var a := TAU * i / 5.0
		spike.position = Vector3(sin(a) * 0.12, 0.08, cos(a) * 0.12)
		spike.rotation.y = a
		root.add_child(spike)
	return root
