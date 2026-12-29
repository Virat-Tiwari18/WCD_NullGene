extends "res://tests/look_creature.gd"
## Where the legs meet the body, on short and long legs with a marked belly. PNG to .local/shots/creature/.
##   python tools/gpu_run.py --timeout 60 -- res://tests/look_joins.tscn
func _lineup() -> void:
	studio.close_up()
	var vs := []
	var s := 1000
	var i := 0
	while i < 8:
		s += 1
		var l := Looks.roll(str(s))
		var short := i % 4 < 2
		if l.pattern != (3 if i < 6 else 2) or (l.leg_long < 0.9) != short: continue
		var v := make(3, str(s))
		v.position.x = (i % 4 - 1.5) * 1.6
		v.position.z = -0.9 + 1.7 * (i / 4)
		v.rotation.y = PI - 0.5
		vs.append(v)
		print(i, " seed ", s, " long ", l.leg_long, " thick ", l.leg_thick)
		i += 1
	studio.rig.frame(Vector3(0, Studio.TABLE_Y + 0.45, 0.0), 6.6, 0.0, 28.0, 0.0)
	await settle(vs)
	await snap("seam")
