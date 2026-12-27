class_name PartToken
extends RefCounted
## A part on its own, in the species' clay: the gift hung over a new piece, and the parts set down on the table in the ending.
## Origin at the middle of the part's underside, +Y up, about 0.3 m tall at scale 1.

const SHADERS := "res://src/creature/shaders/"
static var _tex: Texture2D


static func material(base: Color, second: Color) -> ShaderMaterial:
	if _tex == null:
		_tex = load("res://assets/textures/tex_clay.png")
	var m := ShaderMaterial.new()
	m.shader = load(SHADERS + "clay_part.gdshader")
	m.set_shader_parameter("tex_clay", _tex)
	m.set_shader_parameter("base_colour", base)
	m.set_shader_parameter("second_colour", second)
	m.set_shader_parameter("dent", 0.6)
	return m


static func _mi(mesh: Mesh, mat: Material, pos := Vector3.ZERO, scale := 1.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.scale = Vector3.ONE * scale
	return m


## gene: 0 eyes, 1 legs, 2 shell, 3 fins, 4 spikes, 5 antennae (CreatureView constants).
static func make(gene: int, looks: Looks) -> Node3D:
	var root := Node3D.new()
	root.name = "Token%d" % gene
	var mat := material(looks.base, looks.second)
	var second := material(looks.second, looks.base)
	match gene:
		CreatureView.EYES:
			var white := StandardMaterial3D.new()
			white.albedo_color = Color(0.97, 0.95, 0.90)
			white.roughness = 0.5
			var dark := StandardMaterial3D.new()
			dark.albedo_color = Color(0.09, 0.08, 0.09)
			dark.roughness = 0.35
			var s := SphereMesh.new()
			s.radius = 0.15
			s.height = 0.30
			root.add_child(_mi(s, white, Vector3(0, 0.15, 0)))
			var p := SphereMesh.new()
			p.radius = 0.075
			p.height = 0.15
			root.add_child(_mi(p, dark, Vector3(0, 0.17, -0.105)))
		CreatureView.LEGS:
			var foot := SpeciesKit.part_mesh(looks.part_file(1))
			var f := _mi(foot, mat, Vector3(0, 0.0, 0), 1.3)
			f.position.y = 0.2
			root.add_child(f)
			var tube := CapsuleMesh.new()
			tube.radius = 0.075
			tube.height = 0.5
			var leg := _mi(tube, mat, Vector3(0.02, 0.42, 0))
			leg.rotation_degrees.z = -12.0
			root.add_child(leg)
		CreatureView.SHELL:
			var h := SphereMesh.new()
			h.radius = 0.3
			h.height = 0.6
			h.is_hemisphere = true
			root.add_child(_mi(h, second, Vector3.ZERO))
		CreatureView.FINS:
			var f := _mi(SpeciesKit.part_mesh(looks.part_file(3)), mat, Vector3.ZERO, 0.8)
			f.rotation_degrees.z = 90.0
			f.position.y = 0.3
			root.add_child(f)
		CreatureView.SPIKES:
			var mesh := SpeciesKit.part_mesh(looks.part_file(4))
			for k in 3:
				var a := TAU * k / 3.0
				var s := _mi(mesh, second, Vector3(cos(a) * 0.1, 0.0, sin(a) * 0.1), 1.5 if k == 0 else 1.15)
				s.rotation = Vector3(sin(a) * 0.35, 0.0, -cos(a) * 0.35)
				root.add_child(s)
		CreatureView.ANTENNAE:
			var tube := CylinderMesh.new()
			tube.top_radius = 0.03
			tube.bottom_radius = 0.05
			tube.height = 0.42
			root.add_child(_mi(tube, mat, Vector3(0, 0.21, 0)))
			root.add_child(_mi(SpeciesKit.part_mesh(looks.part_file(5)), mat, Vector3(0, 0.46, 0), 1.6))
	for c in root.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return root


## "eyes", "legs" ... for a gene index.
static func name_of(gene: int) -> String:
	return ["eyes", "legs", "shell", "fins", "spikes", "antennae"][clampi(gene, 0, 5)]
