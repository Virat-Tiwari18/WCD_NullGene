class_name Campaign
extends RefCounted
## The five islands. Dials are plain Island.make arguments, so each one can also be typed in as a loose seed.

const HEAVY := RunRecord.HEAVY

const ISLANDS: Array[Dictionary] = [
	{"seed": "53", "wind": 0.85, "water": 0.00, "slope": 0.70, "watcher": false, "clay": 5, "owned": 3, "starter": 3, "doom": Species.LEGS, "taken": 0, "natives": [4, 0], "brings": Species.SHELL},
	{"seed": "148", "wind": 0.00, "water": 0.85, "slope": 0.25, "watcher": false, "clay": 8, "owned": 7, "starter": 7, "doom": Species.SHELL, "taken": 0, "natives": [8, 10], "brings": Species.FINS},
	{"seed": "81", "wind": 0.00, "water": 0.00, "slope": 0.70, "watcher": true, "clay": 10, "owned": 15, "starter": 15, "doom": Species.EYES, "taken": 0, "natives": [34, 0], "brings": Species.ANTENNAE},
	{"seed": "178", "wind": 0.85, "water": 0.55, "slope": 0.55, "watcher": false, "clay": 12, "owned": 47, "starter": 47, "doom": 0, "taken": 0, "natives": [8, 10], "brings": Species.SPIKES},
	{"seed": "72", "wind": 1.00, "water": 0.65, "slope": 0.70, "watcher": true, "clay": 13, "owned": 63, "starter": 55, "doom": 0, "taken": Species.FINS, "natives": [33, 1], "brings": 0},
]


## The row of the loose island (index 5), set by whoever starts one. Same keys as an ISLANDS row, plus "attempt".
static var loose: Dictionary = {}


## The row of island i: ISLANDS[i] for 0..4, the loose island's row for 5. Anything else is clamped.
static func at(i: int) -> Dictionary:
	if i >= Loose.INDEX and not loose.is_empty():
		return loose
	return ISLANDS[clampi(i, 0, ISLANDS.size() - 1)]


static func island(i: int, t: Tuning) -> Island:
	var c := at(i)
	return Island.make(c.seed, c.wind, c.water, c.slope, c.watcher, t)


## Parts the player may wear here: owned, minus what the island has taken.
static func wearable(i: int) -> int:
	return int(at(i).owned) & ~int(at(i).taken)
