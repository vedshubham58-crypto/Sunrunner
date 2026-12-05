extends Node
## Renders the Ember-7 on a transparent background for the app icon (tools/make_icon.py
## puts the sunset behind it). xvfb-run -a godot --path . tests/icon_shot.tscn

func _ready() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(864, 864)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#ffb08a")
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 150, 0)
	key.light_color = Color("#ffc890")
	key.light_energy = 1.1
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, -30, 0)
	rim.light_color = Color("#9fb4ff")
	rim.light_energy = 0.7
	vp.add_child(rim)
	var ship := Ships.build("ember")
	ship.rotation = Vector3(0.25, 0.55, -0.32)
	vp.add_child(ship)
	var cam := Camera3D.new()
	cam.fov = 30
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 7.5, 13.5), Vector3(0, -0.3, -0.4))
	for i in 10:
		await get_tree().process_frame
	vp.get_texture().get_image().save_png("res://tests/out/icon_fg_raw.png")
	get_tree().quit()
