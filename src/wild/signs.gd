class_name Signs
extends RefCounted
## The little pictures that stand where sentences used to stand: berries, hearts, a nest, eggs, faces, a tick, and what a place for a nest is
## good for. Everything is drawn flat round `at`, about `r` high to each side.

const LEAF := Color("#5f8f3e")
const BERRY := Color("#d8473a")
const HEART := Color("#e9756b")
const REED := Color("#a8743f")
const WARMTH := Color("#e58a2b")
const STONE := Color("#8a8078")


static func oval(on: CanvasItem, at: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 32: pts.append(at + Vector2(cos(TAU * i / 32.0) * rx, sin(TAU * i / 32.0) * ry))
	on.draw_colored_polygon(pts, col)


static func egg_line(at: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 37:
		var a := TAU * i / 36.0
		pts.append(at + Vector2(cos(a) * r * (0.76 + 0.10 * sin(a)), sin(a) * r))
	return pts


static func egg(on: CanvasItem, at: Vector2, r: float, clay: Color, a := 1.0) -> void:
	var pts := egg_line(at, r)
	on.draw_colored_polygon(pts.slice(0, 36), Color(clay.lerp(Color("#fbedd1"), 0.5), a))
	for q: Vector3 in [Vector3(-0.25, 0.2, 0.17), Vector3(0.28, -0.25, 0.13), Vector3(0.18, 0.5, 0.1)]: on.draw_circle(at + Vector2(q.x, q.y) * r, q.z * r, Color(clay, a), true, -1.0, true)
	on.draw_polyline(pts, Color(Ink.INK, a), maxf(r * 0.09, 1.5), true)


## The egg at the far end: only a dashed line.
static func far_egg(on: CanvasItem, at: Vector2, r: float, a := 1.0) -> void:
	for i in 9:
		var pts := PackedVector2Array()
		for j in 5:
			var t := TAU * (i + j * 0.155) / 9.0
			pts.append(at + Vector2(cos(t) * r * (0.76 + 0.10 * sin(t)), sin(t) * r))
		on.draw_polyline(pts, Color(Ink.INK, 0.72 * a), maxf(r * 0.075, 1.4), true)


static func heart(on: CanvasItem, at: Vector2, r: float, full := 1.0, a := 1.0) -> void:
	var pts := PackedVector2Array()
	for i in 40:
		var t := TAU * i / 40.0
		pts.append(at + Vector2(16.0 * pow(sin(t), 3.0), -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)) - 2.5) / 16.0 * r)
	on.draw_colored_polygon(pts, Color(HEART.lerp(Ink.PAPER, 0.72), a))
	if full >= 0.99: on.draw_colored_polygon(pts, Color(HEART, a))
	elif full > 0.04:
		var top := at.y + r * (0.92 - 1.84 * full)
		for piece in Geometry2D.intersect_polygons(pts, PackedVector2Array([Vector2(at.x - r * 2.0, top), Vector2(at.x + r * 2.0, top), at + Vector2(r, r) * 2.0, at + Vector2(-r, r) * 2.0])):
			on.draw_colored_polygon(piece, Color(HEART, a))
	pts.append(pts[0])
	on.draw_polyline(pts, Color(Ink.INK, 0.75 * a), maxf(r * 0.09, 1.4), true)


static func berries(on: CanvasItem, at: Vector2, r: float, a := 1.0) -> void:
	for q: Vector3 in [Vector3(-0.45, 0.35, 0.5), Vector3(0.45, 0.35, 0.5), Vector3(0.0, 0.05, 0.6)]: on.draw_circle(at + Vector2(q.x, q.y) * r, q.z * r, Color(LEAF, a), true, -1.0, true)
	for q: Vector2 in [Vector2(-0.38, 0.12), Vector2(0.36, 0.28), Vector2(0.06, -0.42)]:
		on.draw_circle(at + q * r, r * 0.29, Color(Ink.INK, a), true, -1.0, true)
		on.draw_circle(at + q * r, r * 0.23, Color(BERRY, a), true, -1.0, true)
		on.draw_circle(at + q * r + Vector2(-0.07, -0.08) * r, r * 0.06, Color(1, 1, 1, 0.8 * a), true, -1.0, true)


static func nest(on: CanvasItem, at: Vector2, r: float, a := 1.0) -> void:
	var pts := PackedVector2Array()
	for i in 41: pts.append(at + Vector2(cos(TAU * i / 40.0) * r * 0.92, sin(TAU * i / 40.0) * r * 0.42 + r * 0.15))
	on.draw_polyline(pts, Color(Ink.INK, a), r * 0.44, true)
	on.draw_polyline(pts, Color(REED, a), r * 0.32, true)
	for i in 12:
		var t := TAU * i / 12.0
		var q := at + Vector2(cos(t) * r * 0.92, sin(t) * r * 0.42 + r * 0.15)
		on.draw_line(q + Vector2(-0.09, -0.11) * r, q + Vector2(0.09, 0.11) * r, Color(REED.lightened(0.45), a), maxf(r * 0.07, 1.2), true)


## Somebody's face. teeth: one that bites.
static func face(on: CanvasItem, at: Vector2, r: float, clay: Color, a := 1.0, teeth := false) -> void:
	on.draw_circle(at, r, Color(Ink.INK, a), true, -1.0, true)
	on.draw_circle(at, r * 0.92, Color(clay, a), true, -1.0, true)
	for s: float in [-1.0, 1.0]:
		var e := at + Vector2(0.40 * s, -0.52) * r
		on.draw_circle(e, r * 0.40, Color(Ink.INK, a), true, -1.0, true)
		on.draw_circle(e, r * 0.34, Color(1, 1, 1, a), true, -1.0, true)
		on.draw_circle(e + Vector2(0.04 * -s, 0.05) * r, r * 0.16, Color(Ink.INK, a), true, -1.0, true)
	var m := PackedVector2Array()
	for i in 9: m.append(at + Vector2(lerpf(-0.5, 0.5, i / 8.0), 0.28 + (0.20 if not teeth else 0.05) * sin(PI * i / 8.0)) * r)
	on.draw_polyline(m, Color(Ink.INK, a), maxf(r * 0.10, 1.4), true)
	if teeth:
		for x: float in [-0.32, 0.0, 0.32]:
			on.draw_colored_polygon(PackedVector2Array([at + Vector2(x - 0.12, 0.30) * r, at + Vector2(x + 0.12, 0.30) * r, at + Vector2(x, 0.60) * r]), Color(1, 1, 1, a))
			on.draw_polyline(PackedVector2Array([at + Vector2(x - 0.12, 0.30) * r, at + Vector2(x, 0.60) * r, at + Vector2(x + 0.12, 0.30) * r]), Color(Ink.INK, a), maxf(r * 0.06, 1.2), true)


static func tick(on: CanvasItem, at: Vector2, r: float, a := 1.0) -> void:
	on.draw_circle(at, r, Color(LEAF, a), true, -1.0, true)
	on.draw_polyline(PackedVector2Array([at + Vector2(-0.45, 0.02) * r, at + Vector2(-0.10, 0.38) * r, at + Vector2(0.48, -0.34) * r]), Color(Ink.PAPER, a), r * 0.20, true)


## What a place for a nest is good for: more hearts, nobody gets eaten there, the young grow up fast.
static func site(on: CanvasItem, at: Vector2, r: float, kind: int, clay: Color, beat := 0.0, a := 1.0) -> void:
	match kind:
		WildSim.Site.BERRIES:
			heart(on, at + Vector2(-0.18, 0.12) * r, r * 0.72, 1.0, a)
			var p := at + Vector2(0.66, -0.52) * r
			on.draw_line(p - Vector2(0.28 * r, 0), p + Vector2(0.28 * r, 0), Color(Ink.INK, a), r * 0.15, true)
			on.draw_line(p - Vector2(0, 0.28 * r), p + Vector2(0, 0.28 * r), Color(Ink.INK, a), r * 0.15, true)
		WildSim.Site.SHELTER:
			face(on, at + Vector2(0, 0.38) * r, r * 0.42, clay, a)
			var roof := PackedVector2Array([at + Vector2(-0.88, 0.72) * r, at + Vector2(-0.74, -0.15) * r, at + Vector2(0.0, -0.82) * r, at + Vector2(0.74, -0.15) * r, at + Vector2(0.88, 0.72) * r])
			on.draw_polyline(roof, Color(Ink.INK, a), r * 0.30, true)
			on.draw_polyline(roof, Color(STONE, a), r * 0.19, true)
		WildSim.Site.WARM:
			egg(on, at + Vector2(0, 0.28) * r, r * 0.55, clay, a)
			for i in 3:
				var pts := PackedVector2Array()
				for j in 9:
					var u := j / 8.0
					pts.append(at + Vector2((i - 1) * 0.48 + 0.09 * sin(u * 6.0 + beat * 4.0), -0.36 - 0.52 * u) * r)
				on.draw_polyline(pts, Color(WARMTH, a), r * 0.13, true)


## A piece of paper that hangs over somebody and points down at it with three little circles, or with a tip.
static func bubble(on: CanvasItem, foot: Vector2, wide: float, high: float, k: float, a := 1.0, thought := true) -> Vector2:
	var mid := foot - Vector2(0.0, high * 0.5 + (44.0 if thought else 20.0) * k)
	if thought:
		on.draw_circle(foot - Vector2(4.0, 6.0) * k, 6.0 * k, Color(Ink.PAPER, a), true, -1.0, true)
		on.draw_circle(foot - Vector2(-3.0, 24.0) * k, 10.0 * k, Color(Ink.PAPER, a), true, -1.0, true)
	else: on.draw_colored_polygon(PackedVector2Array([foot, foot + Vector2(-13.0, -24.0) * k, foot + Vector2(13.0, -24.0) * k]), Color(Ink.PAPER, a))
	Ink.plate(on, Rect2(mid - Vector2(wide, high) * 0.5, Vector2(wide, high)), a, Ink.PAPER, high * 0.5 if thought else 22.0 * k)
	return mid
