extends Node
## Frame cost through a long run at full graphics. Prints draw calls, objects,
## primitives and the slowest frames (with what happened in them).
## xvfb-run -a godot --path . --resolution 540x960 tests/perf.tscn

func _ready() -> void:
	Save.tutorial_done = true
	Save.graphics = 2
	if OS.get_environment("WORLD") != "":
		Save.world = OS.get_environment("WORLD")
	var run := Run.new()
	add_child(run)
	var pe = load("res://tests/probe_early.gd").new()
	var pl = load("res://tests/probe_late.gd").new()
	pl.early = pe
	add_child(pe)
	add_child(pl)
	if OS.get_environment("NOWARM") == "":
		await run.warm_up()
	run.start()
	run._invuln = 9999.0
	run.hull = 999
	var last := Time.get_ticks_usec()
	var spikes: Array = []
	var proc_sum := 0.0
	var chunks_before := 0
	for f in int(OS.get_environment("FRAMES")) if OS.get_environment("FRAMES") != "" else 2400:
		run.fire_held = f % 30 < 15
		run._target_x = sin(f * 0.02) * 10.0
		run.sun = 1.0
		run._z -= 1.2  # skip ahead faster (like high speed)
		var objs_before := run._objs.size()
		var ch := run.world._chunks.size()
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := now - last
		last = now
		if f > 60:
			proc_sum += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			spikes.append([dt, f, int(run.dist), run._objs.size() - objs_before, run.world._chunks.size() != ch])
		if f % 800 == 0:
			var rs := RenderingServer
			print("d=%5d draws=%4d objs=%4d prims=%7d nodes=%4d lane=%3d bolts=%2d" % [run.dist,
				rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
				rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
				get_tree().get_node_count(), run._objs.size(), run._bolts.size()])
			print("   mem %.1f MB objects %d resources %d video %.1f MB" % [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
				Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
				Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	spikes.sort_custom(func(a, b): return a[0] > b[0])
	var tot := 0
	for s in spikes:
		tot += s[0]
	print("avg ms %.1f  avg process ms %.2f" % [tot / 1000.0 / spikes.size(), proc_sum / spikes.size()])
	for s in spikes.slice(0, 12):
		print("spike %.1f ms frame %d d=%d newobjs=%d newchunk=%s" % [s[0] / 1000.0, s[1], s[2], s[3], s[4]])
	print(run.prof)
	var ss: Array = pl.samples.slice(100)
	ss.sort()
	print("scene process us: median %d  p90 %d  max %d" % [ss[ss.size() / 2], ss[int(ss.size() * 0.9)], ss[-1]])
	get_tree().quit()
