extends SceneTree
## 潮屿叠境 · 数据层与可玩流程自动测试
## 运行: godot --headless --path . -s tests/test_model.gd

var failures := 0
var checks := 0


func ok(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		print("  [FAIL] ", msg)
	else:
		print("  [ok] ", msg)


func _init() -> void:
	_run()
	print("\n==== RESULT: %d checks, %d failures ====" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _run() -> void:
	print("== 1. 起始小镇与地形 ==")
	var m := WorldModel.new()
	ok(m.block_count() == 14, "起始有 14 个地块 (实际 %d)" % m.block_count())
	ok(m.pop == 16, "起始居民 16 (实际 %d)" % m.pop)
	ok(m.shells == WorldModel.START_SHELLS, "起始潮贝 32")
	ok(str(m.buildings[Vector2i(6, 1)]["type"]) == "dock", "起始码头位于东岸 (6,1)")
	ok(m.terrain_at(Vector2i(-2, 3)) == "water" and m.terrain_at(Vector2i(-1, 3)) == "water", "起始小湖为水面")
	ok(m.natural_terrain(Vector2i(-2, 3)) == "water", "小湖属于自然水面")
	ok(m.validate_place("dock", Vector2i(-2, 3)) != "", "小湖太窄，不能停靠码头")
	ok(m.validate_place("dock", Vector2i(6, 2)) == "", "东岸开阔水面可以建码头")
	ok(m.validate_place("house", Vector2i(0, 1)) != "", "已有小径的格子不能再放民居")
	ok(m.validate_place("house", Vector2i(-3, 0)) == "", "起始岛有空地可盖第一座民居")
	ok(not m.unlocked["market"] and not m.unlocked["lighthouse"], "集市与灯塔初始未解锁")

	print("== 2. 无限地形 ==")
	var m2 := WorldModel.new(WorldModel.DEFAULT_SEED, false)
	ok(m2.height_at(12345, -9876) == m2.height_at(12345, -9876), "同坐标高度确定")
	var m3 := WorldModel.new(WorldModel.DEFAULT_SEED, false)
	ok(m3.natural_terrain(Vector2i(888, -777)) == m2.natural_terrain(Vector2i(888, -777)), "不同实例在远处地形一致")
	var land_far := 0
	for i in range(600):
		var c := Vector2i((i * 137) % 500 - 250 + 4000, (i * 271) % 500 - 250 - 3000)
		if m2.is_natural_land(c):
			land_far += 1
	ok(land_far > 20 and land_far < 590, "远海同时存在陆地与海洋 (%d/600 为陆地)" % land_far)
	var far_land := m.find_land_near(Vector2i(500, -320), 26)
	ok(m.is_natural_land(far_land), "远航能在 (500,-320) 附近找到可建造的新岸")

	print("== 3. 放置、拆除与经济 ==")
	var m4 := WorldModel.new()
	ok(not m4.place("house", Vector2i(0, 5), "player"), "水面上不能直接盖房")
	ok(m4.place("land", Vector2i(0, 5), "player"), "浮土可填在空水面上")
	ok(m4.shells == 30, "浮土扣 2 潮贝 (剩 %d)" % m4.shells)
	ok(m4.terrain_at(Vector2i(0, 5)) == "meadow", "浮土把水面变成草甸")
	ok(m4.place("house", Vector2i(0, 5), "player"), "草甸上可以继续叠民居")
	ok(m4.player_place["house"] == 1 and m4.player_place["land"] == 1, "玩家放置次数正确记录")
	ok(m4.pop == 20, "新民居 +4 居民 (实际 %d)" % m4.pop)
	var shells_before := m4.shells
	var res := m4.remove_at(Vector2i(0, 5), true)
	ok(str(res.get("removed", "")) == "house", "拆除民居")
	ok(m4.shells == shells_before + 4, "返还一半潮贝 (4)")
	ok(m4.terrain_at(Vector2i(0, 5)) == "meadow", "拆房后草甸仍在")
	res = m4.remove_at(Vector2i(0, 5), true)
	ok(str(res.get("removed", "")) == "land" and m4.terrain_at(Vector2i(0, 5)) == "water", "再拆一次草甸，恢复海面")
	ok(m4.remove_at(Vector2i(0, 2), true).is_empty(), "空地拆除不产生变化")
	# 潮汐税收：每 4 秒按 tax_rate 结算
	var m5 := WorldModel.new()
	var rate_before := m5.tax_rate
	var got := m5.add_tax(4.0)
	ok(got == int(floor(rate_before)) or got == int(floor(rate_before + 0.0001)), "4 秒税收约等于 tax_rate (%d vs %.2f)" % [got, rate_before])

	print("== 4. 完整目标链与解锁 ==")
	var m6 := WorldModel.new()
	# 目标1：民居
	ok(m6.place("house", Vector2i(-3, 0), "player"), "目标1: 放置民居")
	var done := m6.check_objectives()
	ok(done.size() == 1 and str(done[0]["id"]) == "first_house", "完成「落成新居」")
	ok(m6.unlocked["market"], "完成目标1解锁集市")
	ok(str(done[0]["unlock"]) == "market", "目标1带解锁事件 market")
	ok(m6.shells == 32 - 8 + 12, "目标1奖励 +12 潮贝 (当前 %d)" % m6.shells)
	# 目标2：3 条小径
	ok(m6.place("path", Vector2i(-3, 1), "player") and m6.place("path", Vector2i(-4, 0), "player") and m6.place("path", Vector2i(-3, -1), "player"), "目标2: 放了 3 条小径")
	done = m6.check_objectives()
	ok(done.size() == 1 and str(done[0]["id"]) == "first_paths", "完成「曲径通幽」")
	# 用新模型严格验证 1/2/3 条的进度
	var m6b := WorldModel.new()
	m6b.place("house", Vector2i(-3, 0), "player")
	m6b.check_objectives()
	m6b.place("path", Vector2i(-3, 1), "player")
	m6b.place("path", Vector2i(-4, 0), "player")
	ok(m6b.check_objectives().size() == 0 and m6b.objective_progress()[0] == 2, "小径 2/3 时目标2仍在进行")
	m6b.place("path", Vector2i(-3, -1), "player")
	ok(m6b.check_objectives().size() == 1 and m6b.objective_index == 2, "第 3 条小径完成后进入目标3")
	# 目标3：集市
	ok(m6b.place("market", Vector2i(4, 2), "player"), "目标3: 放置集市")
	done = m6b.check_objectives()
	ok(done.size() == 1 and str(done[0]["id"]) == "first_market", "完成「开张集市」")
	# 目标4：码头
	ok(m6b.place("dock", Vector2i(-4, 4), "player"), "目标4: 在临岸开阔水面建码头")
	done = m6b.check_objectives()
	ok(done.size() == 1 and str(done[0]["id"]) == "first_dock", "完成「伸向海面」")
	ok(m6b.unlocked["lighthouse"] and str(done[0]["unlock"]) == "lighthouse", "完成目标4解锁灯塔")
	# 目标5：灯塔
	ok(m6b.place("lighthouse", Vector2i(5, 3), "player"), "目标5: 在岸边建灯塔")
	done = m6b.check_objectives()
	ok(done.size() == 1 and str(done[0]["id"]) == "first_lighthouse", "完成「点亮灯塔」")
	# 目标6：自动生长 & 区块 20
	ok(m6b.objective_index == 5, "进入最终目标「潮汐生长」")
	ok(m6b.block_count() < 24, "此时地块不足 24，最终目标尚未完成 (%d)" % m6b.block_count())
	m6b.auto_on = true
	var steps := 0
	while m6b.objective_index < 6 and steps < 30:
		var ar := m6b.auto_step()
		if not ar.get("ok", false):
			break
		m6b.check_objectives()
		steps += 1
	ok(m6b.objective_index == 6, "自动生长后完成全部 6 个目标 (steps=%d, blocks=%d)" % [steps, m6b.block_count()])
	ok(m6b.check_objectives().is_empty(), "目标完成后不再重复发奖")

	print("== 5. 自动生长长跑：400 步不枯竭 ==")
	var m7 := WorldModel.new()
	m7.unlocked["market"] = true
	m7.unlocked["lighthouse"] = true
	m7.auto_on = true
	var ok_steps := 0
	var fails := 0
	for i in range(400):
		var r := m7.auto_step()
		if bool(r.get("ok", false)):
			ok_steps += 1
			# 验证每步的自动地块合法
			var c: Vector2i = r["cell"]
			var t: String = str(r["type"])
			if t == "land":
				if not m7.fills.has(c):
					fails += 1
			else:
				if not m7.buildings.has(c) or str(m7.buildings[c]["type"]) != t:
					fails += 1
		else:
			fails += 1
	ok(ok_steps >= 395, "400 次自动生长成功 >=395 次 (成功 %d, 失败 %d)" % [ok_steps, fails])
	ok(m7.block_count() >= 340, "长跑后地块数大幅增长 (当前 %d, 含浮土 %d)" % [m7.block_count(), m7.fills.size()])
	ok(m7.fills.size() > 20, "自动生长会填海造陆 (浮土 %d 格)" % m7.fills.size())
	var hcount := int(m7.counts.get("house", 0))
	var pcount := int(m7.counts.get("path", 0))
	ok(hcount > 80 and pcount > 60, "自动生长持续修路盖房 (民居 %d, 小径 %d)" % [hcount, pcount])
	ok(int(m7.counts.get("market", 0)) >= 5, "自动生长会开新集市 (%d)" % int(m7.counts.get("market", 0)))
	ok(int(m7.counts.get("lighthouse", 0)) >= 3, "自动生长会建新灯塔 (%d)" % int(m7.counts.get("lighthouse", 0)))
	ok(int(m7.counts.get("dock", 0)) >= 5, "自动生长会伸新码头 (%d)" % int(m7.counts.get("dock", 0)))
	# 验证所有自动码头合法：都在开阔水面并紧邻陆地
	var bad_dock := 0
	for c in m7.buildings.keys():
		if str(m7.buildings[c]["type"]) == "dock":
			if m7.terrain_at(c) != "water" or not m7.has_land_adjacent(c):
				bad_dock += 1
	ok(bad_dock == 0, "自动码头全部位于临岸水面 (违规 %d)" % bad_dock)
	var bad_land := 0
	for c in m7.buildings.keys():
		if str(m7.buildings[c]["type"]) != "dock" and m7.terrain_at(c) == "water":
			bad_land += 1
	ok(bad_land == 0, "所有陆地建筑都落在陆地上 (违规 %d)" % bad_land)
	var max_r := 0.0
	for c in m7.buildings.keys():
		max_r = maxf(max_r, Vector2(c).length())
	ok(max_r > 12.0, "聚落已突破起始岛边界向外扩张 (最远格距 %.1f)" % max_r)
	var max_fill_r := 0.0
	for c in m7.fills.keys():
		max_fill_r = maxf(max_fill_r, Vector2(c).length())
	ok(max_fill_r > 6.0, "浮土在起始岛外海展开 (最远浮土 %.1f)" % max_fill_r)

	print("== 6. 存档往返 ==")
	var m8 := WorldModel.new()
	m8.check_objectives()
	m8.place("house", Vector2i(-3, 0), "player")
	m8.check_objectives()
	m8.place("path", Vector2i(-3, 1), "player")
	m8.auto_on = true
	m8.auto_step()
	m8.auto_step()
	m8.auto_step()
	var d := m8.to_dict(Vector2(123.0, -45.0), 1.37)
	var json_txt := JSON.stringify(d)
	var parsed = JSON.parse_string(json_txt)
	var m9 := WorldModel.new(WorldModel.DEFAULT_SEED, false)
	ok(m9.load_dict(parsed), "JSON 往返后 load_dict 成功")
	ok(m9.shells == m8.shells and m9.pop == m8.pop and m9.tax_rate == m8.tax_rate, "资源与人口一致")
	ok(m9.block_count() == m8.block_count() and m9.objective_index == m8.objective_index, "地块数与目标进度一致")
	ok(m9.auto_on == m8.auto_on and m9.unlocked["market"] == m8.unlocked["market"], "自动状态与解锁一致")
	ok(m9.buildings.size() == m8.buildings.size() and m9.fills.size() == m8.fills.size(), "建筑与浮土数量一致")
	var same_layout := true
	for c in m8.buildings.keys():
		if not m9.buildings.has(c) or str(m9.buildings[c]["type"]) != str(m8.buildings[c]["type"]):
			same_layout = false
	ok(same_layout, "建筑位置与类型逐一还原")
	ok(not m9.load_dict({"version": 1}), "旧版/无效存档会被拒绝")
	# 读档后继续自动生长几步
	m9.auto_on = true
	var ok_after := 0
	for i in range(6):
		if bool(m9.auto_step().get("ok", false)):
			ok_after += 1
	ok(ok_after == 6, "读档后自动生长可无缝继续")
