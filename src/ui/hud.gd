class_name Hud
extends Control
## All of the interface, drawn in one place. No panels, no boxes: graphite text on the studio, 1920 x 1080 units.
## It decides nothing. The game sets the fields below and listens to the signals.

signal bead_clicked(gene: int)
signal release_pressed
signal button_pressed
signal ghost_clicked(gene: int)
signal speed_pressed
signal skip_pressed
signal leave_answer(leave: bool)
signal hold_changed(on: bool)            # the words Hold still are pressed, and let go
signal animal_clicked(index: int)
signal link_pressed

const TEXT := Color("#2B2B2E")
const CRIMSON := Color("#8E2F33")
const NAMES: Array[String] = ["eyes", "legs", "shell", "fins", "spikes", "antennae"]
const HANDS: Array[String] = ["bead", "release", "button", "hold", "speed", "skip", "ghost", "stay", "leave", "animal", "link"]   # what the pointing hand is shown over
const ATTR: Array[String] = ["speed", "grip", "float", "toughness", "senses"]

var font: Font
var font_medium: Font

# what is shown
const HALO := Color("#E7E3DB")          # paper round the letters: unseen on the backdrop, keeps them readable over land
const HALO_W := 8
var seed_text := ""
var species_name := ""
var generation := 1                     # shown beside the name from the second on
var link := ""                          # a smaller word to the right of the button: on the result, the way to those that got home and back
var pick_animal := Callable()           # (Vector2) -> int: the animal that got home under the cursor on the result, or -1
var show_creator := false
var show_beads := false
var show_attr := false
var pips := PackedInt32Array([0, 0, 0, 0, 0])
var beads: Array[Dictionary] = []       # per gene: {owned, worn, taken}
var bead_colour := Color("2ba39b")
var hint := ""
var clay_line := ""
const CLEAR_Y := 232.0
var show_release := false
var release_label := "Release"
var running := false
var show_hold := false                  # the words "Hold still", bottom centre, while a run can be led
var held := false                       # the herd is held still now
var beat := {}                          # the beat that comes or is on, see Live.beat_at
var hungry := 0                         # how many will starve soon
var show_skip := false                  # the words under the speed, once the outcome is decided
var left := 14
var home := 0                           # how many have arrived at the piece so far
var speed := 1
var lines: Array[String] = []
var lines_alpha := 0.0
var button := ""
var ghosts: Array[Dictionary] = []      # {gene, hulls: Array[PackedVector2Array], taken}
var popups: Array[Dictionary] = []      # {pos, kind, age}
var prompt := false
var tutorial_note := ""
var note: Array[String] = []            # a line or two said during a run (a fossil dug up), shown for a few seconds
var bead_shape := PackedInt32Array([-1, -1, -1, -1, -1, -1])   # per bead: the shape now (0..2) if there is more than one to choose, else -1

var hover := {"kind": "", "id": -1}
var body_cover := Callable()             # (Vector2) -> bool: is the cursor on the creature's body? Ghosts over the body give way to it
var test_mouse := Vector2.INF            # tests that push events without a real window set this
var _creep := 0.0
var _pip_pulse := [0.0, 0.0, 0.0, 0.0, 0.0]
var _pip_last := PackedInt32Array([-1, -1, -1, -1, -1])
var _release_k := 0.0
var _hint_alpha := 0.0
var _hint_shown := ""
var _mouse := Vector2.ZERO
var _note_t := 0.0
var _note_len := 3.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	font = load("res://assets/fonts/DMMono-Regular.ttf")
	font_medium = load("res://assets/fonts/DMMono-Medium.ttf")
	for g in 6:
		beads.append({"owned": false, "worn": false, "taken": false})


## Where the cursor is, for the game to aim by.
func mouse_at() -> Vector2:
	return test_mouse if test_mouse.is_finite() else get_local_mouse_position()


func _size() -> Vector2:
	return get_viewport_rect().size


## Say something at the bottom for a while; it fades in and out.
func say_note(text: Array[String], seconds := 3.0) -> void:
	note = text
	_note_len = seconds
	_note_t = seconds


func clear_note() -> void:
	_note_t = 0.0


# --------------------------------------------------------------------------------------- hit areas

func _bead_pos(g: int) -> Vector2:
	var idx := 0
	var total := 0
	for i in 6:
		if beads[i].owned:
			total += 1
			if i < g:
				idx += 1
	var sz := _size()
	return Vector2(sz.x * 0.5 + (idx - (total - 1) * 0.5) * 58.0, sz.y - 68.0)


func _release_rect() -> Rect2:
	var w := font.get_string_size(release_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
	var sz := _size()
	return Rect2(sz.x - 48.0 - w - 8.0, sz.y - 48.0 - 40.0, w + 16.0, 52.0)


func _button_rect() -> Rect2:
	var w := font.get_string_size(button, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
	var sz := _size()
	return Rect2(sz.x * 0.5 - w * 0.5 - 12.0, sz.y - 82.0, w + 24.0, 56.0)


## The link stands to the right of the button, on the same underline.
func _link_rect() -> Rect2:
	var b := _button_rect()
	var w := font.get_string_size(link, HORIZONTAL_ALIGNMENT_LEFT, -1, LINK_SIZE).x
	return Rect2(b.end.x + 36.0, b.position.y, w + 24.0, b.size.y)


const HOLD := "Hold still"
const COMING: Array[String] = ["A great gust is coming", "The stalker opens its eye", "The bog is swelling"]


func _hold_rect() -> Rect2:
	var w := font.get_string_size(HOLD, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
	var sz := _size()
	return Rect2(sz.x * 0.5 - w * 0.5 - 12.0, sz.y - 82.0, w + 24.0, 56.0)


const LINK_SIZE := 24
const TOP_RIGHT := 46.0                 # distance of the right edge of the top right lines from the screen edge
const SPEED_Y := 120.0                  # baseline of the speed line
const SKIP_Y := 164.0
const SKIP := "Skip to the end"


## The words "Speed 1x" and a little room round them, nothing more.
func _speed_rect() -> Rect2:
	var sz := _size()
	var w := font.get_string_size("Speed 2x", HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	return Rect2(sz.x - TOP_RIGHT - w - 12.0, SPEED_Y - 28.0, w + 24.0, 44.0)


func _skip_rect() -> Rect2:
	var w := font.get_string_size(SKIP, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	return Rect2(_size().x - TOP_RIGHT - w - 12.0, SKIP_Y - 24.0, w + 24.0, 44.0)


func _prompt_rects() -> Array[Rect2]:
	var sz := _size()
	return [Rect2(sz.x * 0.5 - 220.0, sz.y * 0.5 + 10.0, 180.0, 56.0), Rect2(sz.x * 0.5 + 40.0, sz.y * 0.5 + 10.0, 180.0, 56.0)]


func widget_at(p: Vector2) -> Dictionary:
	if prompt:
		var r := _prompt_rects()
		if r[0].has_point(p):
			return {"kind": "stay", "id": 0}
		if r[1].has_point(p):
			return {"kind": "leave", "id": 1}
		return {"kind": "block", "id": 0}
	if show_creator and show_beads:
		for g in 6:
			if beads[g].owned and p.distance_to(_bead_pos(g)) < 22.0:
				return {"kind": "bead", "id": g}
	if show_creator and show_release and _release_rect().has_point(p):
		return {"kind": "release", "id": 0}
	if button != "" and _button_rect().has_point(p):
		return {"kind": "button", "id": 0}
	if link != "" and _link_rect().has_point(p):
		return {"kind": "link", "id": 0}
	if running and show_hold and _hold_rect().has_point(p):
		return {"kind": "hold", "id": 0}
	if running and _speed_rect().has_point(p):
		return {"kind": "speed", "id": 0}
	if running and show_skip and _skip_rect().has_point(p):
		return {"kind": "skip", "id": 0}
	if lines.size() > 0 and button != "" and pick_animal.is_valid():
		var who: int = pick_animal.call(p)
		if who >= 0:
			return {"kind": "animal", "id": who}
	if show_creator:
		for gh in ghosts:
			if gh.taken or gh.gene == 4:
				continue
			if gh.gene != 0 and gh.gene != 2 and body_cover.is_valid() and body_cover.call(p):
				continue
			for h: PackedVector2Array in gh.hulls:
				if h.size() > 2 and Geometry2D.is_point_in_polygon(p, h):
					return {"kind": "ghost", "id": gh.gene}
	return {"kind": "", "id": -1}


func _has_point(point: Vector2) -> bool:
	return widget_at(point).kind != ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var w := widget_at(event.position)
		match w.kind:
			"bead": bead_clicked.emit(w.id)
			"release": release_pressed.emit()
			"button": button_pressed.emit()
			"ghost": ghost_clicked.emit(w.id)
			"speed": speed_pressed.emit()
			"skip": skip_pressed.emit()
			"hold": hold_changed.emit(true)
			"animal": animal_clicked.emit(w.id)
			"link": link_pressed.emit()
			"stay": leave_answer.emit(false)
			"leave": leave_answer.emit(true)
		accept_event()
	elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT and held:
		hold_changed.emit(false)
		accept_event()


# --------------------------------------------------------------------------------------- frame

func _process(delta: float) -> void:
	_creep += delta * 22.0
	_note_t = maxf(_note_t - delta, 0.0)
	_mouse = test_mouse if test_mouse.is_finite() else get_local_mouse_position()
	hover = widget_at(_mouse)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hover.kind in HANDS else Control.CURSOR_ARROW
	for i in 5:
		_pip_pulse[i] = maxf(0.0, _pip_pulse[i] - delta * 3.0)
		if pips.size() > i and pips[i] != _pip_last[i]:
			if _pip_last[i] >= 0:
				_pip_pulse[i] = 1.0
			_pip_last[i] = pips[i]
	_release_k = lerpf(_release_k, 1.0 if hover.kind == "release" else 0.0, 1.0 - exp(-delta * 14.0))
	if hint != "":
		_hint_shown = hint
	_hint_alpha = lerpf(_hint_alpha, 1.0 if hint != "" else 0.0, 1.0 - exp(-delta * 16.0))
	for p in popups:
		p.age += delta
	popups = popups.filter(func(p: Dictionary) -> bool: return p.age < 1.1)
	queue_redraw()


func _text(s: String, pos: Vector2, size: int, col := TEXT, medium := false, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string_outline(font_medium if medium else font, pos, s, align, width, size, HALO_W, Color(HALO, col.a * 0.8))
	draw_string(font_medium if medium else font, pos, s, align, width, size, col)


func _centred(s: String, y: float, size: int, col := TEXT, medium := false) -> void:
	var sz := _size()
	draw_string_outline(font_medium if medium else font, Vector2(0.0, y), s, HORIZONTAL_ALIGNMENT_CENTER, sz.x, size, HALO_W, Color(HALO, col.a * 0.8))
	draw_string(font_medium if medium else font, Vector2(0.0, y), s, HORIZONTAL_ALIGNMENT_CENTER, sz.x, size, col)


func _draw() -> void:
	var sz := _size()
	var faint := Color(TEXT, 0.7)
	if seed_text != "":
		_text(seed_text, Vector2(48, 66), 22, faint)
	if show_creator:
		_draw_ghosts()
		if species_name != "":
			_centred(species_name, sz.y - 175.0, 40, TEXT, true)
			if generation > 1:
				var nw := font_medium.get_string_size(species_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
				_text("Generation %d" % generation, Vector2(sz.x * 0.5 + nw * 0.5 + 24.0, sz.y - 175.0), 22, Color(TEXT, 0.7))
		if show_attr:
			_draw_attributes(sz)
		if show_beads:
			_draw_beads()
		if show_release:
			var r := _release_rect()
			_text(release_label, Vector2(r.position.x + 8.0, r.position.y + 38.0), 34)
			var w := r.size.x - 16.0
			if clay_line != "":
				_text(clay_line, Vector2(sz.x - 48.0 - 600.0, r.position.y - 12.0), 22, TEXT, false, HORIZONTAL_ALIGNMENT_RIGHT, 600.0)
			_underline(Vector2(r.position.x + 8.0, r.position.y + 46.0), w, _release_k)
	if running:
		var r := _speed_rect()
		var right := sz.x - TOP_RIGHT
		_text(("%d alive" % left) if hungry == 0 else "%d alive, %d hungry" % [left, hungry], Vector2(right - 300.0, 60.0), 22, TEXT, false, HORIZONTAL_ALIGNMENT_RIGHT, 300.0)
		var got := "%d of %d home" % [home, Campaign.HEAVY] if home < Campaign.HEAVY else "%d home" % home
		_text(got, Vector2(right - 300.0, 90.0), 22, TEXT, false, HORIZONTAL_ALIGNMENT_RIGHT, 300.0)
		_text("Speed %dx" % speed, Vector2(right - 300.0, SPEED_Y), 22, TEXT, false, HORIZONTAL_ALIGNMENT_RIGHT, 300.0)
		_underline(Vector2(r.position.x + 12.0, SPEED_Y + 6.0), r.size.x - 24.0, 1.0 if hover.kind == "speed" else 0.0)
		if show_skip:
			var sr := _skip_rect()
			_text(SKIP, Vector2(right - 300.0, SKIP_Y), 22, TEXT, false, HORIZONTAL_ALIGNMENT_RIGHT, 300.0)
			_underline(Vector2(sr.position.x + 12.0, SKIP_Y + 6.0), sr.size.x - 24.0, 1.0 if hover.kind == "skip" else 0.0)
	if running and show_hold:
		_draw_hold(sz)
	if lines.size() > 0 and lines_alpha > 0.01:
		var col := Color(TEXT, lines_alpha)
		_centred(lines[0], sz.y - 150.0, 26, col)
		if lines.size() > 1:
			_centred(lines[1], sz.y - 114.0, 22, Color(TEXT, lines_alpha * 0.85))
	if tutorial_note != "":
		_centred(tutorial_note, sz.y - 150.0, 26, TEXT)
	if _note_t > 0.0 and note.size() > 0:
		var na := clampf(minf(_note_t / 0.4, (_note_len - _note_t) / 0.3), 0.0, 1.0)
		_centred(note[0], sz.y - 150.0, 26, Color(TEXT, na))
		if note.size() > 1:
			_centred(note[1], sz.y - 114.0, 22, Color(TEXT, na * 0.85))
	if button != "":
		var r := _button_rect()
		_text(button, Vector2(r.position.x + 12.0, r.position.y + 38.0), 34)
		_underline(Vector2(r.position.x + 12.0, r.position.y + 46.0), r.size.x - 24.0, 1.0 if hover.kind == "button" else 0.0)
	if link != "" and lines_alpha > 0.01:
		var r := _link_rect()
		_text(link, Vector2(r.position.x + 12.0, r.position.y + 38.0), LINK_SIZE, Color(TEXT, lines_alpha))
		_underline(Vector2(r.position.x + 12.0, r.position.y + 46.0), r.size.x - 24.0, 1.0 if hover.kind == "link" else 0.0)
	for p in popups:
		var k: float = p.age / 1.1
		var a := (1.0 - k) if k > 0.5 else 1.0
		Glyphs.draw(self, p.kind, p.pos + Vector2(0, -30.0 * k), 40.0, Color(TEXT, a), 2.5)
	if _hint_alpha > 0.02 and _hint_shown != "":
		# always the same place, under the creature and over its name: the words never run across the body, and the eye learns where to look
		var rows := _hint_shown.split("\n")
		var y := sz.y - 283.0 - 32.0 * (rows.size() - 1)
		for k in rows.size():
			_centred(rows[k], y + 32.0 * k, 26 if k == 0 else 22, Color(TEXT, _hint_alpha * (1.0 if k == 0 else 0.85)))
	if prompt:
		draw_rect(Rect2(Vector2.ZERO, sz), Color(0.906, 0.89, 0.859, 0.78))
		_centred("Leave?", sz.y * 0.5 - 20.0, 40, TEXT, true)
		var rs := _prompt_rects()
		for i in 2:
			var h: bool = hover.kind == ["stay", "leave"][i]
			var label: String = ["Stay", "Leave"][i]
			_text(label, rs[i].position + Vector2(0, 38), 34, TEXT, false, HORIZONTAL_ALIGNMENT_CENTER, rs[i].size.x)
			var cw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
			_underline(rs[i].position + Vector2(rs[i].size.x * 0.5 - cw * 0.5, 46), cw, 1.0 if h else 0.0)


## The words, and the line under them. When a beat comes the line fills up to the moment it is there, then runs out while it lasts:
## the herd should be still while the line is dark.
func _draw_hold(sz: Vector2) -> void:
	var r := _hold_rect()
	var x := r.position.x + 12.0
	var y := r.position.y + 46.0
	var w := r.size.x - 24.0
	var on := not beat.is_empty()
	_text(HOLD, Vector2(x, r.position.y + 38.0), 34, TEXT if on or held else Color(TEXT, 0.75), on or held)
	_underline(Vector2(x, y), w, 1.0 if held or hover.kind == "hold" else 0.0)
	if not on:
		return
	var wide := 420.0
	var part: float = beat.k if not beat.on else 1.0 - float(beat.done)
	var from := Vector2(sz.x * 0.5 - wide * 0.5, sz.y - 104.0)
	draw_line(from, from + Vector2(wide, 0.0), Color(TEXT, 0.18), 6.0)
	draw_line(from, from + Vector2(wide * part, 0.0), CRIMSON if beat.on else TEXT, 6.0)
	if _note_t <= 0.0:
		_centred(COMING[int(beat.kind)] if not beat.on else ("Still" if held else "Hold still!"), sz.y - 122.0, 26, CRIMSON if beat.on and not held else TEXT, true)


## A word's underline: its full width, faint at rest, dark under the cursor (`k` 0 to 1).
func _underline(from: Vector2, width: float, k: float) -> void:
	draw_line(from, from + Vector2(width, 0.0), Color(TEXT, lerpf(0.35, 1.0, k)), 2.0)


func _draw_beads() -> void:
	var owned: Array[int] = []
	for g in 6:
		if beads[g].owned:
			owned.append(g)
	if owned.is_empty():
		return
	# the thread
	var a := _bead_pos(owned[0])
	var b := _bead_pos(owned[-1])
	draw_line(a - Vector2(28, 0), b + Vector2(28, 0), Color(TEXT, 0.25), 1.5)
	for g in owned:
		var c := _bead_pos(g)
		var bead: Dictionary = beads[g]
		var hov: bool = hover.kind == "bead" and hover.id == g
		var r := 13.0 + (2.0 if hov else 0.0)
		if bead.taken:
			draw_arc(c, r, 0.0, TAU, 24, CRIMSON, 2.0, true)
			draw_line(c + Vector2(-5, -5), c + Vector2(5, 5), CRIMSON, 2.0, true)
			draw_line(c + Vector2(-5, 5), c + Vector2(5, -5), CRIMSON, 2.0, true)
		elif bead.worn:
			draw_circle(c, r, bead_colour)
			Glyphs.draw(self, g, c, 15.0, Color(1, 1, 1, 0.95), 1.6)
		else:
			var ring := PackedVector2Array()
			for i in 25:
				ring.append(c + Vector2.from_angle(TAU * i / 24.0) * r)
			Glyphs.dash_poly(self, ring, Color(TEXT, 0.8), _creep * 0.3 if hov else 0.0, 2.0, 4.0, 4.0)
			Glyphs.draw(self, g, c, 15.0, Color(TEXT, 0.6), 1.4)
		_text(str(g + 1), c + Vector2(-20, 38), 22, Color(TEXT, 0.9), false, HORIZONTAL_ALIGNMENT_CENTER, 40.0)
		if bead_shape[g] >= 0:
			for k in 3:                      # three dots under the number: which shape of this part is on
				var dc := c + Vector2((k - 1) * 12.0, 50.0)
				if k == bead_shape[g]:
					draw_circle(dc, 4.0, TEXT)
				else:
					draw_arc(dc, 3.6, 0.0, TAU, 12, Color(TEXT, 0.6), 1.4, true)


func _draw_attributes(sz: Vector2) -> void:
	var items: Array[Dictionary] = []
	var total := 0.0
	for i in 5:
		var w := font.get_string_size(ATTR[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 12.0 + 5.0 * 16.0
		items.append({"w": w})
		total += w + 36.0
	total -= 36.0
	var x := (sz.x - total) * 0.5
	var y := sz.y - 135.0
	for i in 5:
		_text(ATTR[i], Vector2(x, y), 20)
		var px := x + font.get_string_size(ATTR[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 18.0
		var v := pips[i] if pips.size() > i else 0
		for k in 5:
			var c := Vector2(px + k * 16.0, y - 7.0)
			var grow := 1.0 + 0.5 * sin(_pip_pulse[i] * PI) if k == v - 1 or k == v else 1.0
			if k < v:
				draw_circle(c, 5.0 * grow, TEXT)
			else:
				draw_arc(c, 4.5 * grow, 0.0, TAU, 14, Color(TEXT, 0.45), 1.5, true)
		x += float(items[i].w) + 36.0


func _draw_ghosts() -> void:
	for gh in ghosts:
		var hov: bool = hover.kind == "ghost" and hover.id == gh.gene
		var col := CRIMSON if gh.taken else Color(TEXT, 1.0 if hov else 0.7)
		# the smooth outline is what is drawn; the hulls are what the mouse hits (and where the cross of a taken part goes)
		if gh.has("outlines"):
			for o: PackedVector2Array in gh.outlines:
				if o.size() >= 3:
					Glyphs.dash_poly(self, o, col, _creep if hov else 0.0, 2.5, 9.0, 7.0, true, _size().y - CLEAR_Y - 6.0)
		for h: PackedVector2Array in gh.hulls:
			if h.size() < 3:
				continue
			if not gh.has("outlines"):
				Glyphs.dash_poly(self, Glyphs.resample(h, 5.0), col, _creep if hov else 0.0, 2.5, 9.0, 7.0, true, _size().y - CLEAR_Y - 6.0)
			if gh.taken:
				var c := Vector2.ZERO
				for p in h:
					c += p
				c /= h.size()
				draw_line(c + Vector2(-7, -7), c + Vector2(7, 7), col, 2.0, true)
				draw_line(c + Vector2(-7, 7), c + Vector2(7, -7), col, 2.0, true)
