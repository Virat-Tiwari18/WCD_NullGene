class_name Glyphs
extends RefCounted
## Small line drawings, 2 px, drawn with draw_* calls. Genes: 0 eye, 1 leg, 2 shell, 3 fin, 4 spike, 5 antenna.
## Causes: wind, drop, eye (gaze), berry. `s` is the size across, centred on `c`.

const WIND := 100
const DROP := 101
const BERRY := 102


static func draw(ci: CanvasItem, kind: int, c: Vector2, s: float, col: Color, w := 2.0) -> void:
	var h := s * 0.5
	match kind:
		0:  # eye
			var pts := PackedVector2Array()
			for i in 17:
				var t := i / 16.0
				pts.append(c + Vector2(lerpf(-h, h, t), -sin(t * PI) * h * 0.55))
			for i in 17:
				var t := 1.0 - i / 16.0
				pts.append(c + Vector2(lerpf(-h, h, t), sin(t * PI) * h * 0.55))
			ci.draw_polyline(pts, col, w, true)
			ci.draw_circle(c, h * 0.26, col)
		1:  # leg: hip, knee, ankle, foot
			ci.draw_polyline(PackedVector2Array([c + Vector2(-h * 0.2, -h), c + Vector2(h * 0.35, -h * 0.1), c + Vector2(-h * 0.1, h * 0.8)]), col, w, true)
			ci.draw_line(c + Vector2(-h * 0.1, h * 0.8), c + Vector2(h * 0.6, h * 0.8), col, w, true)
		2:  # shell
			ci.draw_arc(c + Vector2(0, h * 0.35), h * 0.95, PI, TAU, 20, col, w, true)
			ci.draw_line(c + Vector2(-h * 0.95, h * 0.35), c + Vector2(h * 0.95, h * 0.35), col, w, true)
			ci.draw_arc(c + Vector2(0, h * 0.35), h * 0.5, PI, TAU, 12, col, w * 0.7, true)
		3:  # fin
			var pts := PackedVector2Array([c + Vector2(-h * 0.8, h * 0.7), c + Vector2(-h * 0.2, -h * 0.6), c + Vector2(h * 0.6, -h * 0.9), c + Vector2(h * 0.2, h * 0.1), c + Vector2(-h * 0.8, h * 0.7)])
			ci.draw_polyline(pts, col, w, true)
		4:  # spikes
			for i in 3:
				var x := (i - 1) * h * 0.65
				ci.draw_polyline(PackedVector2Array([c + Vector2(x - h * 0.28, h * 0.8), c + Vector2(x, -h * 0.8), c + Vector2(x + h * 0.28, h * 0.8)]), col, w * 0.85, true)
		5:  # antennae
			for sx in [-1.0, 1.0]:
				ci.draw_line(c + Vector2(sx * h * 0.2, h * 0.9), c + Vector2(sx * h * 0.65, -h * 0.5), col, w, true)
				ci.draw_circle(c + Vector2(sx * h * 0.65, -h * 0.65), h * 0.2, col)
		WIND:
			for i in 3:
				var y := (i - 1) * h * 0.55
				ci.draw_line(c + Vector2(-h, y), c + Vector2(h * 0.4 - i * h * 0.1, y), col, w, true)
				ci.draw_arc(c + Vector2(h * 0.4 - i * h * 0.1, y - h * 0.22), h * 0.22, PI * 0.5, PI * 2.1, 10, col, w, true)
		DROP:
			var pts := PackedVector2Array([c + Vector2(0, -h)])
			for i in 21:
				var a := lerpf(-0.9, PI + 0.9, i / 20.0)
				pts.append(c + Vector2(0, h * 0.28) + Vector2(cos(a), sin(a)) * h * 0.66)
			pts.append(c + Vector2(0, -h))
			ci.draw_polyline(pts, col, w, true)
		BERRY:
			ci.draw_arc(c + Vector2(0, h * 0.15), h * 0.7, 0.0, TAU, 20, col, w, true)
			ci.draw_line(c + Vector2(0, -h * 0.55), c + Vector2(h * 0.35, -h * 0.95), col, w, true)


## A closed outline drawn as dashes: `dash` on, `gap` off, shifted by `offset` so it can creep.
static func dash_poly(ci: CanvasItem, pts: PackedVector2Array, col: Color, offset := 0.0, w := 2.5, dash := 9.0, gap := 7.0, closed := true, clip_y := INF) -> void:
	var n := pts.size()
	if n < 2:
		return
	var period := dash + gap
	var run := -offset
	var count := n if closed else n - 1
	for i in count:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var len := a.distance_to(b)
		if len < 0.001:
			continue
		var dir := (b - a) / len
		var pos := 0.0
		while pos < len:
			var ph := fposmod(run + pos, period)
			if ph < dash:
				var e := minf(len, pos + (dash - ph))
				var p0 := a + dir * pos
				var p1 := a + dir * e
				if p0.y > clip_y and p1.y > clip_y:
					pass
				else:
					if p0.y > clip_y:
						p0 = p0.lerp(p1, (p0.y - clip_y) / (p0.y - p1.y))
					elif p1.y > clip_y:
						p1 = p0.lerp(p1, (clip_y - p0.y) / (p1.y - p0.y))
					ci.draw_line(p0, p1, col, w, true)
				pos = maxf(e, pos + 0.01)
			else:
				pos += maxf(period - ph, 0.01)
		run += len


## A closed hull spread evenly, so dashes do not bunch at the corners.
static func resample(pts: PackedVector2Array, step := 6.0) -> PackedVector2Array:
	var n := pts.size()
	if n < 3:
		return pts
	var out := PackedVector2Array()
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var len := a.distance_to(b)
		var k := maxi(1, int(len / step))
		for j in k:
			out.append(a.lerp(b, float(j) / k))
	return out
