class_name Ships
## The six crafts, built from code (outlines + simple parts), with weapons.
## Forward is -z. Engines' back ends are kept in meta "engines" (for thruster glows)
## and gun muzzles in meta "guns" (where cannon bolts start).

const LIST := [
	{"id": "ember", "name": "EMBER-7", "cls": "Pathfinder", "rarity": "STARTER", "price": 0,
		"blurb": "Haven's trusty runner. Balanced and easy to fly.", "stats": [3, 3, 3, 2],
		"pal": {"primary": "#4a5368", "secondary": "#b9c0cf", "accent": "#ff7a2e", "glow": "#8ff8ff"}},
	{"id": "vesper", "name": "VESPER", "cls": "Interceptor", "rarity": "RARE", "price": 6000,
		"blurb": "Forward-swept wings. Turns faster than anything in the fleet.", "stats": [4, 5, 2, 2],
		"pal": {"primary": "#c9cfda", "secondary": "#2b3142", "accent": "#18d6c6", "glow": "#9ffff4", "metal": 0.3, "rough": 0.5, "glass": "#06343a"}},
	{"id": "nomad", "name": "NOMAD", "cls": "Dune Hauler", "rarity": "RARE", "price": 9000,
		"blurb": "Huge solar sail. Drinks sunlight, so the sunset chases slower.", "stats": [2, 2, 5, 4],
		"pal": {"primary": "#c6a074", "secondary": "#7a3f22", "accent": "#ffb347", "glow": "#ffd59a", "metal": 0.25, "rough": 0.55}},
	{"id": "halcyon", "name": "HALCYON", "cls": "Racer", "rarity": "EPIC", "price": 15000,
		"blurb": "Box-wing racer. Built for speed and long Sunbeam combos.", "stats": [5, 4, 3, 2],
		"pal": {"primary": "#1d3f9a", "secondary": "#f2f4f8", "accent": "#ffc845", "glow": "#b8d8ff"}},
	{"id": "wraith", "name": "WRAITH", "cls": "Stealth Wing", "rarity": "EPIC", "price": 22000,
		"blurb": "Faceted flying wing. Flare Dash recharges twice as fast.", "stats": [4, 3, 2, 5],
		"pal": {"primary": "#1b1c22", "secondary": "#2c2e36", "accent": "#ff3150", "glow": "#ff5a6e", "metal": 0.5, "rough": 0.5, "glass": "#3a0610"}},
	{"id": "solaris", "name": "SOLARIS", "cls": "Sun Crown", "rarity": "LEGENDARY", "price": 40000,
		"blurb": "Gold-chrome flagship of the Makers. Its crown stores pure light.", "stats": [5, 5, 5, 4],
		"pal": {"primary": "#c9a24d", "secondary": "#f6e7bf", "accent": "#ffe08a", "glow": "#fff1c2", "metal": 0.95, "rough": 0.18, "glass": "#2a1600", "solar1": "#fff2b0", "solar2": "#ffb020"}},
]

const RARITY_COL := {"STARTER": "#aab3c5", "RARE": "#5ab0ff", "EPIC": "#c07bff", "LEGENDARY": "#ffb52e"}


static func index_of(id: String) -> int:
	for i in LIST.size():
		if LIST[i].id == id:
			return i
	return 0


# ------------------------------------------------------------------ materials

static var _tex_cache := {}


static func _panel_tex(base: Color, seed_v: int) -> ImageTexture:
	var key := "p%s" % base.to_html()
	if _tex_cache.has(key):
		return _tex_cache[key]
	var S := 256
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	img.fill(base)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	for i in 14:  # plates, a little lighter or darker
		var r := Rect2i(rng.randi_range(0, S - 40), rng.randi_range(0, S - 30), rng.randi_range(20, 80), rng.randi_range(16, 70))
		var d := rng.randf_range(-0.06, 0.06)
		img.fill_rect(r, Color(clampf(base.r + d, 0, 1), clampf(base.g + d, 0, 1), clampf(base.b + d, 0, 1)))
	var seam := base.darkened(0.45)
	for i in 4:  # panel seams
		var y := rng.randi_range(0, S - 1)
		img.fill_rect(Rect2i(0, y, S, 1), seam)
		var x := rng.randi_range(0, S - 1)
		img.fill_rect(Rect2i(x, 0, 1, S), seam)
	for i in 40:  # rivets
		img.set_pixel(rng.randi_range(0, S - 1), rng.randi_range(0, S - 1), seam)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex_cache[key] = t
	return t


static func _hex_tex(c1: Color, c2: Color) -> ImageTexture:
	var key := "h%s%s" % [c1.to_html(), c2.to_html()]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var S := 128
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	var r := 8.0
	var dx := r * 1.732
	for y in S:
		for x in S:
			# nearest hex centre on a staggered grid
			var row := int(round(y / (r * 1.5)))
			var best := 1e9
			for rr in [row - 1, row, row + 1]:
				var off := dx * 0.5 if (rr % 2) != 0 else 0.0
				var col := int(round((x - off) / dx))
				for cc in [col - 1, col, col + 1]:
					var d := Vector2(x - (cc * dx + off), y - rr * r * 1.5).length()
					best = minf(best, d)
			var k := clampf(best / r, 0.0, 1.0)
			img.set_pixel(x, y, Color("#1a1206") if k > 0.82 else c1.lerp(c2, k))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex_cache[key] = t
	return t


static func mats(pal: Dictionary) -> Dictionary:
	var prim := Color(pal.primary)
	var hull := StandardMaterial3D.new()
	hull.albedo_texture = _panel_tex(prim, 7)
	hull.uv1_triplanar = true
	hull.uv1_scale = Vector3(0.45, 0.45, 0.45)
	hull.metallic = pal.get("metal", 0.55)
	hull.roughness = maxf(0.45, pal.get("rough", 0.38))
	hull.clearcoat_enabled = true
	hull.clearcoat = 0.4
	var hull2 := Geo.lit(Color(pal.secondary), 0.6, 0.4)
	var dark := Geo.lit(Color("#16181f"), 0.7, 0.4)
	var accent := Geo.lit(Color(pal.accent), 0.3, 0.4, Color(pal.accent), 0.35)
	var glow := Geo.unshaded(Color(pal.glow), 1.6)
	var gl := Color(pal.get("glass", "#0a1430"))
	var glass := Geo.lit(gl, 0.3, 0.06, gl, 0.4)
	var solar := StandardMaterial3D.new()
	solar.albedo_texture = _hex_tex(Color(pal.get("solar1", "#ffcf5a")), Color(pal.get("solar2", "#ff7a1a")))
	solar.uv1_triplanar = true
	solar.uv1_scale = Vector3(0.9, 0.9, 0.9)
	solar.metallic = 0.4
	solar.roughness = 0.3
	solar.emission_enabled = true
	solar.emission = Color(pal.get("solar2", "#ff7a1a"))
	solar.emission_energy_multiplier = 0.15
	solar.cull_mode = BaseMaterial3D.CULL_DISABLED
	var gun := Geo.lit(Color("#2a2d36"), 0.85, 0.35)
	var gun2 := Geo.lit(Color("#5a606e"), 0.85, 0.3)
	var vent := Geo.lit(Color("#0b0c10"), 0.6, 0.6)
	return {"hull": hull, "hull2": hull2, "dark": dark, "accent": accent, "glow": glow, "glass": glass, "solar": solar, "gun": gun, "gun2": gun2, "vent": vent}


# ------------------------------------------------------------------ parts

static func _engine(g: Node3D, m: Dictionary, x: float, y: float, z: float, r: float, length: float, light: bool) -> void:
	var t := Geo.mi(g, Geo.tube(r * 0.92, r, length, 18), m.hull2 if light else m.dark, Vector3(x, y, z), Vector3(PI / 2, 0, 0))
	Geo.mi(g, Geo.torus(r * 0.9, r * 0.12), m.hull2, Vector3(x, y, z + length / 2), Vector3(PI / 2, 0, 0))
	Geo.mi(g, Geo.tube(r * 1.02, r * 1.02, length * 0.08, 18), m.accent, Vector3(x, y, z - length * 0.2), Vector3(PI / 2, 0, 0))
	Geo.mi(g, Geo.disc(r * 0.78), m.glow, Vector3(x, y, z + length / 2 + 0.01), Vector3(PI / 2, 0, 0))
	# nozzle petals and heat ring
	for k in 10:
		var a := k / 10.0 * TAU
		Geo.mi(g, Geo.box(r * 0.32, 0.03, 0.28), m.gun2, Vector3(x + cos(a) * r * 0.95, y + sin(a) * r * 0.95, z + length / 2 + 0.12), Vector3(0, 0, a + PI / 2))
	Geo.mi(g, Geo.torus(r * 0.72, r * 0.06), Geo.unshaded(Color("#ff8a3a"), 1.4), Vector3(x, y, z + length / 2 + 0.02), Vector3(PI / 2, 0, 0))
	var e: Array = g.get_meta("engines", [])
	e.append([Vector3(x, y, z + length / 2 + 0.1), r])
	g.set_meta("engines", e)


static func _canopy(g: Node3D, m: Dictionary, z: float, y: float, sx: float, sz: float, sy := 0.22) -> void:
	Geo.mi(g, Geo.sphere(1.0, 14, true), m.glass, Vector3(0, y, z), Vector3.ZERO, Vector3(sx, sy, sz))
	Geo.mi(g, Geo.torus(1.0, 0.05), m.hull2, Vector3(0, y, z), Vector3.ZERO, Vector3(sx, 1, sz))


static func _strip(g: Node3D, m: Dictionary, x: float, y: float, z: float, length: float, rot_y := 0.0) -> void:
	Geo.mi(g, Geo.box(0.05, 0.03, length), m.glow, Vector3(x, y, z), Vector3(0, rot_y, 0))


static func _ext(g: Node3D, outline: Array, depth: float, bevel: float, mat: Material, y: float, s := 1.0) -> void:
	Geo.mi(g, Geo.extrude(Geo.pts(outline), depth, bevel, s), mat, Vector3(0, y, 0))


static func _exts(g: Node3D, outline: PackedVector2Array, depth: float, bevel: float, mat: Material, y: float) -> void:
	Geo.mi(g, Geo.extrude(outline, depth, bevel), mat, Vector3(0, y, 0))


static func _fin(g: Node3D, mat: Material, x: float, y: float, z: float, outline: Array, cant: float) -> void:
	Geo.mi(g, Geo.fin(Geo.pts(outline), 0.07), mat, Vector3(x, y, z), Vector3(0, 0, cant))


static func _box(g: Node3D, mat: Material, x: float, y: float, z: float, w: float, h: float, d: float, ry := 0.0, rz := 0.0) -> MeshInstance3D:
	return Geo.mi(g, Geo.box(w, h, d), mat, Vector3(x, y, z), Vector3(0, ry, rz))


static func _plate(g: Node3D, m: Dictionary, x: float, y: float, z: float, w: float, d: float, ry := 0.0, warn := false) -> void:
	_box(g, m.accent if warn else m.hull2, x, y, z, w, 0.035, d, ry)
	_box(g, m.vent, x, y - 0.012, z, w + 0.04, 0.02, d + 0.04, ry)


static func _vent(g: Node3D, m: Dictionary, x: float, y: float, z: float, w: float, d: float, n := 5, ry := 0.0) -> void:
	var grp := Node3D.new()
	grp.position = Vector3(x, y, z)
	grp.rotation.y = ry
	g.add_child(grp)
	_box(grp, m.vent, 0, 0, 0, w, 0.03, d)
	for i in n:
		_box(grp, m.gun2, 0, 0.02, -d / 2 + (i + 0.5) * d / n, w * 0.9, 0.02, d / n * 0.35)


static func _nav(g: Node3D, x: float, y: float, z: float, col: Color) -> void:
	Geo.mi(g, Geo.sphere(0.06, 8), Geo.unshaded(col, 1.8), Vector3(x, y, z))


static func _antenna(g: Node3D, m: Dictionary, x: float, y: float, z: float, h: float) -> void:
	Geo.mi(g, Geo.tube(0.015, 0.025, h, 6), m.gun2, Vector3(x, y + h / 2, z))
	_nav(g, x, y + h, z, Color("#ff4040"))


static func _gun_meta(g: Node3D, p: Vector3) -> void:
	var guns: Array = g.get_meta("guns", [])
	guns.append(p)
	g.set_meta("guns", guns)


## Twin (or single) cannon: housing, barrels, muzzle brakes, glowing tip.
static func cannon(g: Node3D, m: Dictionary, x: float, y: float, z: float, length := 1.6, twin := true, col := Color()) -> void:
	var grp := Node3D.new()
	grp.position = Vector3(x, y, z)
	g.add_child(grp)
	_box(grp, m.gun, 0, 0, 0.3, 0.34 if twin else 0.22, 0.2, 0.9)
	_box(grp, m.accent, 0, 0.105, 0.3, 0.2 if twin else 0.1, 0.012, 0.6)
	var tip_mat := Geo.unshaded(col if col != Color() else (m.glow as StandardMaterial3D).albedo_color, 1.2)
	for dx in ([-0.08, 0.08] if twin else [0.0]):
		Geo.mi(grp, Geo.tube(0.04, 0.05, length, 10), m.gun2, Vector3(dx, 0, -length / 2 + 0.1), Vector3(PI / 2, 0, 0))
		Geo.mi(grp, Geo.tube(0.065, 0.065, 0.18, 10), m.gun, Vector3(dx, 0, -length + 0.15), Vector3(PI / 2, 0, 0))
		Geo.mi(grp, Geo.disc(0.03, 10), tip_mat, Vector3(dx, 0, -length + 0.05), Vector3(PI / 2, 0, 0))
	_gun_meta(g, Vector3(x, y, z - length))


static func missile_pod(g: Node3D, m: Dictionary, x: float, y: float, z: float, rows := 2, cols := 3, s := 1.0) -> void:
	var grp := Node3D.new()
	grp.position = Vector3(x, y, z)
	g.add_child(grp)
	var w := cols * 0.16 * s + 0.08
	var h := rows * 0.16 * s + 0.08
	_box(grp, m.gun, 0, 0, 0, w, h, 0.9 * s)
	_box(grp, m.accent, 0, h / 2 + 0.005, 0.1, w * 0.9, 0.01, 0.3)
	var white := Geo.lit(Color("#e9e9ec"), 0.3, 0.4)
	var red := Geo.lit(Color("#c2261f"), 0.0, 0.5)
	for r in rows:
		for c in cols:
			var px := -w / 2 + 0.04 + (c + 0.5) * 0.16 * s
			var py := -h / 2 + 0.04 + (r + 0.5) * 0.16 * s
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 0.055 * s
			cone.height = 0.16 * s
			cone.radial_segments = 10
			Geo.mi(grp, cone, white, Vector3(px, py, -0.45 * s - 0.06), Vector3(-PI / 2, 0, 0))
			Geo.mi(grp, Geo.tube(0.056 * s, 0.056 * s, 0.05, 10), red, Vector3(px, py, -0.45 * s + 0.03), Vector3(PI / 2, 0, 0))


static func _turret(g: Node3D, m: Dictionary, x: float, y: float, z: float) -> void:
	var grp := Node3D.new()
	grp.position = Vector3(x, y, z)
	g.add_child(grp)
	Geo.mi(grp, Geo.sphere(0.42, 18, true), m.gun)
	_box(grp, m.accent, 0, 0.05, 0, 0.86, 0.04, 0.12)
	for dx in [-0.12, 0.12]:
		Geo.mi(grp, Geo.tube(0.045, 0.055, 1.0, 10), m.gun2, Vector3(dx, 0.18, -0.55), Vector3(PI / 2, 0, 0))
		Geo.mi(grp, Geo.tube(0.07, 0.07, 0.14, 10), m.gun, Vector3(dx, 0.18, -1.05), Vector3(PI / 2, 0, 0))
	_gun_meta(g, Vector3(x, y + 0.18, z - 1.1))


# ------------------------------------------------------------------ the crafts

static func build(id: String) -> Node3D:
	var cfg: Dictionary = LIST[index_of(id)]
	var g := Node3D.new()
	g.name = "Craft"
	g.set_meta("id", id)
	g.set_meta("engines", [])
	g.set_meta("guns", [])
	var m := mats(cfg.pal)
	g.set_meta("glow", Color(cfg.pal.glow))
	var NL_R := Color("#3cff7a")
	var NL_L := Color("#ff3a3a")
	match id:
		"ember":
			var hp := [[0, 3.6], [0.34, 2.0], [0.64, 0.4], [0.8, -1.5], [0.5, -2.3], [-0.5, -2.3], [-0.8, -1.5], [-0.64, 0.4], [-0.34, 2.0]]
			_ext(g, hp, 0.34, 0.1, m.hull, -0.2)
			var hp2 := []
			for p in hp:
				hp2.append([p[0] * 0.6, p[1] * 0.85 - 0.15])
			_ext(g, hp2, 0.2, 0.08, m.hull2, 0.2)
			_canopy(g, m, 0.3, 0.42, 0.3, 0.95)
			for s in [1.0, -1.0]:
				_ext(g, [[0.55, 0.8], [1.3, 0.0], [3.0, -1.2], [3.6, -1.75], [3.45, -2.05], [2.6, -1.85], [1.9, -2.15], [0.65, -2.0]], 0.09, 0.03, m.hull, -0.12, s)
				_ext(g, [[1.0, 0.1], [2.8, -1.2], [3.15, -1.6], [2.5, -1.62], [1.0, -1.7]], 0.02, 0.0, m.solar, 0.02, s)
				_engine(g, m, s * 1.2, 0.02, 0.9, 0.34, 2.6, true)
				_fin(g, m.hull, s * 0.45, 0.2, 0.9, [[0, 0], [1.2, 0], [1.5, 1.0], [1.05, 1.0]], s * -0.45)
				_strip(g, m, s * 0.2, 0.43, -0.4, 2.4)
				cannon(g, m, s * 2.05, 0.11, 1.05, 1.9)
				missile_pod(g, m, s * 2.95, 0.12, 1.55, 1, 2)
				_plate(g, m, s * 0.33, 0.49, 1.0, 0.2, 0.6)
				_plate(g, m, s * 1.6, 0.015, 1.5, 0.5, 0.3, s * -0.6, s > 0)
				_vent(g, m, s * 1.2, 0.37, 1.1, 0.2, 0.6, 6)
				_nav(g, s * 3.55, 0.03, 1.75, NL_R if s > 0 else NL_L)
				_box(g, m.hull2, s * 0.62, 0.02, -1.6, 0.06, 0.18, 1.2, s * -0.12)
			_antenna(g, m, 0, 0.47, 1.9, 0.5)
			_vent(g, m, 0, 0.48, -0.9, 0.24, 0.35, 4)
		"vesper":
			var hp := Geo.sym([[0, 4.0], [0.22, 2.6], [0.5, 1.0], [0.62, -0.6], [0.55, -2.2]])
			_exts(g, hp, 0.36, 0.12, m.hull, -0.2)
			var hp2 := PackedVector2Array()
			for p in hp:
				hp2.append(Vector2(p.x * 0.5, p.y * 0.8))
			_exts(g, hp2, 0.16, 0.06, m.hull2, 0.2)
			_canopy(g, m, 0.9, 0.36, 0.28, 1.1, 0.2)
			for s in [1.0, -1.0]:
				_ext(g, [[0.45, -0.1], [3.1, 1.3], [3.45, 1.35], [3.5, 0.95], [0.5, -1.6]], 0.08, 0.03, m.hull, -0.08, s)
				_ext(g, [[3.05, 1.2], [3.42, 1.25], [3.45, 0.98], [3.0, 0.85]], 0.1, 0.01, m.accent, -0.06, s)
				_ext(g, [[0.3, 2.9], [1.0, 2.4], [1.05, 2.2], [0.3, 2.3]], 0.05, 0.02, m.hull2, 0.0, s)
				_fin(g, m.hull2, s * 0.32, 0.15, 0.7, [[0, 0], [1.1, 0], [1.5, 1.1], [1.15, 1.1]], s * -0.12)
				_box(g, m.gun, s * 3.25, -0.02, -0.9, 0.14, 0.12, 2.2)
				_box(g, m.glow, s * 3.25, 0.045, -0.9, 0.04, 0.02, 2.0)
				_gun_meta(g, Vector3(s * 3.25, -0.02, -2.0))
				_vent(g, m, s * 0.36, 0.29, 0.4, 0.12, 0.9, 7)
				_plate(g, m, s * 2.2, 0.045, 0.1, 0.6, 0.28, s * -0.85, s > 0)
				missile_pod(g, m, s * 1.3, 0.15, 0.3, 1, 3)
				_nav(g, s * 3.45, 0.06, -1.25, NL_R if s > 0 else NL_L)
			_engine(g, m, 0, 0.0, 1.35, 0.46, 1.9, false)
			cannon(g, m, 0, -0.42, -1.9, 2.0, false)
			_antenna(g, m, 0, 0.42, 1.5, 0.45)
		"nomad":
			_exts(g, Geo.sym([[0, 2.8], [0.7, 2.5], [1.2, 1.4], [1.35, -1.4], [1.15, -2.4]]), 0.36, 0.12, m.hull, -0.25)
			_exts(g, Geo.sym([[0, 2.2], [0.6, 1.8], [0.75, -1.0], [0.6, -1.9]]), 0.18, 0.06, m.hull2, 0.2)
			_canopy(g, m, -1.3, 0.36, 0.42, 0.6, 0.22)
			for s in [1.0, -1.0]:
				_ext(g, [[1.2, 0.4], [2.6, -0.4], [2.75, -1.2], [1.25, -1.5]], 0.1, 0.03, m.hull, -0.15, s)
				_engine(g, m, s * 0.75, -0.05, 2.1, 0.3, 1.2, true)
				_engine(g, m, s * 1.95, -0.05, 0.4, 0.26, 1.6, true)
				_box(g, m.dark, s * 1.42, 0.0, 0.2, 0.25, 0.25, 1.6)
				missile_pod(g, m, s * 2.5, 0.2, 0.85, 2, 2, 1.1)
				cannon(g, m, s * 0.95, 0.33, -1.3, 1.5)
				_plate(g, m, s * 0.55, 0.45, 1.3, 0.35, 0.5, 0, s > 0)
				_plate(g, m, s * 1.05, 0.245, 0.4, 0.4, 1.0)
				_vent(g, m, s * 1.0, 0.245, -0.4, 0.3, 0.5, 5)
				_nav(g, s * 2.75, 0.0, -0.4, NL_R if s > 0 else NL_L)
			Geo.mi(g, Geo.fin(Geo.pts([[0, 0], [2.4, 0], [1.6, 1.3], [0.5, 1.4]]), 0.04), m.solar, Vector3(0.02, 0.38, 1.5))
			_turret(g, m, 0, 0.44, 0.1)
			_antenna(g, m, 0.45, 0.44, 1.6, 0.7)
		"halcyon":
			var hp := Geo.sym([[0, 3.8], [0.3, 2.4], [0.55, 0.6], [0.6, -1.6], [0.4, -2.4]])
			_exts(g, hp, 0.32, 0.12, m.hull, -0.18)
			var hp2 := PackedVector2Array()
			for p in hp:
				hp2.append(Vector2(p.x * 0.45, p.y * 0.9))
			_exts(g, hp2, 0.14, 0.05, m.hull2, 0.16)
			_canopy(g, m, 0.6, 0.32, 0.26, 1.0, 0.2)
			for s in [1.0, -1.0]:
				_ext(g, [[0.5, 0.6], [3.0, -1.2], [3.2, -1.7], [0.55, -1.0]], 0.07, 0.02, m.hull, -0.15, s)
				_ext(g, [[0.4, -1.6], [3.0, -1.25], [3.2, -1.6], [0.45, -2.3]], 0.06, 0.02, m.hull2, 0.55, s)
				_box(g, m.accent, s * 3.12, 0.24, 1.5, 0.08, 0.78, 0.5)
				_engine(g, m, s * 0.75, -0.05, 1.3, 0.28, 2.2, false)
				_strip(g, m, s * 3.12, 0.66, 1.5, 0.45)
				cannon(g, m, s * 3.27, 0.24, 1.35, 1.9)
				missile_pod(g, m, s * 1.6, 0.06, 0.8, 1, 3)
				_plate(g, m, s * 2.4, -0.045, 1.25, 0.6, 0.25, s * -0.55, s > 0)
				_plate(g, m, s * 1.7, 0.645, 1.7, 0.8, 0.25, s * 0.12)
				_vent(g, m, s * 0.42, 0.27, 1.2, 0.12, 0.6, 5)
				_nav(g, s * 3.12, 0.66, 1.25, NL_R if s > 0 else NL_L)
			_antenna(g, m, 0, 0.35, 1.8, 0.45)
			_plate(g, m, 0, 0.36, -1.5, 0.22, 0.7, 0, true)
		"wraith":
			_exts(g, Geo.sym([[0, 2.8], [1.2, 1.0], [3.9, -1.0], [3.7, -1.5], [2.4, -1.1], [1.6, -1.9], [0.8, -1.4], [0, -2.0]]), 0.18, 0.06, m.hull, -0.1)
			_exts(g, Geo.sym([[0, 2.4], [0.8, 0.8], [1.2, -0.6], [0.5, -1.3], [0, -1.5]]), 0.22, 0.12, m.hull2, 0.1)
			_canopy(g, m, 0.2, 0.35, 0.32, 0.8, 0.16)
			for s in [1.0, -1.0]:
				_strip(g, m, s * 2.55, 0.11, 0.0, 3.1, s * 0.93)
				_engine(g, m, s * 0.5, 0.05, 1.35, 0.22, 0.6, false)
				_fin(g, m.hull2, s * 1.5, 0.12, 0.9, [[0, 0], [0.8, 0], [1.0, 0.55], [0.6, 0.55]], s * -0.9)
				cannon(g, m, s * 1.0, -0.26, -0.5, 1.6, true, Color("#ff3150"))
				_box(g, m.glow, s * 1.9, 0.145, 0.1, 0.9, 0.015, 0.05, s * 0.6)
				_box(g, m.glow, s * 2.6, 0.145, 0.6, 0.6, 0.015, 0.05, s * 0.6)
				_plate(g, m, s * 2.2, 0.15, -0.1, 0.9, 0.5, s * -0.9)
				_vent(g, m, s * 0.7, 0.45, 0.7, 0.22, 0.45, 6, s * 0.3)
				_nav(g, s * 3.8, 0.0, 1.2, NL_L)
			_box(g, m.vent, 0, -0.17, 0.2, 0.7, 0.03, 1.4)
			_box(g, m.glow, 0, -0.18, 0.2, 0.5, 0.01, 1.2)
		"solaris":
			var hp := Geo.sym([[0, 4.6], [0.22, 3.0], [0.45, 1.0], [0.55, -1.2], [0.4, -2.4]])
			_exts(g, hp, 0.34, 0.12, m.hull, -0.18)
			var hp2 := PackedVector2Array()
			for p in hp:
				hp2.append(Vector2(p.x * 0.5, p.y * 0.85))
			_exts(g, hp2, 0.14, 0.06, m.hull2, 0.18)
			_canopy(g, m, 1.0, 0.36, 0.24, 1.1, 0.2)
			for s in [1.0, -1.0]:
				var outer := []
				var inner := []
				for i in 13:
					var t := i / 12.0
					var a := -0.2 + t * 1.9
					outer.append([0.5 + sin(a) * 3.4 * (0.4 + 0.6 * t), 0.6 - t * 2.4 - cos(a) * 0.4])
				for i in range(12, -1, -1):
					var t := i / 12.0
					var a := -0.2 + t * 1.9
					inner.append([0.5 + sin(a) * 2.6 * (0.4 + 0.6 * t), 0.2 - t * 2.2 - cos(a) * 0.4])
				_ext(g, outer + inner, 0.08, 0.03, m.hull, -0.1, s)
				_ext(g, [[0.7, -0.1], [2.2, -0.8], [2.5, -1.3], [0.7, -1.2]], 0.02, 0.0, m.solar, 0.02, s)
				_engine(g, m, s * 0.55, 0.0, 1.4, 0.26, 2.0, true)
				_strip(g, m, s * 0.18, 0.37, -0.2, 2.6)
				cannon(g, m, s * 2.7, 0.12, 1.45, 1.6, true, Color("#fff1c2"))
				_plate(g, m, s * 0.3, 0.3, -1.5, 0.16, 0.7)
				_plate(g, m, s * 1.5, 0.05, 0.86, 0.6, 0.28, s * -0.7, s > 0)
				_vent(g, m, s * 0.3, 0.29, 1.6, 0.16, 0.5, 5)
				_nav(g, s * 3.87, 0.02, 1.67, NL_R if s > 0 else NL_L)
			Geo.mi(g, Geo.torus(1.15, 0.07, 40), m.glow, Vector3(0, 0.25, 2.6), Vector3(PI / 2, 0, 0))
			Geo.mi(g, Geo.torus(1.15, 0.12, 40), m.hull2, Vector3(0, 0.25, 2.5), Vector3(PI / 2, 0, 0))
			for k in 4:
				var a := k * PI / 2 + PI / 4
				Geo.mi(g, Geo.box(0.06, 0.9, 0.06), m.hull, Vector3(cos(a) * 0.62, 0.25 + sin(a) * 0.62, 2.5), Vector3(0, 0, a - PI / 2))
			# light lance on the spine
			Geo.mi(g, Geo.tube(0.06, 0.1, 2.6, 14), m.gun, Vector3(0, 0.44, -2.4), Vector3(PI / 2, 0, 0))
			Geo.mi(g, Geo.tube(0.11, 0.11, 0.2, 14), m.hull, Vector3(0, 0.44, -3.7), Vector3(PI / 2, 0, 0))
			_box(g, m.glow, 0, 0.53, -2.3, 0.025, 0.02, 2.2)
			Geo.mi(g, Geo.sphere(0.06, 8), Geo.unshaded(Color("#fff1c2"), 2.0), Vector3(0, 0.44, -3.82))
			var guns: Array = g.get_meta("guns")
			guns.push_front(Vector3(0, 0.44, -3.9))
	Geo.bake(g)
	# thruster glows
	for e in g.get_meta("engines"):
		var p: Vector3 = e[0]
		var r: float = e[1]
		var sp := Geo.glow_sprite(g, Color(cfg.pal.glow), r * 2.6, p)
		sp.name = "Thruster"
	return g
