extends "res://tests/old/look_win.gd"
## The skip words over a run, the settings column and the list of controls, to .local/shots/win/ (not tracked).
##   python tools/gpu_run.py --timeout 120 -- res://tests/old/look_qol.tscn


func _game() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.save_path = SAVE
	main.settings_path = CFG
	main.species_seed_override = "4021"
	main.fullscreen_apply = false
	add_child(main)
	await wait(1.0)
	main.game.done = 2
	main.start_island(2)
	await wait(2.0)
	main._open_settings()
	await wait(0.3)
	await snap("qol_settings")
	main.settings.show_help(true)
	await wait(0.3)
	await snap("qol_controls")
	main.settings.close()
	main.creator.press(3)
	await wait(1.5)
	main.do_release()
	main.run.speed_mult = 4
	while main.state == Main.S.RUN and not main.hud.show_skip:
		await get_tree().process_frame
	await motion(main.hud._skip_rect().get_center())
	await snap("qol_skip")
	main.skip_run()
	await wait(4.0)
	await snap("qol_result")
