class_name RunRecord
extends RefCounted
## The whole story of one release. The view plays this back; it never decides anything.

enum State { WAIT, WALK, DUCK, TUMBLE, EAT, HOME, DEAD, REST }
enum Cause { NONE, EDGE, KNOCKS, BOG, GAZE, HUNGER }
enum Ev { SPAWN, GUST, DUCK, TUMBLE, SETTLE, BOG_IN, BOG_OUT, LOCK, UNLOCK, EAT, FOSSIL, HOME, DEAD, REST, WHISTLE, WARN, BACK }

const CAUSE_NAMES := ["none", "edge", "knocks", "bog", "gaze", "hunger"]
const STRIDE := 8 # x, z, heading, state, sink, health, energy, shine

const HEAVY := 7  # how many it takes to carry a missing piece

var mask := 0
var shape := Vector3.ZERO
var size := PackedInt32Array()
var target := Vector2.ZERO              # where they were pointed
var whistle_tick := -1                 # -1 = never whistled
var whistle_to := Vector2.ZERO
var home := 0                          # how many reached the missing piece
var goal := Vector2.ZERO
var rest := 0                          # how many wait at the place they were pointed to
var fossils := 0                       # bit per fossil touched on the way
var ticks := 0
var fate := PackedByteArray()          # Cause per creature, NONE = got home
var end_tick := PackedInt32Array()
var end_pos := PackedVector2Array()
var deaths := PackedInt32Array([0, 0, 0, 0, 0, 0])
var beat_deaths := 0                   # of those, how many a beat of the island caught on the move (see Live)
var back := 0                          # how many a lump of clay brought back
var live: Live = null                  # the beats and orders it was run with
var energy_left := 0.0                 # mean of those who got home
var events: Array[Dictionary] = []     # {t, ev, who, ...} only when recorded
var frames := PackedFloat32Array()     # ticks * HERD * STRIDE, only when recorded
var gaze := PackedFloat32Array()       # per tick: angle, locked creature or -1, power
var wind_now := PackedFloat32Array()   # per tick: gust strength 0..1


func survival() -> float:
	return float(home) / Tuning.HERD


func build() -> Build:
	return Build.of(mask, Vector3i(shape), size)


## Tick at which the seventh creature arrived and the piece could be lifted, or -1.
func lifted_at() -> int:
	var at: Array[int] = []
	for i in fate.size():
		if fate[i] == 0 and end_pos[i].distance_squared_to(goal) < 3.0: at.append(end_tick[i])
	at.sort()
	return at[HEAVY - 1] if at.size() >= HEAVY else -1


func main_cause() -> int:
	var best := 0
	for c in range(1, 6):
		if deaths[c] > 0 and (best == 0 or deaths[c] > deaths[best]): best = c
	return best


func digest() -> int:
	return hash([home, rest, fossils, ticks, fate, end_tick, end_pos])
