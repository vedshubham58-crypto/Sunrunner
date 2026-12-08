extends Node
## Main menu in the world given by WORLD (default crystal): tests/out/menu_<world>.png
func _ready() -> void:
	var w := OS.get_environment("WORLD")
	Save.world = w if w != "" else "crystal"
	Save.intro_seen = true
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	for i in 400:
		await get_tree().process_frame
		if i == 2:
			get_viewport().get_texture().get_image().save_png("res://tests/out/loading.png")
		if main.screen != null and i > 150:
			break
	for i in 60:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://tests/out/menu_%s.png" % Save.world)
	get_tree().quit()
