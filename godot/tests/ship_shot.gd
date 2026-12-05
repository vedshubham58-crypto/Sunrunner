extends SceneTree
## Renders all six crafts in a grid to tests/out/ships.png (needs a display, e.g. xvfb-run).

func _init() -> void:
	var root3 := Node3D.new()
	root.add_child(root3)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#151a33")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#6a74a0")
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	root3.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 30, 0)
	sun.light_energy = 1.6
	sun.light_color = Color("#ffd7a8")
	root3.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 200, 0)
	rim.light_energy = 0.8
	rim.light_color = Color("#7aa8ff")
	root3.add_child(rim)
	for i in Ships.LIST.size():
		var c := Ships.build(Ships.LIST[i].id)
		c.position = Vector3((i % 3 - 1) * 9.5, 0, (i / 3) * 9.0 - 4.5)
		c.rotation.y = -2.55 + PI
		root3.add_child(c)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 22, 18)
	cam.fov = 40
	root3.add_child(cam)
	cam.look_at_from_position(cam.position, Vector3(0, 0, 0))
	await process_frame
	for i in 8:
		await process_frame
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://tests/out")
	img.save_png("res://tests/out/ships.png")
	quit()
