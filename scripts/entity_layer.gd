extends Node2D
## 动态世界层：水面波光、旋转灯塔光束、按纵深排序的建筑与树、海鸥。
## 每帧重绘，但只处理镜头内的格子。

const CELL := 64.0

var model: WorldModel
var cam_pos: Vector2 = Vector2(32, 32)
var zoom: float = 1.0
var view_size: Vector2 = Vector2(1440, 900)
var time: float = 0.0
var births: Dictionary = {}
var _tick: int = 0

## 起始海岸的四棵手植树，让第一眼就有生机（属于自然装饰，不占地块、不进存档）
const STARTER_TREES := {
	Vector2i(-3, -2): {"kind": "deciduous", "variant": 0, "scale": 0.98},
	Vector2i(4, -3): {"kind": "deciduous", "variant": 3, "scale": 0.92},
	Vector2i(8, -4): {"kind": "deciduous", "variant": 1, "scale": 0.86},
	Vector2i(-4, 1): {"kind": "pine", "variant": 0, "scale": 0.94},
}


func set_camera(p: Vector2, z: float, vp: Vector2) -> void:
	cam_pos = p
	zoom = z
	view_size = vp


func advance(delta: float) -> void:
	time += delta
	_tick += 1
	queue_redraw()


func register_birth(c: Vector2i) -> void:
	births[c] = time


func clear_birth(c: Vector2i) -> void:
	births.erase(c)


func _draw() -> void:
	if model == null:
		return
	var seed_v := model.world_seed
	var half := view_size * 0.5 / zoom
	var vx0 := int(floor((cam_pos.x - half.x) / CELL)) - 1
	var vx1 := int(floor((cam_pos.x + half.x) / CELL)) + 1
	var vy0 := int(floor((cam_pos.y - half.y) / CELL)) - 1
	var vy1 := int(floor((cam_pos.y + half.y) / CELL)) + 1
	var vis_rect := Rect2(cam_pos - half - Vector2(120, 140), half * 2.0 + Vector2(240, 280))

	# 1) 海面波光
	for y in range(vy0, vy1 + 1):
		for x in range(vx0, vx1 + 1):
			var c := Vector2i(x, y)
			if model.terrain_at(c) != "water":
				continue
			var h := WorldModel.hash_cell(c, seed_v, 77)
			var center := WorldModel.cell_visual_center(c, seed_v)
			if h % 3 == 0:
				var phase := float(h % 1000) * 0.00628
				var p := center + Vector2((float((h >> 7) % 1000) / 1000.0 - 0.5) * 34.0, (float((h >> 11) % 1000) / 1000.0 - 0.5) * 28.0)
				p.x += sin(time * 0.45 + phase) * 4.5
				var a := 0.17 + 0.14 * sin(time * 0.85 + phase)
				if a > 0.035:
					var pts := PackedVector2Array([
						p + Vector2(-6.5, 0.4), p + Vector2(-3.2, -1.9), p + Vector2(0.3, 0.0), p + Vector2(4.6, 2.0),
					])
					draw_polyline(pts, Color(0.96, 0.96, 0.88, a), 1.8, true)
			if h % 7 == 0:
				var phase2 := float((h >> 3) % 1000) * 0.009
				var gp := center + Vector2((float((h >> 13) % 1000) / 1000.0 - 0.5) * 34.0, (float((h >> 17) % 1000) / 1000.0 - 0.5) * 28.0)
				var g := sin(time * 1.6 + phase2)
				if g > 0.35:
					var ga := (g - 0.35) * 0.62
					var gl := 2.2 + (g - 0.35) * 5.2
					draw_line(gp + Vector2(-gl, 0), gp + Vector2(gl, 0), Color(0.98, 0.97, 0.88, ga), 1.6, true)
					draw_line(gp + Vector2(0, -gl), gp + Vector2(0, gl), Color(0.98, 0.97, 0.88, ga), 1.6, true)

	# 2) 收集视野内的建筑与自然树
	var objs := []
	var beams := []
	for y in range(vy0 - 1, vy1 + 2):
		for x in range(vx0 - 1, vx1 + 2):
			var c := Vector2i(x, y)
			var center := WorldModel.cell_center(c)
			var b = model.buildings.get(c)
			if b != null:
				var bt: String = b["type"]
				if bt == "path":
					continue
				objs.append({"y": center.y + 22.0, "kind": "building", "c": c, "type": bt, "variant": int(b.get("variant", 0))})
				if bt == "lighthouse" and vis_rect.has_point(center):
					beams.append(c)
				continue
			var t: String = model.terrain_at(c)
			if t == "water":
				continue
			if model.fills.has(c):
				continue
			var hh := WorldModel.hash_cell(c, seed_v, 55)
			if STARTER_TREES.has(c):
				var st: Dictionary = STARTER_TREES[c]
				objs.append({
					"y": center.y + 17.0, "kind": str(st["kind"]), "c": c, "hash": hh,
					"variant": int(st["variant"]), "fixed_scale": float(st["scale"]),
				})
				continue
			# 让初始广场清爽一点，自然树从广场外围开始生长
			if Vector2(c.x, c.y).length() < 3.4:
				continue
			var rnd := float(hh % 10000) / 10000.0
			if t == "highland":
				if rnd < 0.62:
					objs.append({"y": center.y + 15.0, "kind": "pine", "c": c, "hash": hh})
				elif rnd < 0.78:
					objs.append({"y": center.y + 17.0, "kind": "deciduous", "c": c, "hash": hh, "variant": 0 + int(hh >> 4) % 2})
			elif t == "grass":
				if rnd < 0.085:
					var variant := 0
					if rnd > 0.071:
						variant = 3
					elif rnd > 0.061:
						variant = 1
					elif rnd > 0.057:
						variant = 2
					objs.append({"y": center.y + 17.0, "kind": "deciduous", "c": c, "hash": hh, "variant": variant})
				elif rnd < 0.185:
					objs.append({"y": center.y + 18.0, "kind": "bush", "c": c, "hash": hh})
	objs.sort_custom(func(a, b): return a["y"] < b["y"])

	# 3) 灯塔光束（在建筑下方铺开）
	for c in beams:
		_draw_lighthouse_beam(c)

	# 4) 逐个绘制建筑与树
	for o in objs:
		var c: Vector2i = o["c"]
		var center := WorldModel.cell_visual_center(c, seed_v)
		var hh: int = int(o.get("hash", WorldModel.hash_cell(c, seed_v, 9)))
		if o["kind"] == "building":
			var pop := 1.0
			if births.has(c):
				var age: float = time - float(births[c])
				if age < 0.46:
					var k := age / 0.46
					pop = 1.0 + 0.17 * sin(k * PI) * (1.0 - k * 0.2)
				else:
					births.erase(c)
			var bt: String = o["type"]
			var bsc := pop * 1.07
			match bt:
				"house":
					var smoke_on := (hh % 4 != 0) and pop > 0.99
					draw_set_transform(center, 0.0, Vector2(bsc, bsc))
					Art.draw_house(self, int(o["variant"]), 1.0, time, float(hh % 997) * 0.013, smoke_on)
				"garden":
					draw_set_transform(center, 0.0, Vector2(bsc, bsc))
					Art.draw_garden(self, int(o["variant"]), 1.0, time)
				"market":
					draw_set_transform(center, 0.0, Vector2(bsc, bsc))
					Art.draw_market(self, 1.0, time)
				"dock":
					var ang := _dock_angle(c)
					draw_set_transform(center, ang, Vector2(pop, pop))
					Art.draw_dock(self, 1.0, time, float(hh % 1000) * 0.01)
				"lighthouse":
					var lsc := bsc * 1.12
					draw_set_transform(center + Vector2(0, -1), 0.0, Vector2(lsc, lsc))
					Art.draw_lighthouse(self, 1.0, time)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		elif o["kind"] == "pine":
			var sc := float(o.get("fixed_scale", 0.82 + float(hh % 100) / 100.0 * 0.22))
			var ph := float(hh % 1000) * 0.00628
			var sway := sin(time * 1.05 + ph) * 0.75
			var off := Vector2((float((hh >> 3) % 100) / 100.0 - 0.5) * 11.0, (float((hh >> 9) % 100) / 100.0 - 0.5) * 9.0)
			draw_set_transform(center + off, 0.0, Vector2(sc, sc))
			Art.draw_tree_pine(self, int(hh >> 5) % 2, sway, 1.0, 1.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		elif o["kind"] == "deciduous":
			var hsh: int = int(o["hash"])
			var sc := float(o.get("fixed_scale", 0.78 + float(hsh % 100) / 100.0 * 0.20))
			var ph := float(hsh % 1000) * 0.00628
			var sway := sin(time * 1.15 + ph) * 0.7
			var off := Vector2((float((hsh >> 3) % 100) / 100.0 - 0.5) * 12.0, (float((hsh >> 9) % 100) / 100.0 - 0.5) * 9.0)
			draw_set_transform(center + off, 0.0, Vector2(sc, sc))
			Art.draw_tree_deciduous(self, int(o.get("variant", 0)), sway, 1.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		elif o["kind"] == "bush":
			var off := Vector2((float((hh >> 3) % 100) / 100.0 - 0.5) * 18.0, (float((hh >> 9) % 100) / 100.0 - 0.5) * 14.0)
			draw_set_transform(center + off, 0.0, Vector2(0.82, 0.82))
			Art.draw_bush(self, int(hh >> 4) % 2, 1.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 5) 盘旋的海鸥（始终在视野内，贴海低飞）
	if zoom > 0.7:
		for i in range(4):
			var bw := half.x * 2.0 * 0.72
			var bh := half.y * 2.0 * 0.62
			var bx := -bw * 0.5 + fposmod(time * (17.0 + i * 4.0) + i * 173.0, bw)
			var by := -bh * 0.42 + i * 41.0 + sin(time * 0.42 + i * 1.7) * 16.0
			# 尽量让海鸥在水面上空盘旋：用相位把靠近中心的降低一点概率
			var pos := cam_pos + Vector2(bx, by)
			var flap := sin(time * 4.4 + i * 1.3) * 2.6
			var lift := flap * 0.55
			var col := Color(0.99, 0.97, 0.90, 0.82)
			var sh := Color(0.05, 0.20, 0.24, 0.18)
			var lw := PackedVector2Array([pos + Vector2(-11, -2.0 + lift), pos + Vector2(-5.2, -1.6), pos + Vector2(0, 0)])
			var rw := PackedVector2Array([pos + Vector2(0, 0), pos + Vector2(5.2, -1.6), pos + Vector2(11, -2.0 + lift)])
			draw_polyline(lw, sh, 3.0, true)
			draw_polyline(rw, sh, 3.0, true)
			draw_polyline(lw, col, 2.1, true)
			draw_polyline(rw, col, 2.1, true)
			draw_circle(pos + Vector2(0.5, 0.4), 1.6, col)


func _draw_lighthouse_beam(c: Vector2i) -> void:
	var seed_v := model.world_seed
	var center := WorldModel.cell_visual_center(c, seed_v)
	var h := WorldModel.hash_cell(c, seed_v, 31)
	var lamp := center + Art.lighthouse_lamp()
	var a := time * 0.42 + float(h % 628) * 0.01
	for k in range(2):
		var ang := a + float(k) * PI
		var dir := Vector2(cos(ang), sin(ang))
		var perp := Vector2(-dir.y, dir.x)
		var p1 := lamp + dir * 168.0 + perp * 23.0
		var p2 := lamp + dir * 228.0
		var p3 := lamp + dir * 168.0 - perp * 23.0
		draw_colored_polygon(PackedVector2Array([lamp, p1, p2, p3]), Color(1.0, 0.88, 0.52, 0.085))
		var q1 := lamp + dir * 130.0 + perp * 11.0
		var q2 := lamp + dir * 196.0
		var q3 := lamp + dir * 130.0 - perp * 11.0
		draw_colored_polygon(PackedVector2Array([lamp, q1, q2, q3]), Color(1.0, 0.92, 0.64, 0.07))


func _dock_angle(c: Vector2i) -> float:
	# 码头本地 +x 指向陆地
	for d in [Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1)]:
		if model.is_land(c + d):
			return atan2(float(d.y), float(d.x))
	return 0.0
