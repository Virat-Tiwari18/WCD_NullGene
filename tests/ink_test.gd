extends SceneTree
## Every word in the game can be read: the colours reach the contrast whatever is behind the paper, and nobody writes words past Ink.
##   godot --headless --path . --script res://tests/ink_test.gd

const LEGACY: Array[String] = ["hud.gd", "odd_pick.gd"]      # the herd game, not shipped
var _bad := 0


func ok(what: bool, name: String) -> void:
	print("PASS  " if what else "FAIL  ", name)
	if not what: _bad += 1


func _init() -> void:
	for back: Color in [Color.BLACK, Color.WHITE, Color("#8c1626"), Color("#2b7de0"), Color("#e9b51d"), Color("#123a4a")]:
		var paper := back.lerp(Ink.PAPER, Ink.PLATE)
		for c: Color in [Ink.INK, Ink.SOFT, Ink.WARM]:
			ok(Ink.contrast(c, paper) >= Ink.RATIO, "#%s on paper over #%s: %.1f" % [c.to_html(false), back.to_html(false), Ink.contrast(c, paper)])
	for c: Color in [Ink.INK, Ink.WARM]: ok(Ink.contrast(Ink.PAPER, c) >= Ink.RATIO, "paper on #%s: %.1f" % [c.to_html(false), Ink.contrast(Ink.PAPER, c)])
	# nobody else draws letters or colours them
	var bad: Array[String] = []
	var write := RegEx.create_from_string("draw_string|draw_char|\"font_color\"|\"font_size\"")
	for dir: String in ["res://src/wild", "res://src/ui", "res://src/planet", "res://src/look"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd") or f == "ink.gd" or f in LEGACY: continue
			var n := 0
			for line in FileAccess.get_file_as_string(dir + "/" + f).split("\n"):
				n += 1
				if write.search(line): bad.append("%s:%d" % [f, n])
	ok(bad.is_empty(), "all words are written by Ink %s" % str(bad))
	# no size below the smallest, at 1080 lines
	var small: Array[String] = []
	var size := RegEx.create_from_string("(?:Ink\\.(?:write|keyed)\\(.*roundi\\((\\d+)(?:\\.0)? \\*|Ink\\.dress\\([^,]+(?:\\(\\))?, (\\d+)|_SIZE := (\\d+))")
	for dir: String in ["res://src/wild", "res://src/ui"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd") or f in LEGACY: continue
			for m in size.search_all(FileAccess.get_file_as_string(dir + "/" + f)):
				var px := int(m.get_string(1) + m.get_string(2) + m.get_string(3))
				if px < Ink.SMALLEST: small.append("%s: %d" % [f, px])
	ok(small.is_empty(), "nothing smaller than %d %s" % [Ink.SMALLEST, str(small)])
	ok(Ink.caps("WASD  to walk.   Mouse  to look around.") == "[WASD] to walk.   [Mouse] to look around." and Ink.caps("Go home.") == "Go home.", "keys are found in hints")
	print("%d fails" % _bad)
	quit(_bad)
