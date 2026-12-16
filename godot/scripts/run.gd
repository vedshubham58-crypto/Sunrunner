class_name Run
extends Node3D
## One flight: the craft, the camera, and everything in the flying lane (shards,
## pillars, Prism Barriers, Sunbeam lanes, Gloam drones, Dawn Gates). main.gd puts
## the screens on top and reads the numbers here for the HUD.
## Also used behind the menus: mode "menu" (craft cruising) and "hangar" (turntable).

signal ended(reason: String)  ## "sunset" or "crash": waiting for continue or score
signal gate_reached(first_time: bool)
signal radio(text: String)
signal popup(text: String, col: Color)

const FLY_Y := 2.8          # flying height over the lane
const LANE := 16.0          # how far left/right you can steer
const SHIP_SCALE := 0.42
const HALF_W := 1.35        # craft half-width for hits
const VIEW := 330.0         # how far ahead the lane is filled

var mode := "menu"
var state := "idle"         # idle, play, dead, over
var world: World
var ship_id := "ember"
var craft: Node3D
var cam: Camera3D

# run numbers (read by the HUD)
var dist := 0.0
var speed := 0.0
var sun := 1.0
var run_shards := 0
var flare := 0.0            # charge 0..1
var flare_t := 0.0          # seconds of Flare Dash left
var heat := 0.0
var overheated := false
var hull := 0               # shield hits left
var hull_max := 0
var combo := 0
var drained := false        # a Gloam drone is drinking your light
var in_beam := false
var continued := false
var test_fly := false
var practice := false  # practice mode: no sunset, crashes don't end the flight, nothing is saved
var reason := ""
var next_gate := 3000.0
var gates := 0
var kills := 0
var skims := 0

var stats: Array = [3.0, 3.0, 3.0, 2.0]
var fire_held := false
var steer_block: Array[Rect2] = []   # screen rects of the HUD buttons

var _x := 0.0
var _vx := 0.0
var _target_x := 0.0
var _z := 0.0
var _t := 0.0
var _invuln := 0.0
var _combo_t := 0.0
var _fire_cd := 0.0
var _gun_i := 0
var _steer_index := -1
var _shake := 0.0
var _next_row := -60.0
var _safe_x := 0.0
var _next_beam := 380.0
var _reserved_until := 0.0  # z (distance) until which a sunbeam lane keeps its strip clear
var _reserved_x := 0.0
var _radio_done := {}
var _low_warned := false
var _objs: Array = []       # {kind, node, x, z, r, ...}
var _bolts: Array = []
var _rng := RandomNumberGenerator.new()
var _thrusters: Array = []
var _flare_glow: Sprite3D
var tutorial := false      # guided first flight: no sunset, no obstacles
var shots_fired := 0
var base_d := 0.0           # where the real run began (after the guided flight)
var hops := 0
var flares_used := 0
var _flick_t := 0
var _flick_dy := 0.0
var _flick_dx := 0.0
var _hop_t := -1.0          # seconds into a Sky Hop (-1 = not hopping)
var _hop_cd := 0.0
var hop_y := 0.0            # how high above the flying line the craft is now
const HOP_TIME := 0.85
const HOP_HEIGHT := 9.5
var _flare_fx: CPUParticles3D
var _goal := 3000.0

# shared looks
var _m := {}
var _mesh := {}


func _ready() -> void:
	world = World.new()
	add_child(world)
	world.setup(Save.world if Rules.WORLDS[Rules.world_index(Save.world)].ready else "dunes")
	cam = Camera3D.new()
	cam.fov = 64
	cam.far = 900
	add_child(cam)
	cam.current = true
	_make_speed_fx()
	_make_looks()
	_make_shard_mm()
	set_ship(Save.ship)
	_make_stage()
	apply_gfx()
	_apply_res(Save.res_step)


## Shaders are compiled the first time something is drawn. On a phone that takes a
## noticeable moment, and it was happening mid-flight (first barrier, first drone,
## first monolith, first explosion...), which felt like lag. So at load, behind the
## loading cover, one of everything is put in front of the camera for a few frames.
func warm_up() -> void:
	var holder := Node3D.new()
	cam.add_child(holder)
	holder.position = Vector3(0, 0, -12)
	var temp := Node3D.new()
	add_child(temp)
	var kids_before := get_child_count()
	_add_barrier(50.0, 0.5)
	_add_drones(60.0, 1.0)
	_add_obstacles(70.0, 1.0, 4)
	_add_beam(80.0)
	_add_gate(90.0)
	_add_shard(0.0, 100.0)
	_shoot()
	_burst(Vector3.ZERO, Color("#ff8a3a"), 4)
	world.warm_props(temp)
	var ring := MeshInstance3D.new()
	ring.mesh = Geo.torus(1.6, 0.08, 32)
	var rm := Geo.unshaded(Color("#ffcf6a"), 2.0)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = rm
	temp.add_child(ring)
	var wmm := MultiMeshInstance3D.new()
	wmm.multimesh = MultiMesh.new()
	wmm.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	wmm.multimesh.mesh = _mesh.shard
	wmm.multimesh.instance_count = 1
	wmm.material_override = _m.shard
	temp.add_child(wmm)
	_flare_fx.emitting = true
	_flare_glow.visible = true
	var nodes: Array = []
	for k in range(kids_before, get_child_count()):
		nodes.append(get_child(k))
	nodes.append_array(temp.get_children())
	var i := 0
	for n in nodes:
		if n is Node3D:
			n.reparent(holder, false)
			n.position = Vector3((i % 5 - 2) * 2.2, (i / 5 - 1) * 2.2, 0)
			n.scale = Vector3.ONE * 0.08
			i += 1
	for f in 4:
		await get_tree().process_frame
	holder.queue_free()
	temp.queue_free()
	_objs.clear()
	_bolts.clear()
	_flare_fx.emitting = false
	_flare_glow.visible = false


# ------------------------------------------------------------------ looks

func _make_looks() -> void:
	var gold := Geo.lit(Color("#ffc24a"), 0.6, 0.25, Color("#ffae2e"), 2.6)
	_m.shard = gold
	var prism := StandardMaterial3D.new()
	prism.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	prism.albedo_color = Color(1.0, 0.5, 0.85, 0.22)
	prism.albedo_texture = _hex_tex()
	prism.emission_enabled = true
	prism.emission = Color("#ff4fb0")
	prism.emission_energy_multiplier = 0.6
	prism.emission_texture = _hex_tex()
	prism.uv1_triplanar = true
	prism.uv1_world_triplanar = true
	prism.uv1_scale = Vector3(0.22, 0.22, 0.22)
	prism.cull_mode = BaseMaterial3D.CULL_DISABLED
	prism.roughness = 0.1
	prism.metallic = 0.3
	_m.prism = prism
	_m.post = Geo.lit(Color("#1a1620"), 0.5, 0.3)
	_m.post_light = Geo.unshaded(Color("#ff5fc0"), 3.0)
	var beam := StandardMaterial3D.new()
	beam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam.albedo_texture = _beam_tex()
	beam.albedo_color = Color(1.6, 1.15, 0.45)
	beam.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.vertex_color_use_as_albedo = true
	_m.beam = beam
	_m.drone = Geo.lit(Color("#15141c"), 0.7, 0.35)
	_m.drone2 = Geo.lit(Color("#2a2733"), 0.6, 0.45)
	_m.eye = Geo.unshaded(Color("#ff2a3a"), 4.0)
	_m.gate = Geo.lit(Color("#ffd27a"), 0.9, 0.2, Color("#ffb347"), 3.0)
	_m.gate_obs = Geo.lit(Color("#14131a"), 0.5, 0.25)

	# one shard: a stretched octahedron
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0, 0.9, 0)
	var bot := Vector3(0, -0.9, 0)
	var ring := [Vector3(0.45, 0, 0), Vector3(0, 0, 0.45), Vector3(-0.45, 0, 0), Vector3(0, 0, -0.45)]
	for i in 4:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 4]
		for v in [top, a, b, bot, b, a]:
			st.add_vertex(v)
	st.generate_normals()
	_mesh.shard = st.commit()

	_make_lane_meshes()

	# Gloam drone: dark orb, armour ring, fins and one red eye looking at you
	var d := Node3D.new()
	Geo.mi(d, Geo.sphere(1.0, 14), _m.drone)
	Geo.mi(d, Geo.torus(1.35, 0.16, 20), _m.drone2, Vector3.ZERO, Vector3(PI / 2, 0, 0))
	for s in [-1.0, 1.0]:
		Geo.mi(d, Geo.box(0.9, 0.12, 0.6), _m.drone2, Vector3(s * 1.45, 0, 0.1), Vector3(0, 0, s * 0.35))
		Geo.mi(d, Geo.box(0.12, 0.7, 0.4), _m.drone2, Vector3(0, s * 1.1, 0.2))
	Geo.mi(d, Geo.sphere(0.32, 10), _m.eye, Vector3(0, 0, 0.88))
	_mesh.drone = Geo.merged_mesh(d)


func _hex_tex() -> ImageTexture:
	if _m.has("hex_tex"):
		return _m.hex_tex
	var S := 128
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.35, 0.1, 0.3, 0.5))
	# hex cell edges via distance to the nearest hex centre
	for j in S:
		for i in S:
			var p := Vector2(i, j) / S * 4.0
			var best := 9.0
			var second := 9.0
			for cy in range(-1, 6):
				for cx in range(-1, 6):
					var c := Vector2(cx + (0.5 if cy % 2 != 0 else 0.0), cy * 0.866)
					var dd := p.distance_to(c)
					if dd < best:
						second = best
						best = dd
					elif dd < second:
						second = dd
			var edge := 1.0 - smoothstep(0.0, 0.08, second - best)
			if edge > 0.0:
				img.set_pixel(i, j, Color(1, 0.75, 0.95, 0.5 + 0.5 * edge).lerp(Color(1, 0.8, 1, 1), edge))
	img.generate_mipmaps()
	_m.hex_tex = ImageTexture.create_from_image(img)
	return _m.hex_tex


func _beam_tex() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 0.8, 0.4, 0))
	g.set_color(1, Color(1, 0.8, 0.4, 0))
	g.add_point(0.35, Color(1, 0.75, 0.3, 0.5))
	g.add_point(0.5, Color(1, 0.95, 0.7, 1.0))
	g.add_point(0.65, Color(1, 0.75, 0.3, 0.5))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 64
	t.height = 8
	return t


# ------------------------------------------------------------------ craft

## Lane rocks use the current world's stone and crystal, so they are remade when the
## world changes.
func _make_lane_meshes() -> void:
	# lane pillars and crystal spires, a few variants each, shared by every copy
	_rng.seed = 99
	_mesh.pillars = []
	for i in 4:
		var R := 1.5 + i * 0.35
		_mesh.pillars.append([world.hoodoo_mesh(14.0 + i * 4.0, R, false, i * 17.0), R])
	_mesh.spires = []
	for i in 3:
		var g := Node3D.new()
		var n := 3 + i
		for k in n:
			var h := 5.0 + _rng.randf() * 7.0
			var r := 0.5 + _rng.randf() * 0.5
			var body := CylinderMesh.new()
			body.top_radius = r * 0.9
			body.bottom_radius = r
			body.height = h
			body.radial_segments = 6
			body.rings = 1
			var tip := CylinderMesh.new()
			tip.top_radius = 0.0
			tip.bottom_radius = r * 0.9
			tip.height = r * 2.4
			tip.radial_segments = 6
			tip.rings = 1
			var c := Node3D.new()
			c.position = Vector3((_rng.randf() - 0.5) * 2.2, -0.3, (_rng.randf() - 0.5) * 2.2)
			c.rotation = Vector3((_rng.randf() - 0.5) * 0.5, _rng.randf() * 3.0, (_rng.randf() - 0.5) * 0.5)
			g.add_child(c)
			Geo.mi(c, body, world._crystal_mat, Vector3(0, h / 2, 0))
			Geo.mi(c, tip, world._crystal_mat, Vector3(0, h + r * 1.2, 0))
		_mesh.spires.append(Geo.merged_mesh(g))


## Switch to another world (chapter). Shaders of the new scenery are compiled by
## warm_up(), which main.gd runs behind a loading cover right after this.
func set_world(id: String) -> void:
	if world.biome_id == id:
		return
	clear_lane()
	world.clear()
	remove_child(world)  # out of the scene now, so two skies never overlap
	world.queue_free()
	world = World.new()
	add_child(world)
	world.setup(id)
	_make_lane_meshes()
	apply_gfx()
	world.set_res(res_factor)


func set_ship(id: String) -> void:
	ship_id = id
	if craft:
		craft.queue_free()
	craft = Node3D.new()
	add_child(craft)
	var body := Ships.build(id)
	body.scale = Vector3.ONE * SHIP_SCALE
	craft.add_child(body)
	craft.set_meta("body", body)
	_thrusters = []
	for c in body.get_children():
		if c is Sprite3D:
			_thrusters.append(c)
	_flare_glow = Geo.glow_sprite(craft, Color("#ffcf6a"), 6.0, Vector3(0, 0, 0.6))
	_flare_glow.visible = false
	# golden sparks streaming behind the craft during a Flare Dash
	_flare_fx = CPUParticles3D.new()
	_flare_fx.emitting = false
	_flare_fx.amount = 40
	_flare_fx.lifetime = 0.35
	_flare_fx.local_coords = true
	_flare_fx.direction = Vector3(0, 0, 1)
	_flare_fx.spread = 12
	_flare_fx.initial_velocity_min = 8
	_flare_fx.initial_velocity_max = 14
	_flare_fx.gravity = Vector3.ZERO
	_flare_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_flare_fx.emission_sphere_radius = 0.9
	_flare_fx.mesh = Geo.box(0.07, 0.07, 0.9)
	_flare_fx.material_override = Geo.unshaded(Color("#ffc24a"), 4.0)
	_flare_fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flare_fx.position = Vector3(0, 0, 1.0)
	craft.add_child(_flare_fx)
	craft.position = Vector3(_x, FLY_Y, _z)


## Hangar / score-card showroom: a glowing ring stage under the craft and two
## lights of its own (warm key from the camera side, cyan rim from behind), so the
## craft stands out from the dunes. Hidden while flying.
var _stage: Node3D


func _make_stage() -> void:
	_stage = Node3D.new()
	add_child(_stage)
	var glow := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(9, 9)
	glow.mesh = pm
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec4 col : source_color;
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float a = smoothstep(1.0, 0.0, r) * 0.55 + smoothstep(0.03, 0.0, abs(r - 0.7)) * 1.4 + smoothstep(0.02, 0.0, abs(r - 0.52)) * 0.8;
	ALBEDO = col.rgb * a;
}"""
	var gm := ShaderMaterial.new()
	gm.shader = sh
	gm.set_shader_parameter("col", Color("#ffb347"))
	glow.material_override = gm
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.position.y = -1.55
	_stage.add_child(glow)
	# the showroom: a dark bay around the stage with a warm horizon band and light ribs
	var bay := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 24.0
	cm.bottom_radius = 24.0
	cm.height = 60.0
	cm.flip_faces = true
	cm.radial_segments = 48
	bay.mesh = cm
	var bs := Shader.new()
	bs.code = """shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float y = lp.y;
	vec3 c = mix(vec3(0.03, 0.025, 0.06), vec3(0.05, 0.06, 0.13), smoothstep(0.0, 25.0, y));
	c += vec3(0.55, 0.22, 0.16) * exp(-pow((y - 1.0) / 3.5, 2.0)) * 0.55;
	float ang = atan(lp.x, lp.z);
	float rib = smoothstep(0.92, 1.0, abs(sin(ang * 12.0)));
	c += vec3(0.25, 0.85, 1.0) * rib * 0.18 * smoothstep(14.0, 0.0, abs(y - 3.0));
	ALBEDO = c;
}"""
	var bmat := ShaderMaterial.new()
	bmat.shader = bs
	bay.material_override = bmat
	bay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bay.position.y = 18.0
	_stage.add_child(bay)
	var floor := MeshInstance3D.new()
	var fm := PlaneMesh.new()
	fm.size = Vector2(50, 50)
	floor.mesh = fm
	var fs := Shader.new()
	fs.code = """shader_type spatial;
render_mode unshaded, fog_disabled;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	vec2 g = abs(fract(lp.xz / 2.0 + 0.5) - 0.5);
	float line = smoothstep(0.035, 0.0, min(g.x, g.y));
	float fade = smoothstep(22.0, 3.0, length(lp.xz));
	ALBEDO = vec3(0.035, 0.03, 0.06) + vec3(0.3, 0.75, 0.9) * line * fade * 0.22;
}"""
	var fmat := ShaderMaterial.new()
	fmat.shader = fs
	floor.material_override = fmat
	floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	floor.position.y = -1.6
	_stage.add_child(floor)
	var key := OmniLight3D.new()
	key.light_color = Color("#fff1dc")
	key.light_energy = 3.2
	key.omni_range = 16.0
	key.position = Vector3(2.5, 3.5, 6.0)
	_stage.add_child(key)
	var fill := OmniLight3D.new()
	fill.light_color = Color("#ffd7a0")
	fill.light_energy = 1.4
	fill.omni_range = 12.0
	fill.position = Vector3(-4.0, 0.5, 4.0)
	_stage.add_child(fill)
	var rim := OmniLight3D.new()
	rim.light_color = Color("#7ff6ff")
	rim.light_energy = 4.0
	rim.omni_range = 10.0
	rim.position = Vector3(0, 2.5, -4.5)
	_stage.add_child(rim)
	_stage.visible = false


func _body() -> Node3D:
	return craft.get_meta("body")


# ------------------------------------------------------------------ run control

var practice_crashes := 0


func start(test := false, practise := false) -> void:
	practice = practise
	practice_crashes = 0
	_res_acc = 0.0
	_res_n = 0
	_res_t = 0.0
	clear_lane()
	mode = "play"
	if _stage:
		_stage.visible = false
	state = "play"
	test_fly = test
	stats = Save.stats(ship_id)
	dist = 0.0
	_z = 0.0
	_x = 0.0
	_vx = 0.0
	_target_x = 0.0
	sun = 1.0
	run_shards = 0
	flare = 0.5
	flare_t = 0.0
	heat = 0.0
	overheated = false
	hull_max = Rules.shield_hits(stats[3])
	hull = hull_max
	combo = 0
	continued = false
	reason = ""
	var w: Dictionary = Rules.WORLDS[Rules.world_index(Save.world)]
	_goal = w.goal
	next_gate = _goal
	gates = 0
	kills = 0
	skims = 0
	_next_row = 70.0
	_safe_x = 0.0
	_next_beam = 260.0
	_reserved_until = 0.0
	_radio_done = {}
	_low_warned = false
	_invuln = 1.0
	_hop_t = -1.0
	_hop_cd = 0.0
	hop_y = 0.0
	shots_fired = 0
	smashes = 0
	hops = 0
	flares_used = 0
	tutorial = not Save.tutorial_done
	base_d = 0.0
	world.clear()
	world.set_sun(1.0)
	craft.visible = true
	craft.position = Vector3(0, FLY_Y, 0)
	if not tutorial:
		if world.sea:
			_say("start", "ORA: The Crystal Sea. Stay low over the water and weave through the spires. Skim them close for a combo.")
		else:
			_say("start", "ORA: Sunrunner, the light is fading over Haven. Fly west, catch every shard, and don't stop.")


func show_mode(m: String) -> void:
	mode = m
	state = "idle"
	craft.visible = true
	_flare_glow.visible = false
	_flare_fx.emitting = false
	Audio.engine(0)
	clear_lane()
	world.set_sun(0.85 if m == "menu" else 0.95)
	_body().rotation = Vector3.ZERO
	if _stage:
		_stage.visible = m == "hangar" or m == "showcase"


func clear_lane() -> void:
	for o in _objs:
		if o.node != null and is_instance_valid(o.node):
			o.node.queue_free()
	_objs.clear()
	if _shard_mm:
		_shard_mm.multimesh.visible_instance_count = 0
	for b in _bolts:
		b.node.queue_free()
	_bolts.clear()


## Called after a reward video: the sun lifts back up and the way ahead is cleared.
func continue_run() -> void:
	continued = true
	state = "play"
	sun = minf(1.0, maxf(sun, 0.0) + Rules.CONTINUE_SUN)
	_invuln = 2.5
	world.set_sun(sun)
	for o in _objs.duplicate():
		if o.z < dist + 140.0 and o.kind != "shard" and o.kind != "beam" and o.kind != "gate":
			_remove(o)
	craft.visible = true
	Audio.play("sunrise")
	popup.emit("THE SUN RISES  +15 s", Color("#ffd27a"))


func finish() -> void:
	state = "over"
	Audio.engine(0)
	_settle_res()


# ------------------------------------------------------------------ input

func _input(e: InputEvent) -> void:
	if mode != "play" or state != "play":
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			for r in steer_block:
				if r.has_point(e.position):
					return
			_steer_index = e.index
		elif e.index == _steer_index:
			_steer_index = -1
	elif e is InputEventScreenDrag and e.index == _steer_index:
		var w := get_viewport().get_visible_rect().size.x
		# a quick flick upwards = Sky Hop
		var vh := get_viewport().get_visible_rect().size.y
		var now := Time.get_ticks_msec()
		if now - _flick_t > 250 or e.relative.y > 0.0:
			_flick_t = now
			_flick_dy = 0.0
			_flick_dx = 0.0
		_flick_dy += e.relative.y
		_flick_dx += absf(e.relative.x)
		if _flick_dy < -vh * 0.05 and -_flick_dy > _flick_dx * 1.2:
			_flick_dy = 0.0
			hop()
		if Save.tilt:
			return
		_target_x = clampf(_target_x + e.relative.x / w * LANE * 2.6, -LANE, LANE)


func _key_steer(delta: float) -> void:
	if Save.tilt:
		# tilt the phone: right edge down = fly right. Small tilts are ignored, about
		# 25 degrees reaches the edge of the lane.
		var g := Input.get_gravity()
		if g.length_squared() < 0.01:
			g = Input.get_accelerometer()
		var ax := g.x
		if not is_finite(ax):
			ax = 0.0  # a sensor glitch must never put NaN into the craft's position
		var k := clampf(signf(ax) * maxf(0.0, absf(ax) - 0.4) / 3.8, -1.0, 1.0)
		_target_x = lerpf(_target_x, k * LANE, 1.0 - exp(-10.0 * delta))
	var k := Input.get_axis("ui_left", "ui_right")
	if k != 0.0:
		_target_x = clampf(_target_x + k * 26.0 * delta, -LANE, LANE)
	if Input.is_key_pressed(KEY_SPACE):
		fire_held = true
	if Input.is_key_pressed(KEY_F):
		use_flare()
	if Input.is_key_pressed(KEY_UP):
		hop()


## Swipe up: the craft hops over Prism Barriers and Gloam drones (not the tall rocks).
func hop() -> bool:
	if state != "play" or _hop_t >= 0.0 or _hop_cd > 0.0:
		return false
	_hop_t = 0.0
	_hop_cd = 2.0
	hops += 1
	Audio.play("skim", -2.0, 0.7)
	popup.emit("SKY HOP", Color("#8ff8ff"))
	return true


## The guided first flight is over: obstacles and the sunset start from here.
func end_tutorial() -> void:
	if not tutorial:
		return
	tutorial = false
	base_d = dist
	_next_row = dist + 120.0
	_next_beam = dist + 260.0
	Save.tutorial_done = true
	Save.save_game()
	_say("start", "ORA: Nice flying, Sunrunner. Now the sun starts to sink. Catch every shard and don't stop.")


func use_flare() -> bool:
	if state != "play" or flare < 1.0 or flare_t > 0.0:
		return false
	flare = 0.0
	flares_used += 1
	flare_t = Rules.FLARE_TIME
	sun = minf(1.0, sun + 0.04)
	Audio.play("flare")
	popup.emit("FLARE DASH", Color("#ffd27a"))
	_shake = 0.5
	# shock ring that grows out from the craft
	var ring := MeshInstance3D.new()
	ring.mesh = Geo.torus(1.6, 0.08, 32)
	var rm := Geo.unshaded(Color("#ffcf6a"), 2.0)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = rm
	ring.rotation.x = PI / 2
	craft.add_child(ring)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * 3.5, 0.5)
	tw.tween_property(rm, "albedo_color:a", 0.0, 0.5)
	tw.chain().tween_callback(ring.queue_free)
	_flare_fx.emitting = true
	return true


# ------------------------------------------------------------------ frame

## Auto resolution (Shubham's choice, 2026-12-08): phones that keep up draw the 3D at
## the full size of their graphics level. Only when frames are slow (under ~50 fps for
## 2 s) is the 3D drawn a little smaller, step by step, never below 55 % of it; when
## the phone has room again it climbs back. Buttons and text are never affected.
var res_factor := 1.0
var _res_acc := 0.0
var _res_n := 0
var _res_t := 0.0


const RES_STEPS := [1.0, 0.85, 0.7, 0.55]
var _res_i := 0


func _auto_res(real_delta: float) -> void:
	# Only MEASURE while flying. Changing the 3D size re-creates the picture buffers,
	# and doing that mid-flight is the prime suspect for the crashes on Mali tablets
	# (the crash notes all show the size already stepped down). The size changes at
	# most one step per flight, after the flight ends (see finish()), and is saved.
	_res_t += real_delta
	if _res_t < 5.0:
		return  # skip the first seconds (loading, warm-up hitches)
	_res_acc += real_delta
	_res_n += 1


## After a flight: one resolution step down if it ran slow, up if it ran easily.
func _settle_res() -> void:
	if _res_n < 120:
		return
	var avg := _res_acc / _res_n
	var i := _res_i
	if avg > 0.021 and i < RES_STEPS.size() - 1:
		i += 1
	elif avg < 0.0145 and i > 0:
		i -= 1
	if i != _res_i:
		_apply_res(i)
		Save.res_step = i
		Save.save_game()


func _apply_res(i: int) -> void:
	_res_i = clampi(i, 0, RES_STEPS.size() - 1)
	res_factor = RES_STEPS[_res_i]
	world.set_res(res_factor)


func _process(delta: float) -> void:
	if mode == "play" and state == "play":
		_auto_res(delta)
	delta = minf(delta, 0.05)
	_t += delta
	match mode:
		"menu":
			_cruise(delta)
		"hangar":
			_turntable(delta)
		"showcase":
			_turntable(delta, true)
		"play":
			if state == "play":
				_key_steer(delta)
				_play(delta)
			elif state == "dead":
				_camera(delta)
	_thruster_flicker()


func _cruise(delta: float) -> void:
	_z -= 26.0 * delta
	_x = sin(_t * 0.35) * 5.0
	craft.position = Vector3(_x, FLY_Y + 1.2 + sin(_t * 1.3) * 0.25, _z)
	_body().rotation = Vector3(0, 0, -cos(_t * 0.35) * 0.25)
	var a := _t * 0.08
	var p := craft.position + Vector3(sin(a) * 6.0 + 3.0, 0.2, -cos(a) * 2.5 - 8.0)
	cam.fov = 55
	cam.look_at_from_position(p, craft.position + Vector3(0, -2.6, 2.0))
	world.stream(_z)
	world.follow_sun(craft.position)


## Craft hovering and slowly turning. [param high] frames it near the top of the
## screen (score card), otherwise in the middle (hangar).
func _turntable(delta: float, high := false) -> void:
	_body().rotation.y += delta * 0.5
	_body().rotation.z = 0
	craft.position = Vector3(0, FLY_Y + 2.0 + sin(_t * 1.3) * 0.15, _z)
	_stage.position = Vector3(0, FLY_Y + 2.0, _z)
	if high:
		cam.fov = 40
		cam.look_at_from_position(craft.position + Vector3(0, 3.0, 13.0), craft.position + Vector3(0, -3.4, 0))
	else:
		cam.fov = 36
		cam.look_at_from_position(_stage.position + Vector3(0, 2.2, 9.5), _stage.position + Vector3(0, -1.5, 0))
	world.stream(_z)
	world.follow_sun(craft.position)




static func default_gfx() -> int:
	return 2


func gfx_level() -> int:
	return Save.graphics if Save.graphics >= 0 else default_gfx()


func apply_gfx() -> void:
	world.apply_gfx(gfx_level())
	cam.far = [500.0, 650.0, 900.0][gfx_level()]


## Slowest time (microseconds) of each part of a frame, for tests/perf.tscn.
var prof := {}


func _prof(k: String, us: int) -> void:
	if us > prof.get(k, [0])[0]:
		prof[k] = [us, int(dist)]


func _play(delta: float) -> void:

	# speed and position
	speed = Rules.speed(stats[0], dist)
	in_beam = false
	for o in _objs:
		if o.kind == "beam" and dist > o.z0 and dist < o.z1 and absf(_x - o.x) < 2.6:
			in_beam = true
			break
	var sp := speed * (1.18 if in_beam else 1.0) * (1.45 if flare_t > 0.0 else 1.0)
	_z -= sp * delta
	dist = -_z
	var follow := Rules.handling(stats[1])
	var nx := lerpf(_x, _target_x, 1.0 - exp(-follow * delta))
	_vx = (nx - _x) / delta
	_x = nx
	_hop_cd = maxf(0.0, _hop_cd - delta)
	var pitch := 0.0
	if _hop_t >= 0.0:
		_hop_t += delta
		var k := clampf(_hop_t / HOP_TIME, 0.0, 1.0)
		var rise := 0.25  # share of the hop spent going up
		if k < rise:
			var u := k / rise
			hop_y = (1.0 - (1.0 - u) * (1.0 - u)) * HOP_HEIGHT  # fast up, easing into the top
			pitch = 0.45 * (1.0 - u)
		else:
			var u := (k - rise) / (1.0 - rise)
			hop_y = (1.0 - u * u) * HOP_HEIGHT  # hang a moment, then drop
			pitch = -0.3 * u
		if k >= 1.0:
			_hop_t = -1.0
			hop_y = 0.0
	craft.position = Vector3(_x, FLY_Y + hop_y + sin(_t * 2.0) * 0.12, _z)
	_body().rotation = Vector3(pitch, -clampf(_vx * 0.012, -0.25, 0.25), -clampf(_vx * 0.035, -0.9, 0.9))

	# sunlight
	if flare_t <= 0.0 and not tutorial and not practice:
		sun -= Rules.drain(stats[2], dist) * delta
	drained = false
	if in_beam:
		sun = minf(1.0, sun + 0.03 * delta)
		flare = minf(1.0, flare + Rules.flare_rate(ship_id) * delta)
	flare_t = maxf(0.0, flare_t - delta)
	_flare_glow.visible = flare_t > 0.0
	_flare_glow.modulate.a = 0.45 + 0.15 * sin(_t * 30.0)
	if flare_t <= 0.0 and _flare_fx.emitting:
		_flare_fx.emitting = false
	_invuln = maxf(0.0, _invuln - delta)
	_combo_t -= delta
	if _combo_t <= 0.0:
		combo = 0

	# weapons
	_fire_cd -= delta
	heat = maxf(0.0, heat - 0.42 * delta)
	if overheated and heat < 0.3:
		overheated = false
	if fire_held and not overheated and _fire_cd <= 0.0:
		_shoot()
	var t0 := Time.get_ticks_usec()
	_move_bolts(delta)
	var t1 := Time.get_ticks_usec()
	_spawn()
	var t2 := Time.get_ticks_usec()
	_update_objs(delta)
	_draw_shards(delta)
	var t3 := Time.get_ticks_usec()
	_prof("bolts", t1 - t0)
	_prof("spawn", t2 - t1)
	_prof("objs", t3 - t2)
	if sun < 0.2 and not _low_warned:
		_low_warned = true
		Audio.play("warn")
		_say("low", "ORA: The sun is touching the dunes! Grab shards, now!")
	if sun > 0.3:
		_low_warned = false
	var rd := dist - base_d
	if tutorial:
		pass
	elif rd > 1000 and not _radio_done.has("k1"):
		_say("k1", "ORA: Good flying. The Makers' Dawn Gate is out there at %d m." % int(_goal))
	if not tutorial and rd > 500 and not _radio_done.has("drone"):
		_say("drone", "ORA: Gloam drones ahead. They drink sunlight. Hold FIRE to shoot them down.")
	if not tutorial and rd > 200 and not _radio_done.has("prism"):
		_say("prism", "ORA: Prism Barriers! Fly through the gap, swipe up to hop over, or charge FLARE in the golden lanes and smash through.")
	var t4 := Time.get_ticks_usec()
	world.set_sun(sun)
	world.stream(_z)
	_prof("stream", Time.get_ticks_usec() - t4)
	world.follow_sun(craft.position)
	_camera(delta)
	Audio.engine(1.0, 0.8 + sp / 160.0)
	if sun <= 0.0:
		sun = 0.0
		_die("sunset")


func _camera(delta: float) -> void:
	var sp := speed * (1.45 if flare_t > 0.0 else 1.0)
	var target := Vector3(_x * 0.82, FLY_Y + 4.6 + hop_y * 0.6, _z + 11.5)
	var shake := Vector3.ZERO
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 1.6)
		shake = Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * 0.5
	cam.fov = lerpf(cam.fov, 62.0 + clampf((sp - 45.0) * 0.25, 0.0, 16.0), 1.0 - exp(-3.0 * delta))
	cam.look_at_from_position(target + shake, Vector3(_x * 0.9, FLY_Y + 0.2 + hop_y * 0.5, _z - 26.0))
	cam.rotation.z = -clampf(_vx * 0.004, -0.1, 0.1)
	# speed lines: thicker and brighter the faster you go (and in a Flare Dash)
	var k := clampf((sp - 40.0) / 50.0, 0.0, 1.0)
	_streaks.visible = k > 0.02
	_streak_mat.albedo_color.a = 0.08 + 0.32 * k
	_streaks.speed_scale = 0.6 + k * 1.2


var _streaks: CPUParticles3D
var _streak_mat: StandardMaterial3D
var _vignette: TextureRect


## Cinematic touches that cost almost nothing: thin light streaks rushing past the
## camera at speed, and a soft dark vignette that frames the picture.
func _make_speed_fx() -> void:
	_streaks = CPUParticles3D.new()
	_streaks.amount = 36
	_streaks.lifetime = 0.55
	_streaks.local_coords = true
	_streaks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_streaks.emission_box_extents = Vector3(9, 6, 1)
	_streaks.position = Vector3(0, 0, -34)
	_streaks.direction = Vector3(0, 0, 1)
	_streaks.spread = 0.0
	_streaks.gravity = Vector3.ZERO
	_streaks.initial_velocity_min = 55.0
	_streaks.initial_velocity_max = 75.0
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 1))
	g.add_point(0.8, Color(1, 1, 1, 0.6))
	_streaks.color_ramp = g
	var bm := BoxMesh.new()
	bm.size = Vector3(0.03, 0.03, 3.2)
	_streak_mat = StandardMaterial3D.new()
	_streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_streak_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_streak_mat.vertex_color_use_as_albedo = true
	_streak_mat.albedo_color = Color(1.0, 0.86, 0.66, 0.2)
	_streak_mat.disable_fog = true
	bm.material = _streak_mat
	_streaks.mesh = bm
	_streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_streaks.visible = false
	cam.add_child(_streaks)
	var cl := CanvasLayer.new()
	cl.layer = -1
	add_child(cl)
	var gv := Gradient.new()
	gv.set_color(0, Color(0, 0, 0, 0))
	gv.set_color(1, Color(0.02, 0.0, 0.06, 0.55))
	gv.add_point(0.55, Color(0, 0, 0, 0))
	var t := GradientTexture2D.new()
	t.gradient = gv
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.45)
	t.fill_to = Vector2(1.15, 0.45)
	t.width = 128
	t.height = 128
	_vignette = TextureRect.new()
	_vignette.texture = t
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(_vignette)


func _thruster_flicker() -> void:
	var k := 0.9 + 0.2 * sin(_t * 47.0) + (0.6 if flare_t > 0.0 else 0.0) + (0.25 if in_beam else 0.0)
	for t in _thrusters:
		if is_instance_valid(t):
			t.scale = Vector3.ONE * k * 0.55


func _say(key: String, text: String) -> void:
	_radio_done[key] = true
	radio.emit(text)


# ------------------------------------------------------------------ the lane

func _spawn() -> void:
	while _next_row < dist + VIEW:
		var d := _next_row
		var diff := clampf((d - base_d) / 4000.0, 0.0, 1.0)
		# the safe corridor wanders across the lane
		_safe_x = clampf(_safe_x + _rng.randf_range(-7.0, 7.0), -LANE + 3.0, LANE - 3.0)
		if d >= next_gate - 60.0 and d < next_gate + 40.0:
			if not _has_gate_near(next_gate):
				_add_gate(next_gate)
			_next_row += 30.0
			continue
		if d > _next_beam:
			_add_beam(d)
			_next_beam = d + _rng.randf_range(380.0, 520.0)
		var roll := _rng.randf()
		if tutorial:
			_add_shard_line(d)
			_next_row += 30.0
			continue
		if d - base_d > 600.0 and flare >= 1.0 and roll < 0.12:
			_add_barrier(d, diff, true)
		elif d - base_d > 220.0 and roll < 0.2 + diff * 0.12:
			_add_barrier(d, diff)
		elif d - base_d > 480.0 and roll < 0.38 + diff * 0.12:
			_add_drones(d, diff)
			_add_obstacles(d, diff, 1)
		else:
			_add_obstacles(d, diff, 1 + int(_rng.randf() * (2.0 + diff * 3.0)))
		if _rng.randf() < 0.55:
			_add_shard_line(d)
		_next_row += lerpf(34.0, 20.0, diff) + _rng.randf() * 10.0


func _blocked_by_beam(d: float, x: float, r: float) -> bool:
	return d < _reserved_until and absf(x - _reserved_x) < r + 4.0


func _add_obstacles(d: float, diff: float, n: int) -> void:
	for i in n:
		var x := 0.0
		var ok := false
		for tries in 8:
			x = _rng.randf_range(-LANE - 2.0, LANE + 2.0)
			if absf(x - _safe_x) > 6.5 - diff * 1.5:
				ok = true
				break
		if not ok:
			continue
		var z := d + _rng.randf_range(-4.0, 4.0)
		if _blocked_by_beam(z, x, 3.0):
			continue
		var mi := MeshInstance3D.new()
		var r := 0.0
		if world.sea:
			# Crystal Sea: tall crystal spires standing in the water
			var sc := _rng.randf_range(1.3, 2.0)
			mi.mesh = _mesh.spires[_rng.randi() % _mesh.spires.size()]
			mi.scale = Vector3(sc, sc * _rng.randf_range(1.0, 1.5), sc)
			r = 1.5 * sc
		elif _rng.randf() < 0.65:
			var p: Array = _mesh.pillars[_rng.randi() % _mesh.pillars.size()]
			mi.mesh = p[0]
			mi.material_override = world._strata_vc()
			r = p[1] * 1.05
			mi.scale = Vector3(1, _rng.randf_range(0.8, 1.4), 1)
		else:
			mi.mesh = _mesh.spires[_rng.randi() % _mesh.spires.size()]
			r = 1.7
		mi.rotation.y = _rng.randf() * TAU
		mi.position = Vector3(x, world.height(x, -z) - 0.6, -z)
		add_child(mi)
		_objs.append({"kind": "rock", "node": mi, "x": x, "z": z, "r": r, "passed": false})


## A Prism Barrier across the lane. Normally it has a gap to fly through; a [param full]
## wall has none: smash it with a Flare Dash or Sky Hop over it.
func _add_barrier(d: float, diff: float, full := false) -> void:
	var gap := 0.0 if full else lerpf(8.0, 5.5, diff)
	var gx := 0.0 if full else clampf(_safe_x, -LANE + gap, LANE - gap)
	var g := Node3D.new()
	g.position = Vector3(0, 0, -d)
	add_child(g)
	var h := 9.0
	var segs := [[-LANE - 6.0, LANE + 6.0]] if full else [[-LANE - 6.0, gx - gap / 2.0], [gx + gap / 2.0, LANE + 6.0]]
	for seg in segs:
		var a: float = seg[0]
		var b: float = seg[1]
		if b - a < 0.5:
			continue
		var y0 := world.height((a + b) / 2.0, -d) - 0.5
		Geo.mi(g, Geo.box(b - a, h, 0.25), _m.prism, Vector3((a + b) / 2.0, y0 + h / 2.0, 0))
		for px in [a, b]:
			Geo.mi(g, Geo.box(0.7, h + 1.0, 0.7), _m.post, Vector3(px, y0 + (h + 1.0) / 2.0, 0))
			Geo.mi(g, Geo.box(0.18, h, 0.75), _m.post_light, Vector3(px, y0 + h / 2.0, 0))
		Geo.mi(g, Geo.box(b - a, 0.3, 0.4), _m.post, Vector3((a + b) / 2.0, y0 + h, 0))
	_objs.append({"kind": "barrier", "node": g, "x": gx, "z": d, "gap": gap, "r": 0.6, "passed": false, "full": full, "warned": false})
	# shards guide you through the gap
	for k in 4:
		_add_shard(gx, d - 18.0 + k * 6.0)


func _add_drones(d: float, diff: float) -> void:
	var n := 1 + (1 if _rng.randf() < diff else 0)
	for i in n:
		var x := clampf(_safe_x + _rng.randf_range(-6.0, 6.0), -LANE, LANE)
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh.drone
		mi.position = Vector3(x, FLY_Y + 0.2, -(d + i * 14.0))
		add_child(mi)
		var eye := Geo.glow_sprite(mi, Color("#ff2a3a"), 2.6, Vector3(0, 0, 1.0))
		eye.modulate.a = 0.8
		_objs.append({"kind": "drone", "node": mi, "x": x, "z": d + i * 14.0, "r": 1.5, "hp": 2,
			"phase": _rng.randf() * TAU, "x0": x, "passed": false})


## Shards are drawn all together as one MultiMesh (one draw call for all of them,
## instead of one per shard).
func _add_shard(x: float, d: float) -> void:
	_objs.append({"kind": "shard", "node": null, "x": x, "z": d, "r": 1.9})


var _shard_mm: MultiMeshInstance3D
var _shard_spin := 0.0


func _make_shard_mm() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _mesh.shard
	mm.instance_count = 200
	mm.visible_instance_count = 0
	_shard_mm = MultiMeshInstance3D.new()
	_shard_mm.multimesh = mm
	_shard_mm.material_override = _m.shard
	_shard_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shard_mm.custom_aabb = AABB(Vector3(-1e5, -1e3, -1e6), Vector3(2e5, 2e3, 2e6))
	add_child(_shard_mm)


func _draw_shards(delta: float) -> void:
	_shard_spin += delta * 3.0
	var mm := _shard_mm.multimesh
	var b := Basis(Vector3.UP, _shard_spin)
	var i := 0
	for o in _objs:
		if o.kind == "shard" and i < mm.instance_count:
			mm.set_instance_transform(i, Transform3D(b, Vector3(o.x, FLY_Y, -o.z)))
			i += 1
	mm.visible_instance_count = i


func _add_shard_line(d: float) -> void:
	var n := 4 + _rng.randi() % 4
	var x := _safe_x
	var wave := _rng.randf() < 0.4
	for k in n:
		var xx := x + (sin(k * 0.9) * 3.0 if wave else 0.0)
		_add_shard(clampf(xx, -LANE, LANE), d - 6.0 + k * 5.0)


func _add_beam(d: float) -> void:
	var length := _rng.randf_range(80.0, 120.0)
	var x := clampf(_safe_x, -LANE + 3.0, LANE - 3.0)
	_reserved_until = d + length + 10.0
	_reserved_x = x
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 24
	var w := 2.4
	for i in steps:
		var z0 := d + length * i / steps
		var z1 := d + length * (i + 1) / steps
		var y0 := world.height(x, -z0) + 0.25
		var y1 := world.height(x, -z1) + 0.25
		var a := Vector3(x - w, y0, -z0)
		var b := Vector3(x + w, y0, -z0)
		var c := Vector3(x - w, y1, -z1)
		var dd := Vector3(x + w, y1, -z1)
		var fade0 := minf(1.0, minf(float(i) / 3.0, float(steps - i) / 3.0))
		var fade1 := minf(1.0, minf(float(i + 1) / 3.0, float(steps - i - 1) / 3.0))
		for v in [[a, 0.0, fade0], [c, 0.0, fade1], [b, 1.0, fade0], [b, 1.0, fade0], [c, 0.0, fade1], [dd, 1.0, fade1]]:
			st.set_color(Color(1, 1, 1, v[2]))
			st.set_uv(Vector2(v[1], 0.5))
			st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _m.beam
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# a few light pillars along the lane
	for k in 4:
		var zz := d + length * (k + 0.5) / 4.0
		var sp := Geo.glow_sprite(mi, Color("#ffd27a"), 5.0, Vector3(x, world.height(x, -zz) + 1.6, -zz))
		sp.modulate.a = 0.45
	_objs.append({"kind": "beam", "node": mi, "x": x, "z": d + length, "z0": d, "z1": d + length, "r": 0.0})
	for k in int(length / 9.0):
		_add_shard(x, d + 6.0 + k * 9.0)


func _has_gate_near(d: float) -> bool:
	for o in _objs:
		if o.kind == "gate" and absf(o.z - d) < 1.0:
			return true
	return false


func _add_gate(d: float) -> void:
	var g := Node3D.new()
	g.position = Vector3(0, 0, -d)
	add_child(g)
	var R := 15.0
	var y0 := 4.0
	Geo.mi(g, Geo.torus(R, 0.9, 40), _m.gate, Vector3(0, y0, 0), Vector3(PI / 2, 0, 0))
	Geo.mi(g, Geo.torus(R + 1.6, 0.25, 40), _m.gate, Vector3(0, y0, 0), Vector3(PI / 2, 0, 0))
	for s in [-1.0, 1.0]:
		var mx: float = s * (R + 5.0)
		var mo := Node3D.new()
		mo.position = Vector3(mx, world.height(mx, -d) + 9.0, 0)
		g.add_child(mo)
		Geo.mi(mo, Geo.box(4.0, 22.0, 2.4), _m.gate_obs)
		Geo.mi(mo, Geo.box(1.0, 18.0, 2.5), _m.gate)
	var inner := Geo.glow_sprite(g, Color("#ffcf6a"), R * 2.6, Vector3(0, y0, 0))
	inner.modulate.a = 0.4
	_objs.append({"kind": "gate", "node": g, "x": 0.0, "z": d, "r": 0.0, "passed": false})


func _remove(o: Dictionary) -> void:
	if o.node != null and is_instance_valid(o.node):
		o.node.queue_free()
	_objs.erase(o)


func _update_objs(delta: float) -> void:
	for o in _objs.duplicate():
		var dz: float = o.z - dist  # metres ahead of the craft (negative = behind)
		if dz < -30.0 and o.kind != "beam" or (o.kind == "beam" and dist > o.z1 + 30.0):
			_remove(o)
			continue
		match o.kind:
			"shard":
				if absf(dz) < o.r and absf(o.x - _x) < o.r and hop_y < 3.0:
					_collect(o)
			"rock":
				if absf(dz) < o.r * 0.8 + 0.6:
					if absf(o.x - _x) < o.r + HALF_W * 0.85:
						_hit(o)
				elif dz < 0.0 and not o.passed:
					o.passed = true
					var gap: float = absf(o.x - _x) - o.r - HALF_W
					if gap < 1.5 and gap > -0.2:
						_skim()
			"barrier":
				if not o.warned and dz < 110.0 and dz > 0.0:
					o.warned = true
					if o.full and flare >= 1.0:
						popup.emit("WALL! TAP FLARE", Color("#ffd27a"))
					elif o.full:
						popup.emit("WALL! SWIPE UP", Color("#8ff8ff"))
					elif flare >= 1.0:
						popup.emit("FLARE READY", Color("#ffd27a"))
				if dz < 0.6 and not o.passed:
					o.passed = true
					if hop_y > 6.0:
						run_shards += 2
						popup.emit("OVER THE TOP  +2", Color("#8ff8ff"))
					elif absf(_x - o.x) > o.gap / 2.0 - HALF_W * 0.7:
						if flare_t > 0.0:
							_smash(o)
						elif o.get("tut", false):
							_smash(o)
							popup.emit("USE FLARE NEXT TIME", Color("#ffd27a"))
						else:
							_hit(o)
					elif absf(_x - o.x) > o.gap / 2.0 - HALF_W - 1.2:
						_skim()
			"drone":
				o.phase += delta
				o.x = clampf(o.x0 + sin(o.phase * 1.3) * 3.0, -LANE, LANE)
				o.z -= 6.0 * delta  # drifts toward you
				o.node.position = Vector3(o.x, FLY_Y + 0.3 + sin(o.phase * 2.0) * 0.5, -o.z)
				o.node.rotation.z = sin(o.phase) * 0.3
				if dz > 0.0 and dz < 34.0 and absf(o.x - _x) < 9.0:
					drained = true
					if flare_t <= 0.0:
						sun -= 0.035 * delta
				if absf(dz) < 1.6 and absf(o.x - _x) < o.r + HALF_W * 0.7 and hop_y < 3.0:
					if flare_t > 0.0:
						_kill_drone(o)
					else:
						_kill_drone(o, false)
						_hit(null)
			"gate":
				if dz < 0.0 and not o.passed:
					o.passed = true
					_gate()


func _collect(o: Dictionary) -> void:
	_remove(o)
	run_shards += 1
	sun = minf(1.0, sun + Rules.SHARD_SUN * (1.0 + stats[2] * 0.05))
	flare = minf(1.0, flare + 0.04 * (2.0 if ship_id == "wraith" else 1.0))
	Audio.play("shard", -6.0, 1.0 + minf(combo, 8) * 0.03)


func _skim() -> void:
	combo += 1
	skims += 1
	_combo_t = 3.0
	var bonus := mini(combo, 5)
	run_shards += bonus
	sun = minf(1.0, sun + 0.01)
	Audio.play("skim", -4.0, 1.0 + minf(combo, 6) * 0.05)
	popup.emit("WINGTIP SKIM  x%d" % combo if combo > 1 else "WINGTIP SKIM", Color("#8ff8ff"))


var smashes := 0


## Guided flight: a full wall ahead, to show what Flare Dash is for.
func tutorial_wall() -> void:
	flare = 1.0
	var n := _objs.size()
	_add_barrier(dist + 150.0, 0.0, true)
	_objs[n].tut = true
	_objs[n].warned = true


func _smash(o: Dictionary) -> void:
	smashes += 1
	Audio.play("glass")
	_burst(Vector3(_x, FLY_Y, -o.z), Color("#ff7fd0"))
	_remove(o)
	run_shards += 5
	popup.emit("PRISM SMASHED  +5", Color("#ff9fe0"))
	_shake = 0.4


func _hit(o) -> void:
	if _invuln > 0.0:
		return
	if flare_t > 0.0 and o != null:
		Audio.play("boom", -3.0)
		_burst(o.node.position if o.kind == "rock" else Vector3(_x, FLY_Y, -o.z), Color("#ffb060"))
		_remove(o)
		return
	if hull > 0:
		hull -= 1
		_invuln = 1.4
		_shake = 0.8
		Audio.play("crash", -6.0, 1.3)
		popup.emit("SHIELD HIT", Color("#ff6a5a"))
		if o != null:
			_burst(Vector3(_x, FLY_Y, _z), Color("#8ff8ff"))
			_remove(o)
		return
	Audio.play("crash")
	_burst(craft.position, Color("#ff8a3a"))
	if practice:
		# practice: shake it off and keep flying
		_shake = 1.0
		_invuln = 2.0
		hull = hull_max
		practice_crashes += 1
		popup.emit("CRASH  -  KEEP PRACTISING", Color("#ff9a8a"))
		if o != null:
			_remove(o)
		return
	craft.visible = false
	_shake = 1.2
	_die("crash")


func _kill_drone(o: Dictionary, reward := true) -> void:
	Audio.play("boom", -2.0)
	_burst(o.node.position, Color("#ff4050"))
	_remove(o)
	if reward:
		kills += 1
		run_shards += 3
		sun = minf(1.0, sun + 0.02)
		popup.emit("GLOAM DOWN  +3", Color("#ff8a8a"))


func _gate() -> void:
	gates += 1
	sun = 1.0
	flare = 1.0
	Audio.play("gate")
	var first := not Save.worlds_done.has(Save.world) and not practice
	if first:
		Save.worlds_done.append(Save.world)
		Save.save_game()
	run_shards += 50
	gate_reached.emit(first)
	if first:
		var w: Dictionary = Rules.WORLDS[Rules.world_index(Save.world)]
		_say("gate%d" % gates, "ORA: You did it! The Dawn Gate is open and the %s of Haven is lit again. Keep flying!" % w.district)
	else:
		_say("gate%d" % gates, "ORA: The Dawn Gate is open! The sun lifts again. Keep going, every metre lights up Haven.")
	next_gate += _goal


func _die(why: String) -> void:
	state = "dead"
	reason = why
	fire_held = false
	Audio.engine(0)
	ended.emit(why)


# ------------------------------------------------------------------ weapons

func _shoot() -> void:
	var guns: Array = _body().get_meta("guns", [])
	if guns.is_empty():
		guns = [Vector3(0, 0, -2)]
	var p: Vector3 = _body().global_transform * (guns[_gun_i % guns.size()] as Vector3)
	_gun_i += 1
	shots_fired += 1
	_fire_cd = 0.1
	heat += 0.06
	if heat >= 1.0:
		heat = 1.0
		overheated = true
	if not _m.has("bolt"):
		var col := Color(_body().get_meta("glow", Color("#8ff8ff")))
		_m.bolt = Geo.unshaded(col.lerp(Color.WHITE, 0.3), 6.0)
		_m.bolt_mesh = Geo.box(0.28, 0.28, 4.5)
		_m.bolt_col = col
	var b := MeshInstance3D.new()
	b.mesh = _m.bolt_mesh
	b.material_override = _m.bolt
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.position = p + Vector3(0, 0, -2.0)
	add_child(b)
	var g := Geo.glow_sprite(b, _m.bolt_col, 2.4, Vector3.ZERO)
	g.modulate.a = 0.9
	# muzzle flash
	var mf := Geo.glow_sprite(self, _m.bolt_col, 3.0, p)
	get_tree().create_timer(0.06).timeout.connect(mf.queue_free)
	_bolts.append({"node": b, "life": 1.1})
	Audio.play("laser", -15.0, randf_range(0.95, 1.05))


func _move_bolts(delta: float) -> void:
	for b in _bolts.duplicate():
		var n: MeshInstance3D = b.node
		# bolts fly 120 m/s faster than the craft, so you can see them go
		var step := (speed + 120.0) * delta
		var from := n.position
		n.position.z -= step
		b.life -= delta
		var hit := false
		var fz := -from.z
		for o in _objs:
			if o.kind != "drone" and o.kind != "rock":
				continue
			var ox: float = o.x
			var oz: float = o.z
			if o.kind == "drone":
				ox = o.node.position.x
				oz = -o.node.position.z
			var rad: float = 2.0 if o.kind == "drone" else o.r
			if absf(ox - from.x) < rad and oz > fz - 1.0 and oz < fz + step + 1.0:
				if o.kind == "drone":
					o.hp -= 1
					_burst(Vector3(from.x, from.y, -oz + 1.0), Color("#ffd27a"), 8)
					if o.hp <= 0:
						_kill_drone(o)
				else:
					_burst(Vector3(from.x, from.y, -oz + o.r), Color("#ffb070"), 5)
				hit = true
				break
		if hit or b.life <= 0.0:
			n.queue_free()
			_bolts.erase(b)


func _burst(p: Vector3, col: Color, amount := 26) -> void:
	var fx := CPUParticles3D.new()
	fx.one_shot = true
	fx.amount = amount
	fx.lifetime = 0.9
	fx.explosiveness = 0.95
	fx.direction = Vector3(0, 1, 0)
	fx.spread = 180
	fx.initial_velocity_min = 6
	fx.initial_velocity_max = 16
	fx.gravity = Vector3(0, -9, 0)
	fx.scale_amount_min = 0.25
	fx.scale_amount_max = 0.6
	if not _m.has("burst_mesh"):
		_m.burst_mesh = Geo.box(0.5, 0.5, 0.5)
	var key := "burst" + col.to_html()
	if not _m.has(key):
		_m[key] = Geo.unshaded(col, 3.0)
	fx.mesh = _m.burst_mesh
	fx.material_override = _m[key]
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.position = p
	add_child(fx)
	fx.emitting = true
	var flash := Geo.glow_sprite(self, col, 10.0, p)
	var tw := create_tween()
	tw.tween_property(flash, "modulate:a", 0.0, 0.5)
	tw.tween_callback(flash.queue_free)
	get_tree().create_timer(1.5).timeout.connect(fx.queue_free)
