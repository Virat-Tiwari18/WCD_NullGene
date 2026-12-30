class_name Whistle
extends RefCounted
## The player's orders on their way into the run. An order is meant for a tick a little ahead of the playback; the sum of the whole run is made
## again on a worker with it (20 to 60 ms), and Main swaps the new record in if the playback has not passed that tick yet.
## Sim.run gets the island, species and tuning read only: nothing here changes them.

var from := -1                    # the first tick that may differ from the record that plays
var count := 0                    # how many orders the running sum knows

var _task := -1
var _box: Array = [null]


func pending() -> bool:
	return _task >= 0


func start(isl: Island, sp: Species, t: Tuning, live: Live, p_from: int) -> void:
	cancel()
	from = p_from
	count = live.orders.size()
	_box = [null]
	_task = WorkerThreadPool.add_task(_job.bind(isl, sp, t, live.snapshot(), _box), true, "orders")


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


func _job(isl: Island, sp: Species, t: Tuning, live: Live, box: Array) -> void:
	box[0] = Sim.run(isl, sp, t, true, Vector2.INF, -1, Vector2.INF, live)
