extends Node2D
## 交互与特效层：悬停地块轮廓、半透明建筑预览、落成光环、花瓣彩屑与漂浮文字。

const CELL := 64.0
const FONT = preload("res://assets/fonts/LXGWWenKai-Medium.ttf")

var model: WorldModel
var cam_pos: Vector2 = Vector2(32, 32)
var zoom: float = 1.0
var view_size: Vector2 = Vector2(1440, 900)
var time: float = 0.0

var hover_active: bool = false
var hover_cell: Vector2i = Vector2i.ZERO
var hover_valid: bool = false
var hover_tool: String = ""

var particles: Array = []
var rings: Array = []
var floaters: Array = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 91991


func set_camera(p: Vector2, z: float, vp: Vector2) -> void:
	cam_pos = p
	zoom = z
	view_size = vp


func advance(delta: float) -> void:
	time += delta
	var i := particles.size() - 1
	while i >= 0:
		var p: Dictionary = particles[i]
		p["life"] = float(p["life"]) - delta
		if float(p["life"]) <= 0.0:
			particles.remove_at(i)
		else:
			var v: Vector2 = p["vel"]
			var drag: float = p.get("drag", 2.2)
			v *= exp(-drag * delta)
			v.y += float(p.get("grav", 0.0)) * delta
			p["vel"] = v
			p["pos"] = Vector2(p["pos"]) + v * delta
			p["rot"] = float(p.get("rot", 0.0)) + float(p.get("spin", 0.0)) * delta
		i -= 1
	i = rings.size() - 1
	while i >= 0:
		var r: Dictionary = rings[i]
		r["age"] = float(r["age"]) + delta
		if float(r["age"]) >= float(r["dur"]):
			rings.remove_at(i)
		i -= 1
	i = floaters.size() - 1
	while i >= 0:
		var f: Dictionary = floaters[i]
		f["life"] = float(f["life"]) - delta
		var fp: Vector2 = f["pos"]
		fp.y -= float(f.get("rise", 26.0)) * delta
		f["pos"] = fp
		if float(f["life"]) <= 0.0:
			floaters.remove_at(i)
		i -= 1
	queue_redraw()


func set_hover(cell: Vector2i, active: bool, valid: bool, tool: String) -> void:
	hover_cell = cell
	hover_active = active
	hover_valid = valid
	hover_tool = tool


func _draw() -> void:
	if model == null:
		return
	_draw_hover()
	_draw_rings()
	_draw_particles()
	_draw_floaters()


# ---------------------------------------------------------------------------
# 悬停与预览
# ---------------------------------------------------------------------------

func _draw_hover() -> void:
	if not hover_active or hover_tool == "":
		return
	if zoom < 0.62:
		return
	var seed_v := model.world_seed
	var q := WorldModel.cell_quad(hover_cell, seed_v)
	var center := WorldModel.cell_visual_center(hover_cell, seed_v)
	var pulse := 0.5 + 0.5 * sin(time * 5.2)
	if hover_tool == "eraser":
		if not hover_valid:
			return
		var col := Color(0.95, 0.48, 0.38, 0.88)
		draw_colored_polygon(q, Color(0.95, 0.42, 0.34, 0.12 + 0.05 * pulse))
		_draw_quad_outline(q, col, 3.0)
		# 小叉号提示这是移除
		_draw_corner_dots(q, col)
		draw_line(center + Vector2(-9, -9), center + Vector2(9, 9), Color(0.99, 0.95, 0.86, 0.92), 3.2, true)
		draw_line(center + Vector2(9, -9), center + Vector2(-9, 9), Color(0.99, 0.95, 0.86, 0.92), 3.2, true)
		return

	var ok_col := Color(0.99, 0.96, 0.86, 0.92)
	var bad_col := Color(0.95, 0.50, 0.40, 0.92)
	if hover_valid:
		draw_colored_polygon(q, Color(0.99, 0.96, 0.86, 0.10 + 0.05 * pulse))
		_draw_quad_outline(q, ok_col, 3.0)
		_draw_corner_dots(q, ok_col)
	else:
		draw_colored_polygon(q, Color(0.93, 0.38, 0.31, 0.11 + 0.04 * pulse))
		_draw_quad_outline(q, bad_col, 2.6)
		_draw_corner_dots(q, bad_col)

	if not hover_valid:
		return

	# 半透明预览
	var ghost_alpha := 0.46
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	match hover_tool:
		"land":
			var inner := PackedVector2Array()
			for k in range(4):
				inner.append(center + (q[k] - center) * 0.88)
			draw_colored_polygon(inner, Color(0.62, 0.80, 0.48, 0.72))
			for k in range(4):
				draw_line(inner[k], inner[(k + 1) % 4], Color(0.85, 0.94, 0.72, 0.8), 2.0, true)
			_draw_mini_flower(center + Vector2(-6, -2), Color(0.99, 0.94, 0.82))
			_draw_mini_flower(center + Vector2(7, 5), Color(0.97, 0.71, 0.70))
			for sp in [Vector2(-7, 6), Vector2(8, -5), Vector2(1, 1)]:
				draw_line(center + sp, center + sp + Vector2(-2.4, -3.6), Color(0.35, 0.58, 0.34, 0.85), 1.8, true)
				draw_line(center + sp, center + sp + Vector2(2.2, -3.2), Color(0.35, 0.58, 0.34, 0.85), 1.8, true)
		"house":
			draw_set_transform(center, 0.0, Vector2(1.07, 1.07))
			Art.draw_house(self, 0, ghost_alpha, 0.0, 0, false)
		"path":
			draw_set_transform(center, 0.0, Vector2.ONE)
			Art.draw_path(self, 0, ghost_alpha)
		"garden":
			draw_set_transform(center, 0.0, Vector2(1.07, 1.07))
			Art.draw_garden(self, 0, ghost_alpha, 0.0)
		"market":
			draw_set_transform(center, 0.0, Vector2(1.07, 1.07))
			Art.draw_market(self, ghost_alpha, 0.0)
		"dock":
			draw_set_transform(center, _dock_angle_preview(hover_cell), Vector2.ONE)
			Art.draw_dock(self, ghost_alpha, 0.0, 0.0)
		"lighthouse":
			draw_set_transform(center + Vector2(0, -1), 0.0, Vector2(1.198, 1.198))
			Art.draw_lighthouse(self, ghost_alpha, 0.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _dock_angle_preview(c: Vector2i) -> float:
	for d in [Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1)]:
		if model.is_land(c + d):
			return atan2(float(d.y), float(d.x))
	return 0.0


func _draw_quad_outline(q: PackedVector2Array, col: Color, width: float) -> void:
	draw_polyline(PackedVector2Array([q[0], q[1], q[2], q[3], q[0]]), col, width, true)


func _draw_corner_dots(q: PackedVector2Array, col: Color) -> void:
	for k in range(4):
		draw_circle(q[k], 3.4, Color(0.10, 0.27, 0.31, 0.85))
		draw_circle(q[k], 2.2, col)


func _draw_mini_flower(pos: Vector2, col: Color) -> void:
	for i in range(5):
		var ang := TAU * float(i) / 5.0 + 0.2
		draw_circle(pos + Vector2(cos(ang), sin(ang)) * 2.8, 1.9, col)
	draw_circle(pos, 1.5, Color("#F0BD58"))


# ---------------------------------------------------------------------------
# 光环 / 粒子 / 飘字
# ---------------------------------------------------------------------------

func _draw_rings() -> void:
	for r in rings:
		var age: float = r["age"]
		var dur: float = r["dur"]
		var k: float = clampf(age / dur, 0.0, 1.0)
		var c: Vector2 = r["pos"]
		var base: Color = r["color"]
		var max_r: float = r.get("radius", 40.0)
		var rad := 12.0 + max_r * (1.0 - pow(1.0 - k, 2.0))
		var w := 3.4 * (1.0 - k) + 1.0
		draw_arc(c, rad, 0.0, TAU, 28, Color(base.r, base.g, base.b, (1.0 - k) * 0.78), w, true)
		if r.get("double", false) and k < 0.75:
			var k2 := k / 0.75
			draw_arc(c, rad * 0.66, 0.0, TAU, 24, Color(base.r, base.g, base.b, (1.0 - k2) * 0.48), 2.0, true)


func _draw_particles() -> void:
	for p in particles:
		var life: float = float(p["life"])
		var maxl: float = float(p["max_life"])
		var k: float = clampf(life / maxl, 0.0, 1.0)
		var col: Color = p["color"]
		var pos: Vector2 = p["pos"]
		var sz: float = float(p["size"])
		var kind: String = p["kind"]
		var rot: float = float(p.get("rot", 0.0))
		match kind:
			"petal":
				_draw_leaf_shape(pos, sz, sz * 0.52, rot, Color(col.r, col.g, col.b, col.a * k))
			"dust":
				draw_circle(pos, sz * (0.7 + 0.5 * (1.0 - k)), Color(col.r, col.g, col.b, col.a * k * 0.7))
			"confetti":
				var pts := PackedVector2Array()
				for v in [Vector2(-sz, -sz * 0.45), Vector2(sz, -sz * 0.45), Vector2(sz, sz * 0.45), Vector2(-sz, sz * 0.45)]:
					pts.append(pos + v.rotated(rot))
				draw_colored_polygon(pts, Color(col.r, col.g, col.b, col.a * minf(1.0, k * 2.0)))
			"drop":
				draw_circle(pos, sz, Color(col.r, col.g, col.b, col.a * k * 0.85))
				draw_circle(pos + Vector2(-sz * 0.25, -sz * 0.25), sz * 0.35, Color(1, 1, 1, col.a * k * 0.55))
			_:  # spark
				var a := col.a * minf(1.0, k * 2.2)
				var r1 := sz * (0.5 + 0.5 * k)
				draw_line(pos + Vector2(-r1, 0), pos + Vector2(r1, 0), Color(col.r, col.g, col.b, a), 1.8, true)
				draw_line(pos + Vector2(0, -r1), pos + Vector2(0, r1), Color(col.r, col.g, col.b, a), 1.8, true)
				draw_circle(pos, sz * 0.42, Color(1, 1, 1, a * 0.8))
				draw_circle(pos, sz * 0.26, Color(col.r, col.g, col.b, a))


func _draw_leaf_shape(pos: Vector2, rx: float, ry: float, rot: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(10):
		var ang := TAU * float(i) / 10.0
		# 尖头椭圆，像花瓣或叶片
		var px := cos(ang) * rx
		var py := sin(ang) * ry * (1.0 - 0.25 * absf(cos(ang)))
		pts.append(pos + Vector2(px, py).rotated(rot))
	draw_colored_polygon(pts, col)


func _draw_floaters() -> void:
	for f in floaters:
		var life: float = float(f["life"])
		var maxl: float = float(f["max_life"])
		var k: float = clampf(life / maxl, 0.0, 1.0)
		var a: float = minf(1.0, k * 2.2)
		var col: Color = f["color"]
		var size: int = int(f.get("size", 17))
		Art.text(self, FONT, str(f["text"]), Vector2(f["pos"]), size, Color(col.r, col.g, col.b, col.a * a), 1, 4, Color(0.06, 0.22, 0.26, 0.82 * a))


# ---------------------------------------------------------------------------
# 供主控调用
# ---------------------------------------------------------------------------

func _add_particle(pos: Vector2, vel: Vector2, life: float, color: Color, size: float, kind: String = "petal", drag: float = 2.4, grav: float = 0.0) -> void:
	particles.append({
		"pos": pos, "vel": vel, "life": life, "max_life": life, "color": color, "size": size,
		"kind": kind, "rot": _rng.randf_range(0.0, TAU), "spin": _rng.randf_range(-3.2, 3.2), "drag": drag, "grav": grav,
	})


func spawn_ring(cell: Vector2i, color: Color, radius: float = 42.0, double: bool = false, dur: float = 0.62) -> void:
	if model == null:
		return
	var center := WorldModel.cell_visual_center(cell, model.world_seed)
	rings.append({"pos": center + Vector2(0, 3), "age": 0.0, "dur": dur, "color": color, "radius": radius, "double": double})


func spawn_place_fx(cell: Vector2i, type: String) -> void:
	if model == null:
		return
	var center := WorldModel.cell_visual_center(cell, model.world_seed)
	var seed_v := model.world_seed
	match type:
		"land":
			spawn_ring(cell, Color("#D7F2E6"), 40.0, true, 0.7)
			for i in range(8):
				var a := TAU * float(i) / 8.0 + _rng.randf() * 0.5
				var v := Vector2(cos(a), sin(a) * 0.7) * _rng.randf_range(22.0, 44.0)
				_add_particle(center + Vector2(cos(a) * 12.0, sin(a) * 8.0), v, _rng.randf_range(0.55, 0.85), Color("#A9D68A"), _rng.randf_range(3.0, 4.6), "petal", 2.8, 12.0)
			for i in range(4):
				var a2 := TAU * float(i) / 4.0 + 0.6
				_add_particle(center + Vector2(cos(a2) * 14.0, sin(a2) * 9.0), Vector2(cos(a2), sin(a2) * 0.6) * 30.0, 0.55, Color("#F7F2DD"), 3.0, "drop", 3.0, 6.0)
		"house":
			spawn_ring(cell, Color("#F8DC9A"), 39.0, false, 0.55)
			var cols := [Color("#EE9C7F"), Color("#F8E7C7"), Color("#F2C35B"), Color("#A9CE87")]
			for i in range(7):
				var a := TAU * float(i) / 7.0 + _rng.randf() * 0.6
				var v := Vector2(cos(a), sin(a) * 0.65) * _rng.randf_range(20.0, 38.0)
				_add_particle(center + Vector2(0, -6), v, _rng.randf_range(0.55, 0.9), cols[i % cols.size()], _rng.randf_range(3.0, 4.3), "petal", 2.6, 16.0)
			for i in range(3):
				_add_particle(center + Vector2(_rng.randf_range(-12, 12), _rng.randf_range(-18, -6)), Vector2(_rng.randf_range(-8, 8), _rng.randf_range(-26, -14)), 0.6, Color("#FCE19A"), 3.4, "spark", 1.8, 0.0)
		"path":
			spawn_ring(cell, Color("#F3E3C0"), 30.0, false, 0.42)
			for i in range(3):
				_add_particle(center + Vector2(_rng.randf_range(-10, 10), _rng.randf_range(-8, 8)), Vector2(_rng.randf_range(-9, 9), _rng.randf_range(-12, -3)), 0.48, Color("#F4E8CD"), _rng.randf_range(3.5, 5.0), "dust", 3.2, 0.0)
		"garden":
			spawn_ring(cell, Color("#FAD5D2"), 42.0, true, 0.7)
			var pcols := [Color("#F8C1C3"), Color("#FFF0E4"), Color("#F6B0B4"), Color("#FBE0D0"), Color("#F3D27A")]
			for i in range(12):
				var a := TAU * float(i) / 12.0 + _rng.randf() * 0.4
				var v := Vector2(cos(a), sin(a) * 0.7) * _rng.randf_range(24.0, 54.0)
				_add_particle(center + Vector2(0, -7), v, _rng.randf_range(0.75, 1.2), pcols[i % pcols.size()], _rng.randf_range(2.8, 4.2), "petal", 2.2, 20.0)
		"market":
			spawn_ring(cell, Color("#F8D782"), 44.0, true, 0.68)
			var mcols := [Color("#E47B61"), Color("#F6D06F"), Color("#F8ECD2"), Color("#65B0A4")]
			for i in range(12):
				var a := TAU * float(i) / 12.0 + _rng.randf() * 0.5
				var v := Vector2(cos(a), sin(a) * 0.72) * _rng.randf_range(28.0, 58.0)
				_add_particle(center + Vector2(0, -8), v, _rng.randf_range(0.7, 1.1), mcols[i % mcols.size()], _rng.randf_range(3.0, 4.4), "confetti", 2.3, 30.0)
		"dock":
			spawn_ring(cell, Color("#D9F4EA"), 43.0, true, 0.75)
			for i in range(10):
				var a := TAU * float(i) / 10.0 + _rng.randf() * 0.5
				var v := Vector2(cos(a), sin(a) * 0.7) * _rng.randf_range(26.0, 50.0)
				_add_particle(center + Vector2(0, 2), v, _rng.randf_range(0.55, 0.85), Color("#DDF5EA") if i % 3 != 0 else Color("#8FD3CB"), _rng.randf_range(2.8, 4.5), "drop", 2.8, 26.0)
		"lighthouse":
			spawn_ring(cell, Color("#FBE19A"), 46.0, true, 0.85)
			spawn_ring(cell, Color("#FFF4D0"), 55.0, false, 1.0)
			for i in range(14):
				var a := TAU * float(i) / 14.0 + _rng.randf() * 0.35
				var v := Vector2(cos(a), sin(a) * 0.72) * _rng.randf_range(26.0, 64.0)
				_add_particle(center + Vector2(0, -12), v, _rng.randf_range(0.7, 1.15), Color("#FCE093") if i % 3 != 0 else Color("#FFF8DF"), _rng.randf_range(3.0, 4.8), "spark", 2.0, 0.0)
		_:
			spawn_ring(cell, Color("#F5E8CC"), 36.0, false, 0.5)
	# 自动生长时偶尔多一圈柔和光环，强调“它自己长出来了”
	if type in ["house", "garden", "market", "lighthouse", "dock"]:
		var pulse_col := Color("#C7ECE3")
		rings.append({"pos": center + Vector2(0, 3), "age": -0.12, "dur": 0.95, "color": pulse_col, "radius": 52.0, "double": false})


func spawn_remove_fx(cell: Vector2i, type: String) -> void:
	if model == null:
		return
	var center := WorldModel.cell_visual_center(cell, model.world_seed)
	spawn_ring(cell, Color("#F5DCC8"), 38.0, false, 0.5)
	for i in range(7):
		var a := TAU * float(i) / 7.0 + _rng.randf() * 0.5
		var v := Vector2(cos(a), sin(a) * 0.65) * _rng.randf_range(16.0, 36.0)
		_add_particle(center + Vector2(0, 4), v, _rng.randf_range(0.45, 0.75), Color("#EFE2CB"), _rng.randf_range(3.0, 5.2), "dust", 3.0, 0.0)
	if type in ["house", "market", "lighthouse", "garden"]:
		for i in range(4):
			_add_particle(center + Vector2(0, -4), Vector2(_rng.randf_range(-20, 20), _rng.randf_range(-34, -12)), 0.7, Color("#F5E2C8"), 3.2, "petal", 2.2, 30.0)


func spawn_floater(cell: Vector2i, text: String, color: Color = Color("#FFF4D6"), size: int = 17) -> void:
	if model == null:
		return
	var center := WorldModel.cell_visual_center(cell, model.world_seed)
	floaters.append({"pos": center + Vector2(0, -30), "text": text, "color": color, "life": 1.2, "max_life": 1.2, "size": size, "rise": 26.0})


func spawn_screen_floater(world_pos: Vector2, text: String, color: Color = Color("#FFF4D6"), size: int = 17) -> void:
	floaters.append({"pos": world_pos, "text": text, "color": color, "life": 1.25, "max_life": 1.25, "size": size, "rise": 24.0})
