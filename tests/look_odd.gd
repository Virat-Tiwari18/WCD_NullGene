extends Node
## The choice of an oddity: all twelve, three at a time, with pictures, and `picked` once with the right id.
##   python tools/gpu_run.py --timeout 180 -- res://tests/look_odd.tscn
## PNGs to .local/shots/fun/odd_*.png. Headless it only checks the rules (no pictures). Ends with 1 if a check failed.
## After `--`: `strip` also saves six moments of every group on one sheet, `only=2` runs one group.

const OUT := "res://.local/shots/fun/"
const GROUPS := [[Odd.BURST, Odd.STICKY, Odd.RUBBER], [Odd.QUICK, Odd.HOLLOW, Odd.LOUD], [Odd.DULL, Odd.SECOND, Odd.NOSE], [Odd.FAT, Odd.BROOD, Odd.SLEEP]]
const MOMENTS := [[1.25, 2.0], [1.7, 3.55], [3.5, 4.5], [0.9, 2.75]]      # seconds into the loop for the two pictures of each group

var studio: Studio
var looks: Looks
var build: Build
var pictures := true
var strip := false
var only := -1
var failed := 0
var got: Array[int] = []


func _ready() -> void:
	pictures = DisplayServer.get_name() != "headless"
	for arg in OS.get_cmdline_user_args():
		if arg == "strip":
			strip = true
		elif arg.begins_with("only="):
			only = int(arg.get_slice("=", 1))
	if pictures:
		get_window().borderless = true
		get_window().size = Vector2i(1920, 1080)
		get_window().position = Vector2i(0, 0)
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	studio = Studio.new()
	add_child(studio)
	studio.small_things(true)                    # as on the table
	studio.apply_quality()
	looks = Looks.roll("capture")
	build = Build.of(7)
	await frames(3)
	for g in GROUPS.size():
		if only < 0 or only == g:
			await group(g)
	if only < 0:
		await small_screen()
		await calm()
		await keys()
	print("ODD done, %d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
		printerr("FAIL ", what)


func only_picked(id: int) -> bool:
	return got.size() == 1 and got[0] == id


func frames(n := 3) -> void:
	for _i in n:
		await get_tree().process_frame


func make(ids: Array, less := false, balls: Array = []) -> OddPick:
	var p := OddPick.new()
	add_child(p)
	p.manual_time = true
	var options: Array[int] = []
	options.assign(ids)
	p.setup(studio.rig, looks, build, balls, options, less)
	got.clear()
	p.picked.connect(func(id: int) -> void: got.append(id))
	p.begin()
	await get_tree().create_timer(1.3).timeout           # the camera glides over
	await frames(2)
	return p


func run_to(p: OddPick, t: float) -> void:
	while p._t < t - 0.001:
		p.step(minf(1.0 / 30.0, t - p._t))


func advance(p: OddPick, sec: float) -> void:
	var left := sec
	while left > 0.001:
		p.step(minf(1.0 / 30.0, left))
		left -= 1.0 / 30.0


func grab() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func snap(name: String) -> void:
	if not pictures:
		return
	var img := await grab()
	img.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	print("saved ", name, " ", img.get_size())


## Where the middle of the k-th one is on the screen.
func on_screen(p: OddPick, k: int) -> Vector2:
	return get_viewport().get_camera_3d().unproject_position(p.to_global(p._actors[k].at + Vector3(0.0, 0.7, 0.0)))


func point_at(at: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = at
	ev.global_position = at
	get_viewport().push_input(ev, true)
	await frames(1)


func press(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	get_viewport().push_input(ev, true)
	await frames(1)


## After a choice: `picked` once with the right id, nothing left behind.
func finish(p: OddPick, want: int, what: String) -> void:
	p.choose(0)                                  # a second choice must not count
	p.choose(1)
	advance(p, 1.5)
	check(only_picked(want), "%s: picked %s, wanted [%d]" % [what, str(got), want])
	check(not studio.rig.locked, "%s: the camera is left locked" % what)
	p.queue_free()
	await frames(4)
	check(Input.get_current_cursor_shape() == Input.CURSOR_ARROW, "%s: the cursor is not the arrow again" % what)


## The words are on the screen and do not run into each other.
func check_words(p: OddPick, what: String) -> void:
	var sz := get_viewport().get_visible_rect().size
	var boxes: Array[Rect2] = []
	for a in p._actors:
		var w := 0.0
		for l: Label in [a.name_label, a.line_label]:
			var font := l.get_theme_font("font")
			var px := l.get_theme_font_size("font_size")
			for row in l.text.split("\n"):
				w = maxf(w, font.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
		var mid := a.name_label.position.x + a.name_label.size.x * 0.5
		var low := a.line_label.position.y + a.line_label.get_minimum_size().y
		boxes.append(Rect2(mid - w * 0.5, a.name_label.position.y, w, low - a.name_label.position.y))
	for i in boxes.size():
		check(Rect2(Vector2.ZERO, sz).encloses(boxes[i]), "%s: words %d leave the screen %s in %s" % [what, i, str(boxes[i]), str(sz)])
		for j in range(i + 1, boxes.size()):
			check(not boxes[i].intersects(boxes[j]), "%s: words %d and %d overlap" % [what, i, j])


func group(g: int) -> void:
	var ids: Array = GROUPS[g]
	var p := await make(ids)
	var n := "odd_%d_%s" % [g + 1, "_".join(ids.map(func(i: int) -> String: return Odd.ALL[i].name.to_lower().replace(" ", "_")))]
	if strip and pictures:
		var sheet: Image = null
		for i in 8:
			advance(p, 0.37)
			var img := await grab()
			img.convert(Image.FORMAT_RGB8)
			var cut := img.get_region(Rect2i(0, 120, 1920, 680))
			cut.resize(960, 340, Image.INTERPOLATE_LANCZOS)
			if sheet == null:
				sheet = Image.create_empty(1920, 1360, false, Image.FORMAT_RGB8)
			sheet.blit_rect(cut, Rect2i(0, 0, 960, 340), Vector2i((i % 2) * 960, (i / 2) * 340))
		sheet.save_png(ProjectSettings.globalize_path(OUT + "strip_%d.png" % (g + 1)))
		p.queue_free()
		await frames(4)
		p = await make(ids)
	run_to(p, MOMENTS[g][0])
	check_words(p, n)
	await snap(n + "_a")
	run_to(p, MOMENTS[g][1])
	await snap(n + "_b")
	var over := (g + 2) % 3
	await point_at(on_screen(p, over))
	advance(p, 0.22)
	check(p._hover == over, "%s: hover is %d, wanted %d" % [n, p._hover, over])
	await snap(n + "_hover")
	await point_at(Vector2(40, 40))
	advance(p, 0.4)
	check(p._hover == -1, "%s: hover stays on" % n)
	var k := (g + 1) % 3
	p.choose(k)
	advance(p, 0.45)
	check(got.is_empty(), "%s: picked too soon" % n)
	await snap(n + "_leave")
	await finish(p, ids[k], n)


func small_screen() -> void:
	await resize(Vector2i(1280, 720))
	var moulded := [0.05, 0.30, 0.40, 1.0, 0.0, 0.10, 0.55, 1.2, 0.0, -0.10, 0.50, 1.0, 0.05, -0.35, 0.40, 1.0]
	var p := await make([Odd.HOLLOW, Odd.BROOD, Odd.BURST], false, moulded)
	run_to(p, 1.4)
	check_words(p, "1280x720")
	await point_at(on_screen(p, 1))
	advance(p, 0.2)
	await snap("odd_5_1280x720")
	await point_at(Vector2(40, 40))
	await press(KEY_3)
	advance(p, 1.5)
	check(only_picked(Odd.BURST), "key 3 picked %s" % str(got))
	p.queue_free()
	await resize(Vector2i(1920, 1080))


func resize(to: Vector2i) -> void:
	if not pictures:
		return
	get_window().mode = Window.MODE_WINDOWED
	await frames(2)
	get_window().size = to
	await frames(10)
	await get_tree().create_timer(0.8).timeout
	print("window ", get_window().size, " screen units ", get_viewport().get_visible_rect().size)


func calm() -> void:
	var p := await make([Odd.RUBBER, Odd.SECOND, Odd.QUICK], true)
	run_to(p, 1.5)
	check_words(p, "less motion")
	await snap("odd_6_less_motion")
	await finish_calm(p)


func finish_calm(p: OddPick) -> void:
	p.choose(2)
	await finish(p, Odd.QUICK, "less motion")


## Left, right and Enter.
func keys() -> void:
	var p := await make([Odd.DULL, Odd.FAT, Odd.LOUD])
	await press(KEY_ENTER)                       # nothing is chosen yet
	check(p.state == OddPick.S.CHOOSE, "Enter with nothing chosen picked something")
	await press(KEY_RIGHT)
	advance(p, 0.1)
	await press(KEY_LEFT)                        # wraps round to the last
	advance(p, 0.1)
	await press(KEY_ENTER)
	advance(p, 1.5)
	check(only_picked(Odd.LOUD), "arrows and Enter picked %s" % str(got))
	p.queue_free()
	await frames(4)
