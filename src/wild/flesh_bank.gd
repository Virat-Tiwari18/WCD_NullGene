class_name FleshBank
extends RefCounted
## Bakes the bodies of the species on worker threads and keeps one per shape, so a herd of a kind shares its mesh.

var _done := {}      # key -> Flesh
var _tasks := {}     # key -> worker task id
var _fresh := {}     # key -> Flesh, written by the workers
var _mats := {}      # key -> Array[ShaderMaterial]
var _mutex := Mutex.new()


## What makes two bodies the same: the shape, the genome and how fine the net is.
static func key_of(kin: Kin, cell := FleshBaker.HERD) -> String:
	var d := kin.design
	return "%d:%d:%.3f" % [hash([d.spine, d.parts, d.plan]), hash([kin.steps, kin.branch]), cell]


## Start baking this species' body unless it is there or on the way.
func want(kin: Kin, cell := FleshBaker.HERD) -> void:
	var key := key_of(kin, cell)
	if _done.has(key) or _tasks.has(key): return
	_tasks[key] = WorkerThreadPool.add_task(_bake.bind(key, kin.design.copy(), kin.steps.duplicate(), kin.branch, cell))


func ready(kin: Kin, cell := FleshBaker.HERD) -> bool:
	var key := key_of(kin, cell)
	_collect(key, false)
	return _done.has(key)


## The baked body. Waits for it when it is not finished yet.
func flesh(kin: Kin, cell := FleshBaker.HERD) -> Flesh:
	var key := key_of(kin, cell)
	if not _done.has(key):
		want(kin, cell)
		_collect(key, true)
	return _done[key]


func mats(kin: Kin) -> Array[ShaderMaterial]:
	var shock := kin.has(Kin.GLANDS, false)
	var l := kin.looks
	var key := "%s:%d:%s:%s:%s:%s" % [l.seed_text, l.pattern, shock, l.base.to_html(), l.second.to_html(), l.fur > 0.5]
	if not _mats.has(key): _mats[key] = FleshBody.materials(kin.looks, shock)
	return _mats[key]


## Wait for every task, before the bank is thrown away.
func drain() -> void:
	for key: String in _tasks.keys(): _collect(key, true)


func _collect(key: String, wait: bool) -> void:
	if not _tasks.has(key): return
	var id: int = _tasks[key]
	if not wait and not WorkerThreadPool.is_task_completed(id): return
	WorkerThreadPool.wait_for_task_completion(id)
	_tasks.erase(key)
	_mutex.lock()
	_done[key] = _fresh[key]
	_fresh.erase(key)
	_mutex.unlock()


func _bake(key: String, design: Design, steps: PackedInt32Array, branch: int, cell: float) -> void:
	var f := FleshBaker.bake(design, steps, branch, cell)
	_mutex.lock()
	_fresh[key] = f
	_mutex.unlock()
