class_name World
extends Node3D
## The land you fly over: sky, sun, fog, rippled dunes and scenery, streamed in
## chunks ahead of the craft. Gameplay objects (shards, barriers, drones) live in run.gd.

const CHUNK := 120.0       # metres of ground per chunk (along -z)
const HALF_W := 260.0      # ground half-width
const PATH := 20.0         # flat flying lane half-width
var AHEAD := 5             # chunks kept ahead of the craft (fewer on low graphics)

## Look of each world. Only Coral Dunes ships in the first download; the others
## are added as downloadable packs later (see README).
const BIOMES := {
	"dunes": {
		"name": "CORAL DUNES", "chapter": 1,
		"zen": "#101a42", "up": "#3b2e6e", "mid": "#b8507a", "hor": "#ffad63",
		"fog": "#c77a6a", "fog_density": 0.0042,
		"low": "#9a5038", "slope": "#cf7f4c", "crest": "#eab07a",
		"strata": ["#a8482c", "#c86a3e", "#e09460", "#b85636", "#d98450", "#8e3e2a", "#efb47e"],
		"crystal": "#86e6ff", "crystal_glow": "#1590b8",
		"sun": "#ffc890", "sun_energy": 2.0, "ambient": "#ffc0a0",
	},
}

var biome: Dictionary
var sun_amount := 1.0  # 1 = full daylight, 0 = the sun has set
var _sky_amount := -1.0

var _noise := FastNoiseLite.new()
var _noise2 := FastNoiseLite.new()
var _chunks := {}
var _env: Environment
var _sky_mat: ShaderMaterial
var _sun: DirectionalLight3D
var _ground_mat: StandardMaterial3D
var _strata_mats: Array = []
var _crystal_mat: StandardMaterial3D
var _obsid: StandardMaterial3D
var _glyph: StandardMaterial3D
var _rng := RandomNumberGenerator.new()


func setup(biome_id := "dunes") -> void:
	biome = BIOMES.get(biome_id, BIOMES.dunes)
	_noise.seed = 7
	_noise.frequency = 0.009
	_noise2.seed = 11
	_noise2.frequency = 0.02
	_make_env()
	_make_materials()
	_make_prop_meshes()


# ------------------------------------------------------------------ sky, sun, fog

func _make_env() -> void:
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://scripts/sky.gdshader")
	for k in ["zen", "up", "mid", "hor"]:
		_sky_mat.set_shader_parameter(k, Color(biome[k]))
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(biome.ambient)
	_env.ambient_light_energy = 0.55
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 0.85
	_env.fog_enabled = true
	_env.fog_light_color = Color(biome.fog)
	_env.fog_density = biome.fog_density
	_env.fog_sky_affect = 0.0
	_env.glow_enabled = true
	_env.glow_intensity = 0.35
	_env.glow_strength = 1.0
	_env.glow_bloom = 0.0
	_env.glow_hdr_threshold = 1.3
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.08
	_env.adjustment_saturation = 1.12
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.light_color = Color(biome.sun)
	_sun.light_energy = biome.sun_energy
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 70.0
	_sun.shadow_bias = 0.05
	_sun.add_to_group("sun")
	add_child(_sun)
	var fill := DirectionalLight3D.new()
	fill.light_color = Color("#7f9cff")
	fill.light_energy = 0.35
	fill.rotation_degrees = Vector3(-40, 160, 0)
	add_child(fill)
	set_sun(1.0)


## Moves the sun: 1 = high-ish golden hour, 0 = just under the horizon.
func set_sun(amount: float) -> void:
	sun_amount = clampf(amount, 0.0, 1.0)
	var el := lerpf(-0.03, 0.11, sun_amount)
	# Changing a sky uniform makes Godot redraw the sky's reflection cubemap. Doing that
	# every frame was a hidden GPU cost all through a run, so the sky only updates
	# when the sun has really moved (1 % steps; the change is invisible).
	if absf(sun_amount - _sky_amount) >= 0.01 or sun_amount <= 0.0 or sun_amount >= 1.0 and _sky_amount < 1.0:
		_sky_amount = sun_amount
		var dir := Vector3(0.0, el, -1.0).normalized()
		_sky_mat.set_shader_parameter("sun_dir", dir)
		_sky_mat.set_shader_parameter("dusk", 1.0 - sun_amount)
	# light comes from the sun's direction, never quite flat
	var ld := Vector3(0.15, maxf(el, 0.1), -1.0).normalized()
	_sun.basis = Basis.looking_at(-ld, Vector3.UP)
	_sun.light_energy = lerpf(0.5, biome.sun_energy, smoothstep(0.0, 0.5, sun_amount))
	_sun.light_color = Color("#ff6a5a").lerp(Color(biome.sun), smoothstep(0.0, 0.6, sun_amount))
	_env.ambient_light_energy = lerpf(0.25, 0.45, sun_amount)
	_env.fog_light_color = Color("#5a2a5a").lerp(Color(biome.fog), smoothstep(0.0, 0.7, sun_amount))


# ------------------------------------------------------------------ materials

func _make_materials() -> void:
	_ground_mat = StandardMaterial3D.new()
	_ground_mat.vertex_color_use_as_albedo = true
	_ground_mat.roughness = 0.92
	_ground_mat.normal_enabled = true
	_ground_mat.normal_texture = _ripple_normal()
	_ground_mat.normal_scale = 0.18
	_ground_mat.uv1_scale = Vector3(1, 1, 1)
	for c in biome.strata:
		_strata_mats.append(Geo.lit(Color(c), 0.0, 0.95))
	_crystal_mat = Geo.lit(Color(biome.crystal), 0.3, 0.1, Color(biome.crystal_glow), 0.9)
	_crystal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_crystal_mat.albedo_color.a = 0.9
	_obsid = Geo.lit(Color("#16161e"), 0.4, 0.25)
	_glyph = Geo.lit(Color("#16161e"), 0.4, 0.25)
	_glyph.emission_enabled = true
	_glyph.emission_texture = _glyph_tex()
	_glyph.emission = Color("#ffb860")
	_glyph.emission_energy_multiplier = 1.3


func _ripple_normal() -> ImageTexture:
	var S := 128
	var h := PackedFloat32Array()
	h.resize(S * S)
	var n := FastNoiseLite.new()
	n.seed = 3
	n.frequency = 0.05
	for j in S:
		for i in S:
			var v := float(j) / S
			h[j * S + i] = sin((v * 10.0 + n.get_noise_2d(i * 0.4, j * 0.4) * 0.35) * TAU) * 0.5
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	for j in S:
		for i in S:
			var l := h[j * S + (i + S - 1) % S]
			var r := h[j * S + (i + 1) % S]
			var d := h[((j + S - 1) % S) * S + i]
			var u := h[((j + 1) % S) * S + i]
			var nv := Vector3((l - r) * 1.5, (d - u) * 1.5, 1.0).normalized()
			img.set_pixel(i, j, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _glyph_tex() -> ImageTexture:
	var img := Image.create(64, 256, false, Image.FORMAT_RGB8)
	img.fill(Color.BLACK)
	var c := Color("#ffb860")
	for k in 14:
		var y := 12 + k * 17
		img.fill_rect(Rect2i(22, y, 20, 2), c)
		if k % 3 == 0:
			img.fill_rect(Rect2i(29, y + 5, 6, 8), c)
		else:
			img.fill_rect(Rect2i(26, y + 6, 12, 2), c)
			img.fill_rect(Rect2i(31, y + 4, 2, 7), c)
	img.fill_rect(Rect2i(4, 4, 56, 2), c)
	img.fill_rect(Rect2i(4, 250, 56, 2), c)
	img.fill_rect(Rect2i(4, 4, 2, 248), c)
	img.fill_rect(Rect2i(58, 4, 2, 248), c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ ground

## Height of the land. The lane |x| < PATH stays low and gentle; beyond it the dunes
## rise into ridges.
func height(x: float, z: float) -> float:
	var m := smoothstep(PATH, PATH + 90.0, absf(x))
	var ridge := 1.0 - absf(_noise.get_noise_2d(x, z * 1.7))
	var swell := _noise2.get_noise_2d(x + 7.0, z) * 0.5 + 0.5
	return pow(ridge, 2.2) * (2.0 + 30.0 * m) + swell * (1.2 + 6.0 * m) - 1.2


## Ground for one chunk as raw arrays. Safe to run on a worker thread (no nodes),
## so the craft never waits for new ground.
func _ground_arrays(ci: int) -> Array:
	var z0 := -ci * CHUNK
	var nx := 66
	var nz := 24
	var low := Color(biome.low)
	var slope := Color(biome.slope)
	var crest := Color(biome.crest)
	var n := (nx + 1) * (nz + 1)
	var pos := PackedVector3Array()
	pos.resize(n)
	var col := PackedColorArray()
	col.resize(n)
	var uv := PackedVector2Array()
	uv.resize(n)
	var nrm := PackedVector3Array()
	nrm.resize(n)
	var tan := PackedFloat32Array()
	tan.resize(n * 4)
	for j in nz + 1:
		for i in nx + 1:
			var u := float(i) / nx * 2.0 - 1.0
			var x := signf(u) * pow(absf(u), 1.6) * HALF_W  # denser near the lane
			var z := z0 - float(j) / nz * CHUNK
			var y := height(x, z)
			var k := j * (nx + 1) + i
			pos[k] = Vector3(x, y, z)
			var t := clampf((y + 1.0) / 18.0, 0.0, 1.0)
			col[k] = low.lerp(slope, minf(1.0, t * 2.0)).lerp(crest, maxf(0.0, t * 2.0 - 1.0))
			uv[k] = Vector2(x / 3.2, z / 3.2)
			# normal from the slope of the height field
			var e := 0.8
			var hx := height(x + e, z) - height(x - e, z)
			var hz := height(x, z + e) - height(x, z - e)
			var nv := Vector3(-hx, 2.0 * e, -hz).normalized()
			nrm[k] = nv
			var tv := Vector3(2.0 * e, hx, 0.0).normalized()
			tan[k * 4] = tv.x
			tan[k * 4 + 1] = tv.y
			tan[k * 4 + 2] = tv.z
			tan[k * 4 + 3] = 1.0
	var idx := PackedInt32Array()
	idx.resize(nx * nz * 6)
	var q := 0
	for j in nz:
		for i in nx:
			var a := j * (nx + 1) + i
			var b := a + 1
			var c := a + nx + 1
			var d := c + 1
			for v in [a, c, b, b, c, d]:
				idx[q] = v
				q += 1
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_TANGENT] = tan
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	return arr


func _ground_from(arr: Array) -> MeshInstance3D:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _ground_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _ground_chunk(ci: int) -> MeshInstance3D:
	return _ground_from(_ground_arrays(ci))


# ------------------------------------------------------------------ scenery

func hoodoo(parent: Node3D, x: float, z: float, s := 1.0, mesa := false) -> float:
	var list: Array = _mesas if mesa else _pillars
	var it: Array = list[_rng.randi() % list.size()]
	var mi := MeshInstance3D.new()
	mi.mesh = it[0]
	mi.material_override = _strata_vc()
	mi.scale = Vector3(s, s * _rng.randf_range(0.85, 1.2), s)
	mi.position = Vector3(x, height(x, z) - 0.5, z)
	mi.rotation.y = _rng.randf() * TAU
	parent.add_child(mi)
	return it[1] * s


var _pillars: Array = []
var _mesas: Array = []
var _clusters: Array = []
var _mono := {}


## Scenery shapes are made once (at load) and reused, so flying never builds meshes.
func _make_prop_meshes() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	for i in 8:
		var h := 10.0 + r.randf() * 22.0
		var R := 2.0 + r.randf() * 2.0
		_pillars.append([hoodoo_mesh(h, R, false, r.randf() * 100.0), R])
	for i in 4:
		var h := 14.0 + r.randf() * 16.0
		var R := 6.0 + r.randf() * 5.0
		_mesas.append([hoodoo_mesh(h, R, true, r.randf() * 100.0), R])
	for i in 4:
		var g := Node3D.new()
		var n := 3 + r.randi() % 4
		for k in n:
			var h := 3.0 + r.randf() * 9.0
			var rad := 0.5 + r.randf() * 0.6
			var c := Node3D.new()
			c.position = Vector3((r.randf() - 0.5) * 3.5, -0.4, (r.randf() - 0.5) * 3.5)
			c.rotation = Vector3((r.randf() - 0.5) * 0.7, r.randf() * 3.0, (r.randf() - 0.5) * 0.7)
			g.add_child(c)
			var body := CylinderMesh.new()
			body.top_radius = rad
			body.bottom_radius = rad * 1.05
			body.height = h
			body.radial_segments = 6
			body.rings = 1
			Geo.mi(c, body, _crystal_mat, Vector3(0, h / 2, 0))
			var tip := CylinderMesh.new()
			tip.top_radius = 0.0
			tip.bottom_radius = rad
			tip.height = rad * 2.2
			tip.radial_segments = 6
			tip.rings = 1
			Geo.mi(c, tip, _crystal_mat, Vector3(0, h + rad * 1.1, 0))
		_clusters.append(Geo.merged_mesh(g))
	var q := QuadMesh.new()
	_mono.box = Geo.box(3.2, 1.0, 1.6)
	_mono.quad = q


## A sandstone pillar (or flat-topped mesa) with coloured strata bands.
func hoodoo_mesh(h: float, R: float, mesa: bool, off: float) -> ArrayMesh:
	var seg := 14
	var rings := 16
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grid: Array = []
	for r in rings + 1:
		var t := float(r) / rings
		var y := t * h
		var row: Array = []
		for k in seg + 1:
			var a := float(k % seg) / seg * TAU
			var kk := 1.0 + 0.22 * _noise.get_noise_2d(cos(a) * 60.0 + off, t * 140.0 + sin(a) * 60.0)
			if int(t * h * 0.45) % 3 == 0:
				kk *= 0.93
			if not mesa:
				kk *= 0.82 + 0.3 * absf(t - 0.55)
			var rad := R * kk * lerpf(1.25, 1.0, t)
			var band: Color = Color(biome.strata[int(t * h * 0.42 + off) % biome.strata.size()])
			row.append([Vector3(cos(a) * rad, y, sin(a) * rad), band])
		grid.append(row)
	for r in rings:
		for k in seg:
			var a: Array = grid[r][k]
			var b: Array = grid[r][k + 1]
			var c: Array = grid[r + 1][k]
			var d: Array = grid[r + 1][k + 1]
			for v in [a, c, b, b, c, d]:
				st.set_color(v[1])
				st.add_vertex(v[0])
	var top_c := Vector3(0, h, 0)
	for k in seg:
		st.set_color(grid[rings][k][1])
		st.add_vertex(top_c)
		st.add_vertex(grid[rings][k][0])
		st.add_vertex(grid[rings][k + 1][0])
	st.generate_normals()
	return st.commit()


var _vc_mat: StandardMaterial3D


func _strata_vc() -> StandardMaterial3D:
	if _vc_mat == null:
		_vc_mat = StandardMaterial3D.new()
		_vc_mat.vertex_color_use_as_albedo = true
		_vc_mat.roughness = 0.95
	return _vc_mat


func crystals(parent: Node3D, x: float, z: float, s := 1.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _clusters[_rng.randi() % _clusters.size()]
	mi.position = Vector3(x, height(x, z), z)
	mi.rotation.y = _rng.randf() * TAU
	mi.scale = Vector3.ONE * s
	parent.add_child(mi)


func monolith(parent: Node3D, x: float, z: float, h := 16.0, tilt := 0.0) -> Node3D:
	var g := Node3D.new()
	g.position = Vector3(x, h / 2 + height(x, z) - 1.0, z)
	g.rotation.z = tilt
	parent.add_child(g)
	var body := Geo.mi(g, _mono.box, _obsid)
	body.scale = Vector3(1, h, 1)
	var f1 := Geo.mi(g, _mono.quad, _glyph, Vector3(0, 0, 0.81))
	f1.scale = Vector3(2.6, h - 0.6, 1)
	var f2 := Geo.mi(g, _mono.quad, _glyph, Vector3(0, 0, -0.81), Vector3(0, PI, 0))
	f2.scale = Vector3(2.6, h - 0.6, 1)
	return g


## The scenery for one chunk: ground plus props outside the flying lane.
func _build_chunk(ci: int, ground: Array = []) -> Node3D:
	var node := Node3D.new()
	node.name = "Chunk%d" % ci
	_rng.seed = 1000 + ci
	node.add_child(_ground_from(ground) if not ground.is_empty() else _ground_chunk(ci))
	var props := Node3D.new()
	node.add_child(props)
	var z0 := -ci * CHUNK
	for i in 10:
		var z := z0 - _rng.randf() * CHUNK
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		var x := side * (PATH + 6.0 + pow(_rng.randf(), 1.4) * 150.0)
		var k := _rng.randf()
		if k < 0.45:
			hoodoo(props, x, z, 0.8 + _rng.randf() * 0.6)
		elif k < 0.62:
			hoodoo(props, x, z, 0.8 + _rng.randf() * 0.5, true)
		elif k < 0.9:
			crystals(props, x, z, 0.8 + _rng.randf() * 0.7)
		else:
			monolith(props, x, z, 10.0 + _rng.randf() * 10.0, (_rng.randf() - 0.5) * 0.3)
	return node


var _tasks := {}    # chunk index -> [task id, result holder]


## Keeps chunks around the craft: ground for chunks ahead is made on a worker thread
## and added when ready; chunks behind are freed.
func stream(craft_z: float) -> void:
	var cur := int(floor(-craft_z / CHUNK))
	# finished background chunks
	for ci in _tasks.keys():
		var t: Array = _tasks[ci]
		if WorkerThreadPool.is_task_completed(t[0]):
			WorkerThreadPool.wait_for_task_completion(t[0])
			_tasks.erase(ci)
			if not _chunks.has(ci) and ci >= cur - 1:
				var c := _build_chunk(ci, t[1][0])
				add_child(c)
				_chunks[ci] = c
			break  # at most one new chunk per frame
	for ci in range(maxi(0, cur - 1), cur + AHEAD):
		if _chunks.has(ci):
			continue
		if ci <= cur + 1 and not _tasks.has(ci):
			# needed right now (start of a run): build it here
			var c := _build_chunk(ci)
			add_child(c)
			_chunks[ci] = c
		elif not _tasks.has(ci) and _tasks.size() < 2:
			var holder: Array = [[]]
			var id := WorkerThreadPool.add_task(func(): holder[0] = _ground_arrays(ci))
			_tasks[ci] = [id, holder]
	for ci in _chunks.keys():
		if ci < cur - 1:
			_chunks[ci].queue_free()
			_chunks.erase(ci)


func clear() -> void:
	for ci in _tasks.keys():
		WorkerThreadPool.wait_for_task_completion(_tasks[ci][0])
	_tasks.clear()
	for ci in _chunks.keys():
		_chunks[ci].queue_free()
	_chunks.clear()


func _exit_tree() -> void:
	for ci in _tasks.keys():
		WorkerThreadPool.wait_for_task_completion(_tasks[ci][0])
	_tasks.clear()


## Graphics level: 0 low, 1 medium, 2 high (render size, shadows, glow, view distance).
func apply_gfx(level: int) -> void:
	var vp := get_viewport()
	vp.scaling_3d_scale = [0.6, 0.72, 0.85][level]
	vp.msaa_3d = Viewport.MSAA_2X if level == 2 else Viewport.MSAA_DISABLED
	_sun.shadow_enabled = level >= 1
	_sun.directional_shadow_max_distance = 45.0 if level == 1 else 70.0
	_env.glow_enabled = level >= 1
	for i in 7:
		_env.set_glow_level(i, 1.0 if level >= 1 and (i == 2 or i == 3 or (level == 2 and i == 4)) else 0.0)
	AHEAD = 3 if level == 0 else (4 if level == 1 else 5)


func follow_sun(target: Vector3) -> void:
	# keep the shadow map centred on the craft
	_sun.global_position = target
