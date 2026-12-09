extends Node
## Records one shot of the in-game intro with Movie Maker (see tools/make_intro.sh).
## SHOT=night|dunes|action|gate|crystal|finale  FRAMES=n
## godot --path . --resolution 540x960 --fixed-fps 30 --write-movie out.avi tests/intro_rec.tscn

var run: Run

func _ready() -> void:
	var shot := OS.get_environment("SHOT")
	var frames := int(OS.get_environment("FRAMES")) if OS.get_environment("FRAMES") != "" else 180
	Save.tutorial_done = true
	Save.graphics = 2
	Save.world = "crystal" if shot == "crystal" else "dunes"
	Save.ship = "ember"
	run = Run.new()
	add_child(run)
	await run.warm_up()
	Audio.music("")
	match shot:
		"night", "finale":
			run.show_mode("menu")
			for f in frames:
				run.world.set_sun(0.0 if shot == "night" else 1.0)
				await get_tree().process_frame
		_:
			run.start()
			run.flare = 0.6
			if shot == "gate":
				run.next_gate = 300.0
			if shot == "action":
				run.flare = 1.0
				run._add_barrier(150.0, 0.5, true)
				run._add_drones(250.0, 1.0)
			for f in frames:
				run._invuln = 99.0
				run.hull = maxi(run.hull, 1)
				run.sun = 1.0
				run._target_x = lerpf(run._target_x, run._safe_x, 0.05)
				_clear_path()
				if shot == "action":
					run.fire_held = f > 110
					for o in run._objs:
						if o.kind == "barrier" and o.full and o.z - run.dist < 16.0 and run.flare_t <= 0.0:
							run.flare = 1.0
							run.use_flare()
				else:
					run.fire_held = f % 50 < 20
				await get_tree().process_frame
	get_tree().quit()


## Cinematic: no flying through rock pillars in the recorded shots.
func _clear_path() -> void:
	for o in run._objs.duplicate():
		if o.kind == "rock" and o.z - run.dist < 45.0 and o.z - run.dist > -5.0 and absf(o.x - run._x) < o.r + 3.5:
			o.node.visible = false
			o.node.position.y = -999.0
			run._objs.erase(o)
