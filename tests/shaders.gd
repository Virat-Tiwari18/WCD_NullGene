extends SceneTree
# Headless Godot still parses and type-checks shaders, so typos are caught without the GPU.
func _init() -> void:
	var bad := 0
	for f in DirAccess.get_files_at("res://src/creature/shaders"):
		if not f.ends_with(".gdshader"): continue
		var s: Shader = load("res://src/creature/shaders/" + f)
		var n := s.get_shader_uniform_list().size() if s else 0
		print("%-22s uniforms %d %s" % [f, n, "ok" if n > 0 else "FAILED"])
		if n == 0: bad += 1
	print("SHADERS ", "ok" if bad == 0 else "FAILED %d" % bad)
	quit(bad)
