class_name BigBird
extends BirdView
## The big bird in the language of the others: the same clay, the same eyes under caps, wings much too large for so small a brain.
## How it circles, dives, gets stuck and carries comes from BirdView; only the body is another one, baked like every animal.

const LONG := 1.3                 # metres per unit of the body, before the view's own scale

static var _flesh: Flesh
static var _looks: Looks

var body: FleshBody


func setup(island_view: IslandView, p_less_motion := false) -> void:
	super.setup(island_view, p_less_motion)
	if body: return
	if _flesh == null: bake()
	body = FleshBody.new()
	_bird.add_child(body)
	body.setup(_flesh, FleshBody.materials(_looks))
	body.size = LONG
	body.less_motion = p_less_motion
	body.angry = 0.6


## The base class makes a bird of its own here. This one brings its body along, so only what the poses move is left, empty.
func _make_bird() -> void:
	_bird = Node3D.new()
	_bird.name = "Bird"
	add_child(_bird)
	for i in 2:
		_wings.append(_empty())
		_feet.append(_empty())
	_beak_lo = _empty()
	_face_mat = ShaderMaterial.new()


func _empty() -> MeshInstance3D:
	var m := MeshInstance3D.new()
	_bird.add_child(m)
	return m


## Nearly half a second: the game does it on a worker while the title is up.
static func bake() -> void:
	var d := Design.new()
	d.spine = [Vector4(0.0, 0.46, 0.15, 1.0), Vector4(0.02, 0.20, 0.27, 1.05), Vector4(0.04, -0.10, 0.31, 1.05), Vector4(0.20, -0.36, 0.19, 1.0), Vector4(0.36, -0.52, 0.23, 1.1)]
	d.plan = 2
	d.parts = [
		Design.part(Kin.EYES, 0, 0.97, d.local_dir(0.97, Vector3(0.55, 0.72, -0.62)), Design.Side.PAIR, 1.0, 1.25),
		Design.part(Kin.EYES, 0, 0.93, d.local_dir(0.93, Vector3(0.0, 0.95, -0.35)), Design.Side.MIDDLE, 1.0, 0.75),
		Design.part(Kin.MOUTH, 1, 1.0, d.local_dir(1.0, Vector3(0, -0.2, -1.0)), Design.Side.MIDDLE, 1.5, 1.25),
		Design.part(Kin.LEGS, 3, 0.36, Vector3(0.6, -0.75, 0.1), Design.Side.PAIR, 0.8, 1.0, -0.6),
		Design.part(Kin.TAIL, 1, 0.0, Vector3(0, 0.15, 1.0), Design.Side.MIDDLE, 0.9, 1.1, 0.0),
		Design.part(Kin.WINGS, 0, 0.55, d.local_dir(0.55, Vector3(0.85, 0.5, 0.1)), Design.Side.PAIR, 1.9, 1.5),
		Design.part(Kin.SPIKES, 1, 0.8, Vector3(0, 1, 0), Design.Side.MIDDLE, 0.7, 0.8),
	]
	var s := PackedInt32Array([2, 2, 2, 0, 2, 0, 0, 3, 1, 0, 0, 0, 0])
	_flesh = FleshBaker.bake(d, s, (1 << Kin.MOUTH) | (1 << Kin.WINGS), FleshBaker.FINE)
	_looks = Looks.roll("the big bird")
	_looks.base = Color("#4f6d8f")
	_looks.second = Color("#e8b04a")
	_looks.pattern = 1


func _apply(dt: float) -> void:
	super._apply(dt)
	if body == null or not _bird.visible or dt <= 0.0: return
	var falling := _state == State.DIVE
	body.at = Vector3.ZERO
	body.air = 0.0 if _state == State.STUCK else 0.5
	body.position.y = 0.0
	body.vel = Vector2(0.0, -1.0 if not falling else 0.0)
	body.glide = 1.0 if falling or _state == State.CIRCLE else 0.0
	body.gape = 0.0 if _state == State.STUCK else (1.0 if falling else 0.15)
	body.scared = 1.0 if _state == State.STUCK else 0.0
	body.step(dt)
	body.position = Vector3.ZERO
