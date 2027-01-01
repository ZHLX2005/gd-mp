extends Node2D
## 地表矢量绘制器：在一个 SubViewport 中把可见的有机地块、浅滩、浪花和地表细节
## 一次性烘焙成纹理。主场景只绘制一张纹理，避免每帧提交成百上千个矢量绘制命令。

const CELL := 64.0
const SEA_DEEP := Color("#165462")
const SEA_BAND3 := Color("#2B7A82")
const SEA_BAND2 := Color("#388C8F")
const SEA_BAND1 := Color("#4CA39F")
const FOAM := Color("#F5F2DC")

var model: WorldModel
var _draw_cam: Vector2 = Vector2(32, 32)
var _draw_zoom: float = 1.0
var _draw_vp: Vector2 = Vector2(1632, 1092)


## 由 TerrainLayer 调用：设置烘焙参数，并把绘制坐标系映射到 SubViewport 像素
func configure(m: WorldModel, dc: Vector2, dz: float, px_size: Vector2) -> void:
	model = m
	_draw_cam = dc
	_draw_zoom = dz
	_draw_vp = px_size
	var z := maxf(dz, 0.01)
	position = -(dc - px_size * 0.5 / z) * z
	scale = Vector2(z, z)
	queue_redraw()


func _vary(base: Color, c: Vector2i, salt: int, amount: float = 0.045) -> Color:
	var r := WorldModel.rand_cell(c, model.world_seed, salt)
	var t := (r - 0.5) * 2.0
	if t >= 0.0:
		return base.lightened(t * amount)
	return base.darkened(-t * amount * 1.1)


func _terrain_color(t: String) -> Color:
	match t:
		"beach": return Color("#EAD29B")
		"grass": return Color("#8CB86B")
		"highland": return Color("#7BA66C")
		"meadow": return Color("#98C378")
	return SEA_DEEP


func _terrain_highlight(t: String) -> Color:
	match t:
		"beach": return Color("#F8E8BE")
		"grass": return Color("#AFD189")
		"highland": return Color("#9AC382")
		"meadow": return Color("#B7D992")
	return Color.WHITE


func _terrain_edge(t: String) -> Color:
	match t:
		"beach": return Color("#B4905C")
		"grass": return Color("#4F8057")
		"highland": return Color("#416F54")
		"meadow": return Color("#5F925F")
	return SEA_DEEP


func _draw() -> void:
	if model == null:
		return
	var seed_v := model.world_seed
	var dc := _draw_cam
	var dz := maxf(_draw_zoom, 0.01)
	var dv := _draw_vp
	var half := dv * 0.5 / dz + Vector2(10.0, 10.0) / dz
	var draw_rect_world := Rect2(dc - half, half * 2.0)
	draw_rect(draw_rect_world, SEA_DEEP)

	var vx0 := int(floor((dc.x - half.x) / CELL)) - 1
	var vx1 := int(floor((dc.x + half.x) / CELL)) + 1
	var vy0 := int(floor((dc.y - half.y) / CELL)) - 1
	var vy1 := int(floor((dc.y + half.y) / CELL)) + 1
	var pad := 4

	# 一次性采样地形，避免浅滩距离计算重复噪声求值
	var terr := {}
	for y in range(vy0 - pad, vy1 + pad + 1):
		for x in range(vx0 - pad, vx1 + pad + 1):
			var c := Vector2i(x, y)
			terr[c] = model.terrain_at(c)

	# 1) 海面色带：用周围 3 圈是否有陆地决定深浅
	for y in range(vy0, vy1 + 1):
		for x in range(vx0, vx1 + 1):
			var c := Vector2i(x, y)
			if terr[c] != "water":
				continue
			if c in WorldModel.STARTER_POND:
				polygon_draw(WorldModel.cell_quad(c, seed_v), _vary(Color("#4A9E9F"), c, 31, 0.006))
				continue
			# 欧氏距离决定浅滩色带：比方形距离更圆润，像潮水自然漫上来
			var min_d2 := 999
			for dy in range(-3, 4):
				for dx in range(-3, 4):
					if dx == 0 and dy == 0:
						continue
					var dd2 := dx * dx + dy * dy
					if dd2 > 12 or dd2 >= min_d2:
						continue
					if terr.get(c + Vector2i(dx, dy), "water") != "water":
						min_d2 = dd2
			if min_d2 > 12:
				continue
			var base := SEA_BAND3
			if min_d2 <= 2:
				base = SEA_BAND1
			elif min_d2 <= 6:
				base = SEA_BAND2
			polygon_draw(WorldModel.cell_quad(c, seed_v), _vary(base, c, 31, 0.008))

	# 2) 海岸浪花：沿陆地朝向海面的每一条边，画两道奶油色泡沫
	for y in range(vy0, vy1 + 1):
		for x in range(vx0, vx1 + 1):
			var c := Vector2i(x, y)
			if terr[c] == "water":
				continue
			for d in WorldModel.DIRECTIONS_4:
				if terr.get(c + d, "water") != "water":
					continue
				if (c + d) in WorldModel.STARTER_POND:
					continue
				var edge := _shared_edge(c, d, seed_v)
				var a: Vector2 = edge[0]
				var b: Vector2 = edge[1]
				var n := Vector2(d)
				var wob := WorldModel.rand_cell(c + d, seed_v, 417)
				var a2 := a.lerp(b, 0.10 + wob * 0.05) + n * 6.5
				var b2 := a.lerp(b, 0.90 - wob * 0.05) + n * 6.5
				var mid := (a2 + b2) * 0.5 + n * 2.6
				draw_polyline(PackedVector2Array([a2, mid, b2]), Color(FOAM, 0.80), 3.4, true)
				var c1 := a.lerp(b, 0.20) + n * 13.5
				var c2 := a.lerp(b, 0.80 - wob * 0.08) + n * 13.5
				var mid2 := (c1 + c2) * 0.5 + n * 2.0
				draw_polyline(PackedVector2Array([c1, mid2, c2]), Color(FOAM, 0.30), 2.1, true)

	# 3) 陆地底色
	for y in range(vy0 - 1, vy1 + 2):
		for x in range(vx0 - 1, vx1 + 2):
			var c := Vector2i(x, y)
			var t: String = terr.get(c, "water")
			if t == "water":
				continue
			var base := _terrain_color(t)
			polygon_draw(WorldModel.cell_quad(c, seed_v), _vary(base, c, 13, 0.03))

	# 4) 内层柔光与海岸描边
	for y in range(vy0, vy1 + 1):
		for x in range(vx0, vx1 + 1):
			var c := Vector2i(x, y)
			var t: String = terr[c]
			if t == "water":
				continue
			var q := WorldModel.cell_quad(c, seed_v)
			var center := (q[0] + q[1] + q[2] + q[3]) * 0.25
			var hi_col := _terrain_highlight(t)
			# 有机的苔藓 / 砂色晕染：每三格左右来一团，打破瓷砖感
			var mh := WorldModel.rand_cell(c, seed_v, 512)
			if mh < 0.36 and t != "highland":
				var mo := Vector2((WorldModel.rand_cell(c, seed_v, 513) - 0.5) * 22.0, (WorldModel.rand_cell(c, seed_v, 514) - 0.5) * 18.0)
				var mrx := 15.0 + WorldModel.rand_cell(c, seed_v, 515) * 13.0
				var mry := 9.0 + WorldModel.rand_cell(c, seed_v, 516) * 8.0
				var mcol := Color(hi_col, 0.10) if mh < 0.22 else Color(_terrain_edge(t), 0.055)
				Art.ellipse(self, center + mo, mrx, mry, mcol, (WorldModel.rand_cell(c, seed_v, 517) - 0.5) * 1.6, 18)
			var hl_pts := PackedVector2Array()
			for k in range(4):
				var p: Vector2 = center + (q[k] - center) * 0.88 + Vector2(-0.6, -1.0)
				hl_pts.append(p)
			draw_colored_polygon(hl_pts, Color(hi_col, 0.07))
			# 上缘细高光
			draw_polyline(PackedVector2Array([hl_pts[0], hl_pts[1]]), Color(1, 1, 1, 0.06), 1.4, true)
			# 海岸线描边
			for d in WorldModel.DIRECTIONS_4:
				if terr.get(c + d, "water") == "water":
					var edge := _shared_edge(c, d, seed_v)
					if (c + d) in WorldModel.STARTER_POND:
						# 内陆小湖的草岸：更深一点的绿，不用海浪泡沫
						draw_line(edge[0], edge[1], Color("#3F7556", 0.78), 3.0, true)
						var mid_p: Vector2 = (edge[0] + edge[1]) * 0.5
						var nout := Vector2(d)
						draw_line(mid_p + nout * 3.0, mid_p + nout * 7.0 + Vector2(-(edge[1] - edge[0]).y, (edge[1] - edge[0]).x) * 0.08, Color("#8FBF86", 0.45), 1.5, true)
					else:
						draw_line(edge[0], edge[1], Color(_terrain_edge(t), 0.58), 2.4, true)

	# 5) 地表小细节
	for y in range(vy0, vy1 + 1):
		for x in range(vx0, vx1 + 1):
			var c := Vector2i(x, y)
			var t: String = terr[c]
			if t == "water":
				continue
			_draw_details(c, t, seed_v)

	# 5.5) 起始小湖：睡莲、浮叶与涟漪
	for pc in WorldModel.STARTER_POND:
		if pc.x < vx0 or pc.x > vx1 or pc.y < vy0 or pc.y > vy1:
			continue
		if model.fills.has(pc) or model.buildings.has(pc):
			continue
		_draw_pond_life(pc, seed_v)

	# 6) 小径（地面层绘制，不参与建筑前后排序）
	for y in range(vy0, vy1 + 1):
		for x in range(vx0, vx1 + 1):
			var c := Vector2i(x, y)
			var b = model.buildings.get(c)
			if b != null and b["type"] == "path":
				var p := WorldModel.cell_visual_center(c, seed_v)
				draw_set_transform(p, 0.0, Vector2.ONE)
				Art.draw_path(self, int(b.get("variant", 0)), 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func polygon_draw(pts: PackedVector2Array, color: Color) -> void:
	draw_colored_polygon(pts, color)


func _shared_edge(c: Vector2i, d: Vector2i, seed_v: int) -> Array:
	if d == Vector2i(1, 0):
		return [WorldModel.lattice_point(c.x + 1, c.y, seed_v), WorldModel.lattice_point(c.x + 1, c.y + 1, seed_v)]
	if d == Vector2i(-1, 0):
		return [WorldModel.lattice_point(c.x, c.y, seed_v), WorldModel.lattice_point(c.x, c.y + 1, seed_v)]
	if d == Vector2i(0, 1):
		return [WorldModel.lattice_point(c.x, c.y + 1, seed_v), WorldModel.lattice_point(c.x + 1, c.y + 1, seed_v)]
	return [WorldModel.lattice_point(c.x, c.y, seed_v), WorldModel.lattice_point(c.x + 1, c.y, seed_v)]


func _draw_pond_life(c: Vector2i, seed_v: int) -> void:
	var center := WorldModel.cell_visual_center(c, seed_v)
	var is_left: bool = c.x == WorldModel.STARTER_POND[0].x
	# 水色反光
	Art.ellipse(self, center + Vector2(-8, -12), 13.0, 5.0, Color(1, 1, 1, 0.11), -0.2, 14)
	Art.ellipse(self, center + Vector2(10, 15), 9.0, 3.6, Color(0.04, 0.24, 0.30, 0.13), 0.2, 12)
	# 浮叶
	var pads := [Vector2(-11, 5), Vector2(11, -10), Vector2(3, 16)] if is_left else [Vector2(-5, -9), Vector2(11, 8), Vector2(-11, 14)]
	var cols := [Color("#5E9D69"), Color("#77B079"), Color("#6DA56D")]
	for i in range(pads.size()):
		var pos: Vector2 = center + pads[i]
		var r := 7.2 - i * 0.8
		Art.circle(self, pos + Vector2(1.2, 1.6), r, Color(0.03, 0.2, 0.22, 0.15))
		Art.circle(self, pos, r, cols[i % cols.size()])
		Art.poly(self, [pos, pos + Vector2(r * 0.95, -r * 0.35), pos + Vector2(r * 0.85, r * 0.25)], Color("#4A9E9F"))
		Art.arc(self, pos, r * 0.55, -2.5, -0.8, Color(1, 1, 1, 0.22), 1.2, 6)
	# 一朵睡莲
	var fp := center + (Vector2(-2, 13) if is_left else Vector2(-9, -12))
	for i in range(6):
		var ang := TAU * float(i) / 6.0 - 0.3
		var tip := fp + Vector2(cos(ang), sin(ang)) * 5.4
		var mid := fp + Vector2(cos(ang), sin(ang)) * 2.6
		Art.ellipse(self, mid, 3.4, 2.2, Color("#F8C4C7"), ang, 8)
		Art.ellipse(self, tip, 2.2, 1.5, Color("#FBE4E0"), ang, 8)
	Art.circle(self, fp, 2.0, Color("#F3C35A"))
	# 细涟漪
	Art.arc(self, center + Vector2(-12, -6), 7.5, 0.2, 1.3, Color(0.96, 0.96, 0.89, 0.35), 1.4, 8)
	Art.arc(self, center + Vector2(13, 2), 5.2, 2.9, 4.0, Color(0.96, 0.96, 0.89, 0.30), 1.3, 8)


func _detail_origin(c: Vector2i, seed_v: int) -> Vector2:
	return WorldModel.cell_visual_center(c, seed_v)


func _draw_details(c: Vector2i, t: String, seed_v: int) -> void:
	if model.buildings.has(c):
		return
	var center := _detail_origin(c, seed_v)
	var h0 := WorldModel.rand_cell(c, seed_v, 101)
	var h1 := WorldModel.rand_cell(c, seed_v, 202)
	var h2 := WorldModel.rand_cell(c, seed_v, 303)
	match t:
		"grass", "meadow":
			if h0 < 0.52:
				var p := center + Vector2((h1 - 0.5) * 26.0, (h2 - 0.5) * 22.0)
				_draw_tuft(p, 1.0 if t == "grass" else 0.9, Color("#5E945D") if t == "grass" else Color("#74A768"))
			if h0 > 0.28 and h0 < 0.72:
				var p2 := center + Vector2((h2 - 0.5) * 30.0, (h1 - 0.5) * 24.0)
				_draw_tuft(p2, 0.72, Color("#6A9D61"))
			# 偶尔一丛小野花，让草地不空
			if h2 > 0.90:
				var gp := center + Vector2((h1 - 0.5) * 28.0, (h0 - 0.5) * 22.0)
				for gk in range(4):
					var ga := gk * 1.57 + h1
					draw_circle(gp + Vector2(cos(ga), sin(ga)) * 5.0, 1.9, Color("#7BAE6A", 0.85))
					draw_circle(gp + Vector2(cos(ga + 0.7), sin(ga + 0.7)) * 2.0, 0.9, Color("#A9CE85", 0.7))
			# 小花
			var freq := 0.28 if t == "meadow" else 0.19
			if h1 < freq:
				var cols := [Color("#FFF3D7"), Color("#F7B4B4"), Color("#F6D47A"), Color("#F4EAD6")]
				var col: Color = cols[int(h2 * 4.0) % cols.size()]
				var base := center + Vector2((h2 - 0.5) * 24.0, (h1 / freq - 0.5) * 16.0)
				_draw_flower_cluster(base, col, 1.0)
		"highland":
			if h0 < 0.50:
				var rp := center + Vector2((h1 - 0.5) * 26.0, (h2 - 0.5) * 20.0)
				var rr := 3.8 + h0 * 3.0
				Art.ellipse(self, rp + Vector2(1.2, 1.6), rr, rr * 0.65, Color(0.07, 0.22, 0.20, 0.20), 0.2, 10)
				Art.ellipse(self, rp, rr, rr * 0.72, Color("#A7AC9A"), 0.15, 10)
				Art.ellipse(self, rp + Vector2(-rr * 0.2, -rr * 0.22), rr * 0.55, rr * 0.34, Color("#C5C6B4"), 0.15, 8)
			if h1 < 0.35:
				_draw_tuft(center + Vector2((h2 - 0.5) * 26.0, (h0 - 0.5) * 24.0), 0.8, Color("#5E8C5D"))
		"beach":
			if h0 < 0.55:
				var sp := center + Vector2((h1 - 0.5) * 32.0, (h2 - 0.5) * 26.0)
				draw_circle(sp, 1.4, Color("#B99663", 0.52))
				draw_circle(sp + Vector2(4.0, 2.5), 1.0, Color("#C7A875", 0.45))
				draw_circle(sp + Vector2(-3.2, 3.0), 0.8, Color("#B99663", 0.4))
			if h1 > 0.58 and h2 > 0.5:
				# 小贝壳
				var bp := center + Vector2((h2 - 0.5) * 26.0, (h1 - 0.68) * 28.0)
				Art.arc(self, bp, 3.0, PI * 0.1, PI * 0.9, Color("#B58F70", 0.65), 1.4, 8)
				draw_line(bp + Vector2(-2.6, 1.0), bp + Vector2(2.8, 1.0), Color("#B58F70", 0.55), 1.2)
			if h1 > 0.82 and h2 < 0.3:
				# 小海星
				var st := center + Vector2((h0 - 0.5) * 24.0, (h2 - 0.1) * 24.0)
				for i in range(5):
					var ang := i * TAU / 5.0 - 0.3
					draw_line(st, st + Vector2(cos(ang), sin(ang)) * 4.6, Color("#E1836B", 0.9), 2.2, true)


func _draw_tuft(pos: Vector2, s: float, col: Color) -> void:
	var pts := [
		[pos + Vector2(0, 2) * s, pos + Vector2(-3.0, -3.2) * s],
		[pos + Vector2(0.5, 1.5) * s, pos + Vector2(0.6, -4.4) * s],
		[pos + Vector2(1.0, 2) * s, pos + Vector2(3.4, -2.6) * s],
	]
	for seg in pts:
		draw_line(seg[0], seg[1], Color(col, 0.72), 1.5 * s, true)


func _draw_flower_cluster(pos: Vector2, col: Color, s: float) -> void:
	# 三朵小花散落成一小簇
	var offs := [Vector2(0, 0), Vector2(8.5, 3.5), Vector2(3.5, 8.0)]
	for i in range(offs.size()):
		var p: Vector2 = pos + offs[i] * s
		var r := (2.2 if i == 0 else 1.7) * s
		draw_circle(p, r, col)
		draw_circle(p, r * 0.42, Color("#F0BD58"))
