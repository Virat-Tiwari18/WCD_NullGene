class_name Whistle
extends RefCounted
## The one whistle of a run: the herd is called somewhere else at a tick a little ahead of the playback. The sim computes the new
## record on a worker (20 to 45 ms); Main swaps it in if the playback has not passed the tick yet, and otherwise asks again later.
## Sim.run gets the island, species and tuning read only: nothing here changes them.

var used := false                 # the word is gone and does not come back in this run
var at := -1                      # the tick the call is made at
var place := Vector2.INF          # where to; INF = the missing piece

var _task := -1
var _box: Array = [null]


func pending() -> bool:
	return _task >= 0


func start(isl: Island, sp: Species, t: Tuning, target: Vector2, p_at: int, p_place: Vector2) -> void:
	cancel()
	at = p_at
	place = p_place
	_box = [null]
	_task = WorkerThreadPool.add_task(_job.bind(isl, sp, t, target, p_at, p_place, _box), false, "whistle")


func ready() -> bool:
	return _task >= 0 and WorkerThreadPool.is_task_completed(_task)


## The new record (waits if it is not done).
func take() -> RunRecord:
	if _task < 0:
		return null
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	return _box[0]


## Throw a running computation away (the island was left, or the run is over).
func cancel() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_box = [null]


func _job(isl: Island, sp: Species, t: Tuning, target: Vector2, p_at: int, p_place: Vector2, box: Array) -> void:
	box[0] = Sim.run(isl, sp, t, true, target, p_at, p_place)
