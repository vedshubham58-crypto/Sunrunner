extends Node
## CPU cost per frame at high speed (headless): godot --headless --path . tests/perf.tscn

func _ready() -> void:
	Save.tutorial_done = true
	var run := Run.new()
	add_child(run)
	run.start()
	run._invuln = 9999.0
	run.hull = 999
	var t0 := Time.get_ticks_usec()
	var worst := 0
	var last := t0
	var n := 0
	for f in 1500:
		run.fire_held = f % 30 < 15
		run._target_x = sin(f * 0.02) * 10.0
		run.sun = 1.0
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		if f > 300:
			worst = maxi(worst, now - last)
			n += 1
		last = now
	print("dist ", int(run.dist), " speed ", int(run.speed), " objs ", run._objs.size(), " nodes ", get_tree().get_node_count())
	print("avg frame us ", (last - t0) / 1500, " worst us ", worst)
	get_tree().quit()
