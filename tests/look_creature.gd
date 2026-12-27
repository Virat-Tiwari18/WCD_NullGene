extends Node3D
## Windowed capture of creatures. PNGs to .local/shots/creature/.
##   python tools/gpu_run.py --timeout 90 -- res://tests/look_creature.tscn -- mode=lineup
## modes: lineup forms pull press gait
const OUT := "res://.local/shots/creature/"
var studio: Studio
var mode := "lineup"
var tag := ""
var no_shadow := false
var no_tex := false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("mode="): mode = a.get_slice("=", 1)
		elif a.begins_with("tag="): tag = a.get_slice("=", 1) + "_"
		elif a == "noshadow": no_shadow = true
		elif a == "notex": no_tex = true
	get_window().borderless = true
	get_window().size = Vector2i(1920, 1080)
	get_window().position = Vector2i(0, 0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	studio = Studio.new()
	add_child(studio)
	await get_tree().process_frame
	if no_shadow: studio.key.shadow_enabled = false
	await call("_" + mode)
	get_tree().quit()

func snap(name: String) -> void:
	for _i in 4: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + tag + name + ".png"))
	print("saved ", name)

func make(mask: int, seed_text: String, form := Vector3i.ZERO, sizes := PackedInt32Array(), detail := CreatureView.Detail.STAR) -> CreatureView:
	var b := Build.of(mask, form, sizes)
	var v := CreatureView.new()
	add_child(v)
	v.setup(b, Looks.roll(seed_text), detail)
	v.position.y = Studio.TABLE_Y
	if no_tex:
		for m: ShaderMaterial in v.kit.mats.values(): m.set_shader_parameter("tex_clay", null)
	return v

func settle(vs: Array, frames := 30) -> void:
	for f in frames:
		for v: CreatureView in vs:
			v.pose({"dt": 0.016, "time": f * 0.016, "state": RunRecord.State.WAIT})
		await get_tree().process_frame

func _lineup() -> void:
	var masks := [63, 3, 5, 9, 17, 33, 7, 0]
	var vs := []
	for i in masks.size():
		var v := make(masks[i], "s%d" % (i * 7 + 1))
		v.position.x = (i - 3.5) * 2.0
		v.rotation.y = PI - 0.5
		vs.append(v)
		v.look_at_point(Vector3(-4, 1, 6))
	studio.rig.frame(Vector3(0, Studio.TABLE_Y + 0.7, 0), 17.0, 0.0, 14.0, 0.0)
	await settle(vs)
	await snap("lineup")

const FORMS := {
	"long": [Vector4(0, 0.75, 0.36, 1), Vector4(0, 0.25, 0.42, 1), Vector4(0, -0.25, 0.42, 1), Vector4(0.03, -0.75, 0.36, 1)],
	"swan": [Vector4(0.05, 0.45, 0.28, 1), Vector4(0, 0.10, 0.50, 1), Vector4(0.30, -0.40, 0.26, 1), Vector4(0.95, -0.62, 0.30, 1)],
	"tail": [Vector4(0.45, 1.10, 0.13, 1), Vector4(0.0, 0.45, 0.34, 1), Vector4(0, -0.05, 0.50, 1), Vector4(0.05, -0.30, 0.42, 1)],
	"pancake": [Vector4(0, 0.35, 0.26, 1.8), Vector4(0, 0.12, 0.30, 1.9), Vector4(0, -0.12, 0.30, 1.9), Vector4(0, -0.35, 0.26, 1.8)],
	"hump": [Vector4(-0.10, 0.60, 0.30, 1), Vector4(0.35, 0.22, 0.42, 1), Vector4(0.30, -0.22, 0.42, 1), Vector4(-0.12, -0.62, 0.32, 1)],
	"totem": [Vector4(-0.40, 0.04, 0.42, 1), Vector4(0.0, 0.03, 0.40, 1), Vector4(0.42, -0.03, 0.38, 1), Vector4(0.85, -0.08, 0.36, 1)],
}

func _forms() -> void:
	var vs := []
	var names := FORMS.keys()
	for i in names.size():
		var v := make(3 if i % 2 == 0 else 1, "f%d" % i)
		var balls: Array[Vector4] = []
		balls.assign(FORMS[names[i]])
		v.set_form(balls)
		v.position.x = (i - 2.5) * 2.4
		v.rotation.y = PI - 0.6
		vs.append(v)
	studio.rig.frame(Vector3(0, Studio.TABLE_Y + 0.8, 0), 15.0, 0.0, 14.0, 0.0)
	await settle(vs)
	await snap("forms")

func _grain() -> void:
	var vs := []
	var names := FORMS.keys()
	for i in 6:
		var v := make(3, "f%d" % i)
		var balls: Array[Vector4] = []
		balls.assign(FORMS[names[i]])
		v.set_form(balls)
		for m: ShaderMaterial in v.kit.mats.values():
			m.set_shader_parameter("tex_lod", float(i * 2))
		v.position.x = (i - 2.5) * 2.4
		v.rotation.y = PI - 0.6
		vs.append(v)
	studio.rig.frame(Vector3(0, Studio.TABLE_Y + 0.8, 0), 15.0, 0.0, 14.0, 0.0)
	await settle(vs)
	await snap("grain")
