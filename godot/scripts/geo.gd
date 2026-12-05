class_name Geo
## Small mesh helpers used to build ships and world props in code (no model files,
## which keeps the download small).


## A flat 2D outline (x, forward) extruded upward. Forward (+y in the outline) points
## to -z, the way the craft flies. [param mirror_x] = -1 builds the left-hand copy.
static func extrude(pts: PackedVector2Array, depth: float, bevel := 0.0, mirror_x := 1.0) -> ArrayMesh:
	var y0 := -bevel
	var y1 := depth + bevel
	var poly := PackedVector2Array()
	for p in pts:
		poly.append(Vector2(p.x * mirror_x, -p.y))  # outline in x/z
	# keep a consistent winding
	if Geometry2D.is_polygon_clockwise(poly):
		poly.reverse()
	var tri := Geometry2D.triangulate_polygon(poly)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var cx := Vector2.ZERO
	for p in poly:
		cx += p
	cx /= poly.size()
	var ym := (y0 + y1) * 0.5
	# top (y1) and bottom (y0)
	for i in range(0, tri.size(), 3):
		var a := poly[tri[i]]
		var b := poly[tri[i + 1]]
		var c := poly[tri[i + 2]]
		_tri(st, Vector3(a.x, y1, a.y), Vector3(c.x, y1, c.y), Vector3(b.x, y1, b.y), Vector3(a.x, ym, a.y))
		_tri(st, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(c.x, y0, c.y), Vector3(a.x, ym, a.y))
	# sides
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var a0 := Vector3(a.x, y0, a.y)
		var b0 := Vector3(b.x, y0, b.y)
		var a1 := Vector3(a.x, y1, a.y)
		var b1 := Vector3(b.x, y1, b.y)
		var mid := (a + b) * 0.5
		var out := Vector2(b.y - a.y, a.x - b.x)  # perpendicular to the edge
		if out.dot(mid - cx) < 0.0:
			out = -out
		var cc := Vector3(mid.x - out.x, ym, mid.y - out.y)
		_tri(st, a0, a1, b1, cc)
		_tri(st, a0, b1, b0, cc)
	st.generate_normals()
	return st.commit()


## Outline in (back, up) extruded sideways: fins and sails.
static func fin(pts: PackedVector2Array, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var poly := pts.duplicate()
	if Geometry2D.is_polygon_clockwise(poly):
		poly.reverse()
	var tri := Geometry2D.triangulate_polygon(poly)
	var x0 := -depth * 0.5
	var x1 := depth * 0.5
	for i in range(0, tri.size(), 3):
		var a := poly[tri[i]]
		var b := poly[tri[i + 1]]
		var c := poly[tri[i + 2]]
		_tri(st, Vector3(x1, a.y, a.x), Vector3(x1, b.y, b.x), Vector3(x1, c.y, c.x), Vector3(0, a.y, a.x))
		_tri(st, Vector3(x0, a.y, a.x), Vector3(x0, c.y, c.x), Vector3(x0, b.y, b.x), Vector3(0, a.y, a.x))
	var fc := Vector2.ZERO
	for p in poly:
		fc += p
	fc /= poly.size()
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var mid := (a + b) * 0.5
		var out := Vector2(b.y - a.y, a.x - b.x)
		if out.dot(mid - fc) < 0.0:
			out = -out
		var cc := Vector3(0, mid.y - out.y, mid.x - out.x)
		_tri(st, Vector3(x0, a.y, a.x), Vector3(x0, b.y, b.x), Vector3(x1, b.y, b.x), cc)
		_tri(st, Vector3(x0, a.y, a.x), Vector3(x1, b.y, b.x), Vector3(x1, a.y, a.x), cc)
	st.generate_normals()
	return st.commit()


## Adds a triangle facing away from [param centre] (Godot's own idea of front, via Plane).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, centre := Vector3.INF) -> void:
	var want: Vector3
	if centre == Vector3.INF:
		want = Vector3.ZERO
	else:
		want = (a + b + c) / 3.0 - centre
	var n := Plane(a, b, c).normal
	if want != Vector3.ZERO and n.dot(want) < 0.0:
		var t := b
		b = c
		c = t
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


## Mirror-symmetric outline from its right half.
static func sym(half: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in half:
		out.append(Vector2(p[0], p[1]))
	for i in range(half.size() - 1, -1, -1):
		var p: Array = half[i]
		if p[0] == 0.0:
			continue
		out.append(Vector2(-p[0], p[1]))
	return out


static func pts(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in a:
		out.append(Vector2(p[0], p[1]))
	return out


static func box(w: float, h: float, d: float) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(w, h, d)
	return m


## Cylinder along z (like a barrel or an engine), [param r1] at the front (-z).
static func tube(r1: float, r2: float, length: float, seg := 16) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r2
	m.bottom_radius = r1
	m.height = length
	m.radial_segments = seg
	m.rings = 1
	return m


static func sphere(r: float, seg := 12, hemi := false) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * (1.0 if hemi else 2.0)
	m.radial_segments = seg
	m.rings = maxi(3, seg / 2)
	m.is_hemisphere = hemi
	return m


static func torus(r: float, tube_r: float, seg := 24) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = r - tube_r
	m.outer_radius = r + tube_r
	m.rings = seg
	m.ring_segments = 8
	return m


static func disc(r: float, seg := 20) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = 0.01
	m.radial_segments = seg
	m.rings = 1
	return m


static func mi(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation = rot
	m.scale = scl
	parent.add_child(m)
	return m


## Glow texture: white centre fading to [param col] and then clear.
static func radial(col: Color, size := 64) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(col.r, col.g, col.b, 0))
	g.add_point(0.25, Color(col.r, col.g, col.b, 0.8))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = size
	t.height = size
	return t


static var _glow_mats := {}


## Additive glow billboard. Texture and material are shared per colour (they used to be
## made new for every sprite, e.g. every shot's muzzle flash, which cost time mid-flight).
static func glow_sprite(parent: Node3D, col: Color, size: float, pos: Vector3) -> Sprite3D:
	var key := col.to_html()
	if not _glow_mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.albedo_texture = radial(col)
		m.vertex_color_use_as_albedo = true  # so each sprite's modulate (fade) works
		m.disable_receive_shadows = true
		_glow_mats[key] = m
	var mat: StandardMaterial3D = _glow_mats[key]
	var s := Sprite3D.new()
	s.texture = mat.albedo_texture
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.transparent = true
	s.pixel_size = size / 64.0
	s.position = pos
	s.material_override = mat
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(s)
	return s


static func unshaded(col: Color, energy := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(col.r * energy, col.g * energy, col.b * energy, col.a)
	return m


static func lit(col: Color, metal := 0.0, rough := 0.6, emit := Color.BLACK, emit_e := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	return m


## Merges every MeshInstance3D under [param node] into one mesh per material
## (far fewer draw calls on phones). Sprites and other nodes are kept as they are.
static func bake(node: Node3D) -> MeshInstance3D:
	var groups := {}  # material -> SurfaceTool
	var order: Array = []
	var inv := node.global_transform.affine_inverse() if node.is_inside_tree() else Transform3D.IDENTITY
	var stack: Array = [[node, Transform3D.IDENTITY]]
	var remove: Array = []
	while not stack.is_empty():
		var it: Array = stack.pop_back()
		var n: Node = it[0]
		var xf: Transform3D = it[1]
		for c in n.get_children():
			if c is MeshInstance3D and c.mesh != null and c.visible:
				var cx: Transform3D = xf * c.transform
				for s in c.mesh.get_surface_count():
					var mat: Material = c.material_override if c.material_override else c.mesh.surface_get_material(s)
					if not groups.has(mat):
						var st := SurfaceTool.new()
						st.begin(Mesh.PRIMITIVE_TRIANGLES)
						groups[mat] = st
						order.append(mat)
					(groups[mat] as SurfaceTool).append_from(c.mesh, s, cx)
				remove.append(c)
				stack.append([c, cx])
			elif c is Node3D and not (c is Sprite3D) and not (c is GPUParticles3D) and not (c is CPUParticles3D) and not (c is Light3D):
				stack.append([c, xf * c.transform])
	var am := ArrayMesh.new()
	for mat in order:
		var st: SurfaceTool = groups[mat]
		st.commit(am)
		am.surface_set_material(am.get_surface_count() - 1, mat)
	remove.reverse()  # children before parents
	for c in remove:
		for k in c.get_children():  # keep sprites/lights hung on a baked part
			if not remove.has(k):
				var gx: Transform3D = k.transform
				c.remove_child(k)
				node.add_child(k)
				k.transform = _xf_to(node, c) * gx
		c.get_parent().remove_child(c)
		c.free()
	# drop now-empty groups (parts of weapons etc.)
	for c in node.get_children():
		if c is Node3D and c.get_class() == "Node3D" and c.get_child_count() == 0:
			node.remove_child(c)
			c.free()
	var out := MeshInstance3D.new()
	out.name = "Baked"
	out.mesh = am
	node.add_child(out)
	return out


## Transform of [param n] relative to its ancestor [param root] (works outside the tree).
static func _xf_to(root: Node, n: Node3D) -> Transform3D:
	var xf := n.transform
	var p := n.get_parent()
	while p != null and p != root:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf


## A node's parts merged into one ArrayMesh (for meshes reused many times).
static func merged_mesh(node: Node3D) -> ArrayMesh:
	var mi := bake(node)
	var m: ArrayMesh = mi.mesh
	node.free()
	return m
