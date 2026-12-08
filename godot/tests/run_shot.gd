extends Node
## Flies a short automatic run and saves screenshots to tests/out/run_*.png.
## xvfb-run -a godot --path . --resolution 540x960 tests/run_shot.tscn  (SHOT=menu|hangar for those views)

var run: Run

func _ready() -> void:
	await get_tree().process_frame
	if OS.get_environment("WORLD") != "":
		Save.world = OS.get_environment("WORLD")
		Save.tutorial_done = true
	run = Run.new()
	add_child(run)
	var which := OS.get_environment("SHOT")
	if which == "menu" or which == "hangar":
		run.show_mode(which)
		for i in 120:
			await get_tree().process_frame
		await _save("run_%s" % which)
		get_tree().quit()
		return
	run.start()
	run.flare = 1.0
	var shots := [158, 215]
	var frames := 220
	if which == "quick":
		shots = [90]
		frames = 92
	for f in frames:
		# simple autopilot: steer towards the nearest shard / away from rocks
		run.fire_held = f > 110
		if f == 150:
			run.hop()
		if f == 200:
			run.use_flare()
		var best_x := run._safe_x
		run._target_x = lerpf(run._target_x, best_x, 0.05)
		await get_tree().process_frame
		if run.state != "play":
			print("ended: ", run.reason, " at ", int(run.dist))
			run.continue_run()
		if f in shots:
			_save("run_%d" % f)
	print("dist ", int(run.dist), " shards ", run.run_shards, " sun ", snappedf(run.sun, 0.01), " fps ", Engine.get_frames_per_second())
	get_tree().quit()


func _save(n: String) -> void:
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://tests/out")
	img.save_png("res://tests/out/%s.png" % n)
