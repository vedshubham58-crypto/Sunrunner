extends Node
## Screenshots of every screen: tests/out/ui_*.png
## xvfb-run -a godot --path . --resolution 540x960 tests/ui_shot.tscn

var main: Node


func _ready() -> void:
	Save.reset()
	Save.shards = 7200
	Save.total = 9100
	Save.best = 2140
	Save.runs = 4
	Save.worlds_done = ["dunes"]  # Crystal Sea is open: shows PLAY and the unlock card
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.go_intro()
	await _wait(60)
	await _shot("intro")
	main.go_menu()
	await _wait(40)
	await _shot("menu")
	main.go_settings()
	await _wait(20)
	await _shot("settings")
	main.go_hangar()
	await _wait(40)
	await _shot("hangar")
	main.go_hangar(1)
	await _wait(20)
	await _shot("hangar_vesper")
	main.go_worlds()
	await _wait(20)
	await _shot("worlds")
	main.start_run()
	await _wait(40)
	await _shot("tut0")
	for x in [-6.0, 6.0]:
		main.run._target_x = x
		await _wait(5)
	await _wait(5)
	await _shot("tut1")
	main.run.hop()
	await _wait(20)
	await _shot("tut2")
	main.run.fire_held = true
	await _wait(25)
	main.run.fire_held = false
	await _wait(5)
	await _shot("tut3")
	await _wait(20)
	await _shot("tut3b")
	main.run.use_flare()
	await _wait(12)
	await _shot("tut3c")
	await _wait(80)
	await _shot("tut4")
	main.run.flare = 1.0
	for f in 150:
		main.run._target_x = lerpf(main.run._target_x, main.run._safe_x, 0.05)
		main.run.fire_held = f > 100
		await get_tree().process_frame
		if main.run.state != "play":
			break
	await _shot("hud")
	if main.run.state == "play":
		main.run._die("sunset")
	await _wait(10)
	await _shot("continue")
	main.screen.queue_free()
	main.screen = null
	main._victory = "dunes"
	main.go_score()
	await _wait(30)
	await _shot("score")
	main.start_run()
	await _wait(30)
	await _shot("fly_again")
	await main.switch_world("crystal", main.go_worlds)
	await _wait(30)
	await _shot("worlds_crystal")
	main.start_run()
	await _wait(60)
	await _shot("hud_crystal")
	main._on_gate(true)
	await _wait(25)
	await _shot("victory_banner")
	main.start_run(false, "", true)
	await _wait(60)
	await _shot("practice")
	main.run.finish()
	main._practice_done()
	await _wait(30)
	await _shot("practice_done")
	main.go_menu()
	await _wait(20)
	await _shot("menu2")
	get_tree().quit()


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(n: String) -> void:
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://tests/out")
	img.save_png("res://tests/out/ui_%s.png" % n)
