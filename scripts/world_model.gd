class_name WorldModel
extends RefCounted
## 潮屿叠境 · 数据层
## 无边界地形由确定性噪声实时生成；建筑、浮土、目标与自动生长全部在这里维护。

const CELL := 64.0
const DIRECTIONS_4 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const DIRECTIONS_8 := [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]

const BLOCK_ORDER := ["land", "house", "path", "garden", "market", "dock", "lighthouse"]

const BLOCKS := {
	"land": {
		"name": "浮土", "tag": "草甸", "cost": 2, "pop": 0, "tax": 0.0,
		"desc": "把一片空水面填成柔软草甸",
		"hint": "只能填在空水面上",
	},
	"house": {
		"name": "民居", "tag": "住宅", "cost": 8, "pop": 4, "tax": 0.35,
		"desc": "+4 居民 · 每潮汐 +0.35 潮贝",
		"hint": "需要一块空闲陆地",
	},
	"path": {
		"name": "小径", "tag": "道路", "cost": 1, "pop": 0, "tax": 0.0,
		"desc": "圆润的石板小径，把街区连起来",
		"hint": "需要一块空闲陆地",
	},
	"garden": {
		"name": "花园", "tag": "休憩", "cost": 4, "pop": 1, "tax": 0.5,
		"desc": "+1 居民 · 每潮汐 +0.5 潮贝",
		"hint": "需要一块空闲陆地",
	},
	"market": {
		"name": "集市", "tag": "商业", "cost": 14, "pop": 6, "tax": 3.0,
		"desc": "+6 居民 · 每潮汐 +3 潮贝",
		"hint": "需要一块空闲陆地",
		"locked_hint": "完成「落成新居」后解锁",
	},
	"dock": {
		"name": "码头", "tag": "港口", "cost": 12, "pop": 2, "tax": 1.0,
		"desc": "+2 居民 · 每潮汐 +1 潮贝",
		"hint": "建在紧邻陆地的开阔水面上",
	},
	"lighthouse": {
		"name": "灯塔", "tag": "地标", "cost": 22, "pop": 3, "tax": 1.5,
		"desc": "+3 居民 · 每潮汐 +1.5 潮贝",
		"hint": "需要一块空闲陆地",
		"locked_hint": "完成「伸向海面」后解锁",
	},
}

const OBJECTIVES := [
	{"id": "first_house", "title": "落成新居", "desc": "用「民居」添一座小屋", "reward": 12},
	{"id": "first_paths", "title": "曲径通幽", "desc": "用「小径」铺 3 格石板路", "reward": 10},
	{"id": "first_market", "title": "开张集市", "desc": "建一座「集市」，让小镇热闹起来", "reward": 16},
	{"id": "first_dock", "title": "伸向海面", "desc": "在临岸水面建一座「码头」", "reward": 14},
	{"id": "first_lighthouse", "title": "点亮灯塔", "desc": "在岸边建一座「灯塔」", "reward": 25},
	{"id": "auto_growth", "title": "潮汐生长", "desc": "开启「自动生长」，让地块达到 24 个", "reward": 30},
]

const START_SHELLS := 32
const SAVE_VERSION := 4
const STARTER_POND := [Vector2i(-2, 3), Vector2i(-1, 3)]
const DEFAULT_SEED := 84127

var world_seed: int = DEFAULT_SEED
var cont_noise: FastNoiseLite
var detail_noise: FastNoiseLite
var moist_noise: FastNoiseLite

## Vector2i -> {"type": String, "variant": int, "auto": bool}
var buildings: Dictionary = {}
## 玩家/自动生长用「浮土」填出的格子：Vector2i -> true
var fills: Dictionary = {}
## 已解锁的工具
var unlocked: Dictionary = {}
## 玩家亲手放置次数（不含初始小镇和自动生长）
var player_place: Dictionary = {}
## 当前目标序号
var objective_index: int = 0

var shells: int = START_SHELLS
var pop: int = 0
var tax_rate: float = 0.0
var tax_accum: float = 0.0
var counts: Dictionary = {}
var auto_on: bool = false

# 自动生长内部状态
var auto_step_count: int = 0
var auto_special_cd: int = 0
var auto_focus: Vector2i = Vector2i(0, 0)
var _auto_rng := RandomNumberGenerator.new()
var _h_cache: Dictionary = {}

# 初始小镇布局（坐标在 _seed_starter 中校验）
var _starter_ready: bool = false


# ---------------------------------------------------------------------------
# 网格几何（地形与交互共用，保证海岸、悬停与建筑对齐）
# ---------------------------------------------------------------------------

static func cell_from_world(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x / CELL)), int(floor(p.y / CELL)))


static func cell_center(c: Vector2i) -> Vector2:
	return Vector2(float(c.x) * CELL + CELL * 0.5, float(c.y) * CELL + CELL * 0.5)


static func _mix_int(h: int) -> int:
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return h & 0x7fffffff


## 网格顶点抖动（-5.5 ~ +5.5 像素），相邻格子共享同一顶点，所以不会出现裂缝
static func lattice_point(vx: int, vy: int, p_seed: int) -> Vector2:
	var hx := _mix_int(vx * 73856093 + vy * 19349663 + p_seed * 83492791 + 1217)
	var hy := _mix_int(vx * 39916801 + vy * 479001599 + p_seed * 179424673 + 7919)
	var ox := (float(hx % 10000) / 10000.0 - 0.5) * 11.0
	var oy := (float(hy % 10000) / 10000.0 - 0.5) * 11.0
	return Vector2(float(vx) * CELL + ox, float(vy) * CELL + oy)


static func cell_quad(c: Vector2i, p_seed: int) -> PackedVector2Array:
	return PackedVector2Array([
		lattice_point(c.x, c.y, p_seed),
		lattice_point(c.x + 1, c.y, p_seed),
		lattice_point(c.x + 1, c.y + 1, p_seed),
		lattice_point(c.x, c.y + 1, p_seed),
	])


static func cell_visual_center(c: Vector2i, p_seed: int) -> Vector2:
	var q := cell_quad(c, p_seed)
	return (q[0] + q[1] + q[2] + q[3]) * 0.25


static func hash_cell(c: Vector2i, p_seed: int, salt: int = 0) -> int:
	return _mix_int(c.x * 374761393 + c.y * 668265263 + p_seed * 1442695041 + salt * 2246822519 + 3266489917)


static func rand_cell(c: Vector2i, p_seed: int, salt: int = 0) -> float:
	return float(hash_cell(c, p_seed, salt) % 100000) / 100000.0


func _init(p_seed: int = DEFAULT_SEED, with_starter: bool = true) -> void:
	setup_seed(p_seed)
	if with_starter:
		_seed_starter()


func setup_seed(p_seed: int) -> void:
	world_seed = p_seed
	_auto_rng.seed = p_seed * 13 + 7
	_h_cache.clear()
	cont_noise = FastNoiseLite.new()
	cont_noise.seed = p_seed
	cont_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	cont_noise.frequency = 0.042
	cont_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	cont_noise.fractal_octaves = 4
	cont_noise.fractal_gain = 0.5
	cont_noise.fractal_lacunarity = 2.0

	detail_noise = FastNoiseLite.new()
	detail_noise.seed = p_seed + 977
	detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	detail_noise.frequency = 0.21
	detail_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	detail_noise.fractal_octaves = 2
	detail_noise.fractal_gain = 0.5

	moist_noise = FastNoiseLite.new()
	moist_noise.seed = p_seed + 4211
	moist_noise.noise_type = FastNoiseLite.TYPE_VALUE_CUBIC
	moist_noise.frequency = 0.08


# ---------------------------------------------------------------------------
# 无限地形
# ---------------------------------------------------------------------------

func height_at(x: int, y: int) -> float:
	var key := Vector2i(x, y)
	if _h_cache.has(key):
		return _h_cache[key]
	var fx := float(x)
	var fy := float(y)
	var r2 := fx * fx + fy * fy
	var hn := 0.49 + cont_noise.get_noise_2d(fx, fy) * 0.20 + detail_noise.get_noise_2d(fx, fy) * 0.05
	# 起始岛：一枚被海风磨圆的小岛，岸线由角向波浪塑形；外圈平滑汇入无限噪声。
	var r := sqrt(r2)
	var ang := atan2(fy, fx)
	var edge := 5.85 + 0.70 * sin(ang * 2.0 + 0.4) + 0.46 * sin(ang * 3.0 - 1.1) + 0.30 * sin(ang * 5.0 + 2.2)
	var nr := r / edge
	var h_start := 0.47
	if nr < 1.10:
		var t := smoothstep(0.70, 1.09, nr)
		h_start = lerpf(0.672, 0.468, t) + detail_noise.get_noise_2d(fx * 2.0 + 31.0, fy * 2.0 - 17.0) * 0.022
	var blend := smoothstep(7.7, 10.8, r)
	var h := lerpf(h_start, hn, blend)
	if r < 7.7:
		h = h_start
	if _h_cache.size() < 20000:
		_h_cache[key] = h
	return h


func natural_terrain(c: Vector2i) -> String:
	if c in STARTER_POND:
		return "water"
	var h := height_at(c.x, c.y)
	if h < 0.52:
		return "water"
	if h < 0.575:
		return "beach"
	if h < 0.80:
		return "grass"
	return "highland"


## 有效地形：water / beach / grass / highland / meadow
func terrain_at(c: Vector2i) -> String:
	if fills.has(c):
		return "meadow"
	return natural_terrain(c)


func is_land(c: Vector2i) -> bool:
	return terrain_at(c) != "water"


func is_natural_land(c: Vector2i) -> bool:
	return natural_terrain(c) != "water"


func has_land_adjacent(c: Vector2i) -> bool:
	for d in DIRECTIONS_4:
		if is_land(c + d):
			return true
	return false


func has_natural_water_adjacent(c: Vector2i) -> bool:
	for d in DIRECTIONS_4:
		if terrain_at(c + d) == "water":
			return true
	return false


## 开阔水面：本格是水，且四邻至少还有两格水；避免把小池塘当成码头
func is_open_water(c: Vector2i) -> bool:
	if terrain_at(c) != "water":
		return false
	var n := 0
	for d in DIRECTIONS_4:
		if terrain_at(c + d) == "water":
			n += 1
	return n >= 2


func moisture_at(c: Vector2i) -> float:
	return moist_noise.get_noise_2d(float(c.x), float(c.y)) * 0.5 + 0.5


# ---------------------------------------------------------------------------
# 初始小镇
# ---------------------------------------------------------------------------

func _seed_starter() -> void:
	unlocked = {"land": true, "house": true, "path": true, "garden": true, "dock": true, "market": false, "lighthouse": false}
	for t in BLOCK_ORDER:
		player_place[t] = 0
	buildings.clear()
	fills.clear()
	shells = START_SHELLS
	objective_index = 0
	auto_on = false
	auto_step_count = 0
	auto_special_cd = 0
	tax_accum = 0.0

	# 一组成熟而小巧的启动村落，留下充足的创作空间。
	var layout := [
		["house", Vector2i(-1, 0), 0],
		["house", Vector2i(2, -1), 1],
		["house", Vector2i(-1, -2), 2],
		["path", Vector2i(-1, -1), 0],
		["path", Vector2i(0, 0), 0],
		["path", Vector2i(1, 0), 0],
		["path", Vector2i(0, 1), 0],
		["path", Vector2i(2, 0), 0],
		["path", Vector2i(3, 0), 0],
		["path", Vector2i(4, 0), 0],
		["path", Vector2i(5, 1), 0],
		["garden", Vector2i(-2, 2), 0],
		["garden", Vector2i(3, 1), 1],
	]
	# 若噪声导致某格不是陆地（理论上起始岛已保证），就近寻找可用格
	for item in layout:
		var t: String = item[0]
		var want: Vector2i = item[1]
		var c := _nearest_valid(t, want, 4)
		if c == Vector2i(999, 999):
			continue
		var variant: int = item[2]
		if t == "garden" and c == Vector2i(3, 1):
			variant = 1
		_put_start(t, c, variant)

	# 码头：在起始岛东岸找一片临岸的浅水，正对主街尽头
	var dock_cell := _find_starter_dock(Vector2i(6, 1))
	if dock_cell != Vector2i(999, 999):
		_put_start("dock", dock_cell, 0)

	recalc_stats()
	_starter_ready = true


func _put_start(type: String, c: Vector2i, variant: int) -> void:
	if type == "land":
		fills[c] = true
	else:
		buildings[c] = {"type": type, "variant": variant, "auto": false}


func _nearest_valid(type: String, want: Vector2i, radius: int) -> Vector2i:
	for r in range(radius + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if max(abs(dx), abs(dy)) != r:
					continue
				var c := want + Vector2i(dx, dy)
				if buildings.has(c) or fills.has(c):
					continue
				if type == "dock":
					if is_open_water(c) and has_land_adjacent(c):
						return c
				elif is_land(c):
					return c
	return Vector2i(999, 999)


func _find_starter_dock(want: Vector2i) -> Vector2i:
	for r in range(0, 6):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if max(abs(dx), abs(dy)) != r:
					continue
				var c := want + Vector2i(dx, dy)
				if buildings.has(c) or fills.has(c):
					continue
				if is_open_water(c) and has_land_adjacent(c):
					return c
	return Vector2i(999, 999)


# ---------------------------------------------------------------------------
# 放置 / 移除 / 统计
# ---------------------------------------------------------------------------

func unlock_hint(type: String) -> String:
	var info: Dictionary = BLOCKS[type]
	return str(info.get("locked_hint", "尚未解锁"))


func validate_place(type: String, c: Vector2i) -> String:
	if not BLOCKS.has(type):
		return "未知的地块"
	if not unlocked.get(type, false):
		return unlock_hint(type)
	if buildings.has(c):
		return "这里已经有建筑了"
	if type == "land":
		if fills.has(c):
			return "这里已经是草甸"
		if natural_terrain(c) != "water":
			return "浮土只能填在空水面上"
		return ""
	if type == "dock":
		if terrain_at(c) != "water":
			return "码头要建在水面上"
		if not has_land_adjacent(c):
			return "码头需要紧邻陆地"
		if not is_open_water(c):
			return "这里水面太窄，码头要建在开阔水面上"
		return ""
	if terrain_at(c) == "water":
		return "这里是水面，先用「浮土」填出陆地"
	return ""


func can_afford(type: String) -> bool:
	return shells >= int(BLOCKS[type]["cost"])


func place(type: String, c: Vector2i, source: String = "player") -> bool:
	if source == "player":
		if validate_place(type, c) != "":
			return false
		if not can_afford(type):
			return false
		shells -= int(BLOCKS[type]["cost"])
		player_place[type] = int(player_place.get(type, 0)) + 1
	elif not _is_empty_for_auto(type, c):
		return false

	if type == "land":
		fills[c] = true
	else:
		var variant := _variant_for(type, c)
		buildings[c] = {"type": type, "variant": variant, "auto": source == "auto"}
	recalc_stats()
	return true


func _variant_for(type: String, c: Vector2i) -> int:
	var h := absi((c.x * 73856093) ^ (c.y * 19349663) ^ (world_seed * 83492791))
	if type == "house":
		return h % 4
	if type == "garden":
		return h % 2
	return 0


func remove_at(c: Vector2i, by_player: bool = true) -> Dictionary:
	if buildings.has(c):
		var b: Dictionary = buildings[c]
		var type: String = b["type"]
		buildings.erase(c)
		var refund := int(BLOCKS[type]["cost"]) / 2 if by_player else 0
		if by_player:
			shells += refund
		recalc_stats()
		return {"removed": type, "refund": refund, "cell": c}
	if fills.has(c):
		fills.erase(c)
		var refund2 := 1 if by_player else 0
		if by_player:
			shells += refund2
		recalc_stats()
		return {"removed": "land", "refund": refund2, "cell": c}
	return {}


func recalc_stats() -> void:
	counts = {}
	for t in BLOCK_ORDER:
		counts[t] = 0
	pop = 0
	tax_rate = 0.0
	for b in buildings.values():
		var t: String = b["type"]
		counts[t] = int(counts.get(t, 0)) + 1
		pop += int(BLOCKS[t]["pop"])
		tax_rate += float(BLOCKS[t]["tax"])


func block_count() -> int:
	return buildings.size() + fills.size()


func add_tax(delta: float) -> int:
	# 返回本帧实际入账的潮贝
	if tax_rate <= 0.0:
		return 0
	# tax_rate 表示「每潮汐（4 秒）」的产出
	tax_accum += tax_rate * delta * 0.25
	if tax_accum <= 0.0:
		return 0
	var whole := int(floor(tax_accum))
	if whole > 0:
		tax_accum -= float(whole)
		shells += whole
	return whole


# ---------------------------------------------------------------------------
# 目标链
# ---------------------------------------------------------------------------

func objective_progress(idx: int = -1) -> Array:
	if idx < 0:
		idx = objective_index
	if idx >= OBJECTIVES.size():
		return [1, 1, true]
	var cur := 0
	var target := 1
	match str(OBJECTIVES[idx]["id"]):
		"first_house":
			cur = int(player_place.get("house", 0))
			target = 1
		"first_paths":
			cur = int(player_place.get("path", 0))
			target = 3
		"first_market":
			cur = int(player_place.get("market", 0))
			target = 1
		"first_dock":
			cur = int(player_place.get("dock", 0))
			target = 1
		"first_lighthouse":
			cur = int(player_place.get("lighthouse", 0))
			target = 1
		"auto_growth":
			cur = block_count() if auto_on else min(block_count(), 23)
			target = 24
	return [min(cur, target), target, cur >= target]


## 返回本次新完成的目标列表：[{index, title, reward, unlock}]
func check_objectives() -> Array:
	var done := []
	var guard := 0
	while objective_index < OBJECTIVES.size() and guard < 12:
		guard += 1
		var prog := objective_progress(objective_index)
		if not prog[2]:
			break
		var obj: Dictionary = OBJECTIVES[objective_index]
		shells += int(obj["reward"])
		var new_unlock := ""
		match str(obj["id"]):
			"first_house":
				if not unlocked.get("market", false):
					unlocked["market"] = true
					new_unlock = "market"
			"first_dock":
				if not unlocked.get("lighthouse", false):
					unlocked["lighthouse"] = true
					new_unlock = "lighthouse"
		done.append({
			"index": objective_index,
			"id": obj["id"],
			"title": obj["title"],
			"desc": obj["desc"],
			"reward": int(obj["reward"]),
			"unlock": new_unlock,
		})
		objective_index += 1
	return done


# ---------------------------------------------------------------------------
# 自动生长：会填海、修路、盖房、开集市、伸码头、点灯塔，永续向外
# ---------------------------------------------------------------------------

func _is_empty_for_auto(type: String, c: Vector2i) -> bool:
	if buildings.has(c):
		return false
	if type == "land":
		return not fills.has(c) and natural_terrain(c) == "water"
	if type == "dock":
		return is_open_water(c) and has_land_adjacent(c)
	if terrain_at(c) == "water":
		return false
	if not unlocked.get("market", false) and type == "market":
		return false
	if not unlocked.get("lighthouse", false) and type == "lighthouse":
		return false
	return true


func _candidate_cells(radius: int = 2) -> Dictionary:
	var cells := {}
	for c in buildings.keys():
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if dx == 0 and dy == 0:
					continue
				var n: Vector2i = (c as Vector2i) + Vector2i(dx, dy)
				if not cells.has(n):
					cells[n] = true
	return cells


func _neighbor_building_count(c: Vector2i, paths_only: bool = false) -> int:
	var n := 0
	for d in DIRECTIONS_8:
		var b = buildings.get(c + d)
		if b != null:
			if paths_only and b["type"] != "path":
				continue
			n += 1
	return n


func _land_growth_spot(desired: String, candidates: Dictionary) -> Vector2i:
	var scored := []
	for c in candidates.keys():
		if buildings.has(c):
			continue
		if terrain_at(c) == "water":
			continue
		var adj_b := _neighbor_building_count(c)
		if adj_b <= 0:
			continue
		var adj_p := _neighbor_building_count(c, true)
		var score := 0.0
		if desired == "house":
			if adj_b > 5:
				continue
			score = float(adj_p) * 2.2 + float(adj_b) * 0.85
			if adj_b >= 2 and adj_b <= 4:
				score += 2.2
			if adj_p == 0:
				score -= 1.4
		elif desired == "path":
			score = float(adj_p) * 2.1 + float(adj_b) * 0.45
			if adj_p >= 2:
				score += 1.4
			if adj_p == 0 and adj_b == 1:
				score += 0.5
		else:
			score = float(adj_b)
		score += _auto_rng.randf() * 1.35
		# 轻微偏好离初始岛近的地方，让核心聚落更紧凑
		score -= Vector2(c).length() * 0.025
		scored.append({"c": c, "s": score})
	if scored.is_empty():
		return Vector2i(999999, 999999)
	scored.sort_custom(func(a, b): return a["s"] > b["s"])
	var pick := 0
	if scored.size() > 1 and _auto_rng.randf() < 0.38:
		pick = 1
	if scored.size() > 2 and _auto_rng.randf() < 0.16:
		pick = 2
	return scored[pick]["c"]


func _water_fill_spot(candidates: Dictionary) -> Vector2i:
	var scored := []
	for c in candidates.keys():
		if buildings.has(c) or fills.has(c):
			continue
		if natural_terrain(c) != "water":
			continue
		# 要能接到陆地上（邻接任意陆地），形成自然的岛岸扩张
		var land_adj := 0
		for d in DIRECTIONS_4:
			if is_land(c + d):
				land_adj += 1
		if land_adj <= 0:
			continue
		var adj_b := _neighbor_building_count(c)
		if adj_b <= 0:
			continue
		var score := float(land_adj) * 1.15 + float(adj_b) * 0.9 + _auto_rng.randf() * 2.0
		score -= Vector2(c).length() * 0.03
		scored.append({"c": c, "s": score})
	if scored.is_empty():
		return Vector2i(999999, 999999)
	scored.sort_custom(func(a, b): return a["s"] > b["s"])
	return scored[0]["c"]


func _special_spot(kind: String, candidates: Dictionary) -> Vector2i:
	var scored := []
	for c in candidates.keys():
		if buildings.has(c):
			continue
		var adj_b := _neighbor_building_count(c)
		if adj_b <= 0:
			continue
		var score := -Vector2(c).length() * 0.12 + _auto_rng.randf() * 1.6
		match kind:
			"dock":
				if not is_open_water(c) or not has_land_adjacent(c):
					continue
				var adj_land := 0
				for d in DIRECTIONS_4:
					if is_land(c + d):
						adj_land += 1
				# 别堵在小海湾里：优先只有一两面临陆的水面
				if adj_land > 2:
					continue
				score += float(adj_b) * 0.55
			"garden":
				if terrain_at(c) == "water":
					continue
				if adj_b > 3:
					continue
				score += (2.0 if adj_b == 1 else 0.8) + float(_neighbor_building_count(c, true)) * 0.35
			"market":
				if terrain_at(c) == "water":
					continue
				var adj_p := _neighbor_building_count(c, true)
				if adj_p <= 0:
					continue
				score += float(adj_p) * 1.4 + float(adj_b) * 0.4
			"lighthouse":
				if terrain_at(c) == "water":
					continue
				if not has_natural_water_adjacent(c):
					continue
				if _neighbor_building_count(c) > 2:
					continue
				score += float(adj_b) * 0.5
		scored.append({"c": c, "s": score})
	if scored.is_empty():
		return Vector2i(999999, 999999)
	scored.sort_custom(func(a, b): return a["s"] > b["s"])
	return scored[0]["c"]


## 执行一步自动生长。返回 {ok, type, cell, focus, filled?}
func auto_step() -> Dictionary:
	if buildings.is_empty():
		return {"ok": false}
	auto_step_count += 1
	if auto_special_cd > 0:
		auto_special_cd -= 1

	var candidates := _candidate_cells(2)
	var houses := int(counts.get("house", 0))
	var paths := int(counts.get("path", 0))
	var gardens := int(counts.get("garden", 0))
	var markets := int(counts.get("market", 0))
	var docks := int(counts.get("dock", 0))
	var lighthouses := int(counts.get("lighthouse", 0))

	# 1) 有节制地穿插地标与公共建筑
	if auto_special_cd == 0 and auto_step_count % 2 == 0:
		var special := ""
		if houses >= 11 and lighthouses < 1 + int((houses - 8) / 14):
			special = "lighthouse"
		elif docks < 1 + int(houses / 5):
			special = "dock"
		elif houses >= 6 and markets < 1 + int(houses / 7):
			special = "market"
		elif gardens < 2 + int(houses / 4):
			special = "garden"
		if special != "":
			var sc := _special_spot(special, candidates)
			if sc.x != 999999:
				if place(special, sc, "auto"):
					auto_focus = sc
					auto_special_cd = 2
					return {"ok": true, "type": special, "cell": sc, "focus": sc}

	# 2) 选择下一块该铺小径还是盖民居
	var want_path := paths < int(houses * 1.18) + 1 or (auto_step_count % 4 == 0 and paths < houses * 2 + 2)
	var desired := "path" if want_path else "house"
	var spot := _land_growth_spot(desired, candidates)
	if spot.x == 999999 and desired == "path":
		desired = "house"
		spot = _land_growth_spot(desired, candidates)
	elif spot.x == 999999 and desired == "house":
		desired = "path"
		spot = _land_growth_spot(desired, candidates)

	var good_land := 0
	if spot.x == 999999:
		good_land = 0
	else:
		# 看看周围还剩多少空地，快满了就先填海
		for c in candidates.keys():
			if _is_empty_for_auto("house", c) and _neighbor_building_count(c) > 0:
				good_land += 1

	if spot.x == 999999 or (good_land <= 3 and auto_step_count % 2 == 1):
		var wc := _water_fill_spot(candidates)
		if wc.x != 999999 and place("land", wc, "auto"):
			auto_focus = wc
			return {"ok": true, "type": "land", "cell": wc, "focus": wc, "filled": true}

	if spot.x != 999999 and place(desired, spot, "auto"):
		auto_focus = spot
		return {"ok": true, "type": desired, "cell": spot, "focus": spot}

	# 3) 兜底：任何可填的水面
	var fallback := _water_fill_spot(candidates)
	if fallback.x != 999999 and place("land", fallback, "auto"):
		auto_focus = fallback
		return {"ok": true, "type": "land", "cell": fallback, "focus": fallback, "filled": true}

	return {"ok": false}


## 在远端寻找一块新大陆，供「远航」使用；找不到陆地就返回最近的格子
func find_land_near(target: Vector2i, radius: int = 26) -> Vector2i:
	var best := target
	var best_d := 999999
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var c := target + Vector2i(dx, dy)
			if is_natural_land(c) and natural_terrain(c) in ["grass", "beach"]:
				var d := dx * dx + dy * dy
				if d < best_d:
					best_d = d
					best = c
	return best


# ---------------------------------------------------------------------------
# 存档
# ---------------------------------------------------------------------------

func to_dict(camera: Vector2 = Vector2.ZERO, zoom: float = 1.0) -> Dictionary:
	var blist := []
	for c in buildings.keys():
		var b: Dictionary = buildings[c]
		blist.append([c.x, c.y, b["type"], b["variant"], b["auto"]])
	var flist := []
	for c in fills.keys():
		flist.append([c.x, c.y])
	return {
		"version": SAVE_VERSION,
		"seed": world_seed,
		"buildings": blist,
		"fills": flist,
		"unlocked": unlocked.duplicate(),
		"player_place": player_place.duplicate(),
		"objective_index": objective_index,
		"shells": shells,
		"auto_on": auto_on,
		"auto_step_count": auto_step_count,
		"auto_focus": [auto_focus.x, auto_focus.y],
		"tax_accum": tax_accum,
		"camera": [camera.x, camera.y],
		"zoom": zoom,
		"saved_at": Time.get_unix_time_from_system(),
	}


func load_dict(d: Dictionary) -> bool:
	if int(d.get("version", 0)) != SAVE_VERSION:
		return false
	setup_seed(int(d.get("seed", DEFAULT_SEED)))
	buildings.clear()
	fills.clear()
	for item in d.get("buildings", []):
		if typeof(item) != TYPE_ARRAY or item.size() < 4:
			continue
		var c := Vector2i(int(item[0]), int(item[1]))
		var t := str(item[2])
		if not BLOCKS.has(t):
			continue
		buildings[c] = {"type": t, "variant": int(item[3]), "auto": bool(item[4]) if item.size() > 4 else false}
	for item in d.get("fills", []):
		if typeof(item) == TYPE_ARRAY and item.size() >= 2:
			fills[Vector2i(int(item[0]), int(item[1]))] = true
	unlocked = {"land": true, "house": true, "path": true, "garden": true, "dock": true, "market": false, "lighthouse": false}
	var ud = d.get("unlocked", {})
	if typeof(ud) == TYPE_DICTIONARY:
		for k in ud.keys():
			unlocked[str(k)] = bool(ud[k])
	player_place = {}
	for t in BLOCK_ORDER:
		player_place[t] = 0
	var pp = d.get("player_place", {})
	if typeof(pp) == TYPE_DICTIONARY:
		for k in pp.keys():
			player_place[str(k)] = int(pp[k])
	objective_index = clampi(int(d.get("objective_index", 0)), 0, OBJECTIVES.size())
	shells = max(0, int(d.get("shells", START_SHELLS)))
	auto_on = bool(d.get("auto_on", false))
	auto_step_count = int(d.get("auto_step_count", 0))
	auto_special_cd = 0
	auto_focus = Vector2i(0, 0)
	var af = d.get("auto_focus", null)
	if typeof(af) == TYPE_ARRAY and af.size() >= 2:
		auto_focus = Vector2i(int(af[0]), int(af[1]))
	tax_accum = float(d.get("tax_accum", 0.0))
	recalc_stats()
	return true
