extends Control
## 潮屿叠境 · 克制的悬浮 HUD
## 全部自绘：顶部品牌/目标/资源/自动生长，底部七块地 + 橡皮，静置后自动收起，只留 95%+ 的游戏画面。

signal action_requested(action: String, data: Variant)

const FONT = preload("res://assets/fonts/LXGWWenKai-Medium.ttf")

const UI_INK := Color("#143F46")
const UI_INK_SOFT := Color("#55706F")
const UI_CREAM := Color("#F8F1DF")
const UI_PAPER := Color("#FFF9EC")
const UI_GOLD := Color("#F2C35B")
const UI_GOLD_DARK := Color("#C58B35")
const UI_CORAL := Color("#DD6F58")
const UI_CORAL_DARK := Color("#B44E3E")
const UI_TEAL := Color("#3B9693")
const UI_GREEN := Color("#6C9D5E")
const UI_DARK := Color("#0D3038")

const IDLE_DELAY := 4.5
const CARD_SCALE := {
	"land": 0.74, "house": 0.64, "path": 0.66, "garden": 0.60,
	"market": 0.60, "dock": 0.52, "lighthouse": 0.55, "eraser": 0.62,
}

var model: WorldModel
var selected_tool: String = "house"
var mouse_pos: Vector2 = Vector2(-200, -200)
var mouse_in_window: bool = true

var menu_open: bool = false
var menu_page: String = "main"
var restart_armed: bool = false
var restart_timer: float = 0.0

var time: float = 0.0
var last_activity: float = 0.0
var ui_reveal: float = 1.0
var hover_action: String = ""
var hover_data: Variant = null
var hint_visible: bool = true
var cam_chunk: Vector2i = Vector2i.ZERO

var banners: Array = []
var toasts: Array = []
var card_flash: Dictionary = {}
var shell_pulse_at: float = -99.0
var income_flash: float = 0.0
var income_amount: int = 0
var objective_pop: float = 0.0

# 按需重绘状态（避免 HUD 每帧重复构建大量 StyleBox 与文字）
var _last_redraw_t: float = -1.0
var _last_hover_key: String = "__init__"
var _last_reveal_draw: float = -1.0
var _last_mouse_draw: Vector2 = Vector2(-9999, -9999)
var _last_chunk_draw: Vector2i = Vector2i(999999, 999999)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# ---------------------------------------------------------------------------
# 外部接口
# ---------------------------------------------------------------------------

func note_activity() -> void:
	last_activity = time


func open_menu(page: String = "main") -> void:
	menu_open = true
	menu_page = page
	restart_armed = false
	note_activity()
	queue_redraw()


func close_menu() -> void:
	menu_open = false
	menu_page = "main"
	restart_armed = false
	note_activity()
	queue_redraw()


func pulse_shells(amount: int) -> void:
	shell_pulse_at = time
	income_flash = 1.0
	income_amount = amount
	queue_redraw()


func pulse_objective() -> void:
	objective_pop = 0.0
	queue_redraw()


func flash_card(type: String) -> void:
	card_flash[type] = time
	queue_redraw()


func show_banner(data: Dictionary) -> void:
	var b: Dictionary = data.duplicate()
	b["age"] = 0.0
	b["dur"] = float(data.get("dur", 3.4))
	if banners.size() < 5:
		banners.append(b)
	note_activity()
	queue_redraw()


func toast(text: String, kind: String = "info") -> void:
	if not toasts.is_empty() and str(toasts[toasts.size() - 1]["text"]) == text and float(toasts[toasts.size() - 1]["age"]) < 1.2:
		toasts[toasts.size() - 1]["age"] = 0.0
		note_activity()
		return
	if toasts.size() >= 4:
		toasts.remove_at(0)
	toasts.append({"text": text, "kind": kind, "age": 0.0, "dur": 2.4})
	note_activity()
	queue_redraw()


func advance(delta: float) -> void:
	time += delta
	restart_timer = maxf(0.0, restart_timer - delta)
	if restart_armed and restart_timer <= 0.0:
		restart_armed = false
	income_flash = maxf(0.0, income_flash - delta * 1.15)
	objective_pop += delta
	if not card_flash.is_empty():
		for ck in card_flash.keys():
			if time - float(card_flash[ck]) > 2.4:
				card_flash.erase(ck)

	if not banners.is_empty():
		banners[0]["age"] = float(banners[0]["age"]) + delta
		if float(banners[0]["age"]) > float(banners[0]["dur"]) + 0.32:
			banners.remove_at(0)
	if not toasts.is_empty():
		toasts[0]["age"] = float(toasts[0]["age"]) + delta
		if float(toasts[0]["age"]) > float(toasts[0]["dur"]) + 0.25:
			toasts.remove_at(0)
		elif toasts.size() > 1 and float(toasts[0]["age"]) > float(toasts[0]["dur"]):
			# 等淡出结束再切下一条
			pass

	var busy := not banners.is_empty() or not toasts.is_empty()
	var want_quiet: bool = (time - last_activity > IDLE_DELAY) and not menu_open and not busy
	ui_reveal = move_toward(ui_reveal, 0.0 if want_quiet else 1.0, delta * 5.2)

	# 悬停探测
	hover_action = ""
	hover_data = null
	if menu_open:
		for b in _modal_buttons():
			if Rect2(b["rect"]).has_point(mouse_pos):
				hover_action = str(b["action"])
				hover_data = b.get("data")
				break
	elif ui_reveal > 0.35:
		var lay := compute_layout()
		var acts := []
		acts.append({"rect": lay["menu"], "action": "menu", "data": null})
		acts.append({"rect": lay["auto"], "action": "auto", "data": null})
		acts.append({"rect": lay["voyage"], "action": "voyage", "data": null})
		for card in lay["cards"]:
			acts.append({"rect": card["rect"], "action": "tool", "data": card["type"]})
		for a in acts:
			if Rect2(a["rect"]).has_point(mouse_pos):
				hover_action = str(a["action"])
				hover_data = a["data"]
				break

	# 仅在画面发生变化或需要播放小幅动画时重绘
	var hk := "%s|%s" % [hover_action, str(hover_data)]
	var need_redraw: bool = false
	if menu_open or restart_armed or not banners.is_empty() or not toasts.is_empty():
		need_redraw = true
	elif hover_action != "" or _last_hover_key != "":
		need_redraw = true
	elif income_flash > 0.0 or objective_pop < 0.4 or (time - shell_pulse_at) < 0.6:
		need_redraw = true
	elif absf(ui_reveal - _last_reveal_draw) > 0.002:
		need_redraw = true
	elif mouse_pos != _last_mouse_draw or cam_chunk != _last_chunk_draw:
		need_redraw = true
	elif hk != _last_hover_key:
		need_redraw = true
	elif model.auto_on and (time - _last_redraw_t) > 0.12:
		need_redraw = true
	elif not card_flash.is_empty():
		need_redraw = true
	if hk != _last_hover_key:
		need_redraw = true
	if need_redraw:
		queue_redraw()
		_last_redraw_t = time
		_last_hover_key = hk
		_last_reveal_draw = ui_reveal
		_last_mouse_draw = mouse_pos
		_last_chunk_draw = cam_chunk


## 鼠标点击：返回 true 表示被 HUD 消费；否则应交给世界处理
func handle_click(pos: Vector2) -> bool:
	if menu_open:
		for b in _modal_buttons():
			if Rect2(b["rect"]).has_point(pos):
				action_requested.emit(str(b["action"]), b.get("data"))
				return true
		return true
	var lay := compute_layout()
	for card in lay["cards"]:
		if Rect2(card["rect"]).has_point(pos):
			action_requested.emit("tool", card["type"])
			return true
	if Rect2(lay["menu"]).has_point(pos):
		action_requested.emit("menu", null)
		return true
	if Rect2(lay["auto"]).has_point(pos):
		action_requested.emit("auto", null)
		return true
	if Rect2(lay["voyage"]).has_point(pos):
		action_requested.emit("voyage", null)
		return true
	# 点击顶部其它信息区/面板底，不应穿透到世界里放地块
	for k in ["brand", "objective", "shells", "pop", "palette"]:
		if Rect2(lay[k]).grow(4.0).has_point(pos):
			return true
	if not banners.is_empty() and _banner_rect().has_point(pos):
		return true
	if not toasts.is_empty() and _toast_rect().has_point(pos):
		return true
	return false


func _toast_rect() -> Rect2:
	if toasts.is_empty():
		return Rect2()
	var text: String = str(toasts[0]["text"])
	var tw := Art.text_w(FONT, text, 13)
	var w: float = min(size.x - 24.0, tw + 44.0)
	var h := 34.0
	var x := (size.x - w) * 0.5
	var pal_top: float = size.y - 14.0 - 84.0
	var age: float = float(toasts[0]["age"])
	var yc := pal_top - 48.0 - (1.0 - clampf(age / 0.18, 0.0, 1.0)) * 6.0
	return Rect2(x, yc - h * 0.5, w, h)


func is_over_ui(pos: Vector2) -> bool:
	if menu_open:
		return true
	var lay := compute_layout()
	for k in ["brand", "objective", "shells", "pop", "voyage", "auto", "menu", "palette"]:
		if Rect2(lay[k]).grow(3.0).has_point(pos):
			return true
	if not banners.is_empty() and _banner_rect().has_point(pos):
		return true
	if not toasts.is_empty() and toasts[0]["age"] < float(toasts[0]["dur"]) + 0.12 and _toast_rect().grow(2.0).has_point(pos):
		return true
	return false


# ---------------------------------------------------------------------------
# 布局
# ---------------------------------------------------------------------------

func compute_layout() -> Dictionary:
	var w := size.x
	var h := size.y
	var top_y := 16.0
	var brand := Rect2(22, top_y, 178, 40)
	var menu := Rect2(w - 22 - 40, top_y, 40, 40)
	var auto_r := Rect2(menu.position.x - 8 - 116, top_y, 116, 40)
	var voyage := Rect2(auto_r.position.x - 8 - 40, top_y, 40, 40)
	var pop_r := Rect2(voyage.position.x - 8 - 78, top_y, 78, 40)
	var shells_r := Rect2(pop_r.position.x - 8 - 76, top_y, 76, 40)

	var left_limit := brand.end.x + 12.0
	var right_limit := shells_r.position.x - 12.0
	var obj_w: float = min(420.0, max(240.0, right_limit - left_limit))
	var obj_x: float = clampf(w * 0.5 - obj_w * 0.5, left_limit, maxf(left_limit, right_limit - obj_w))
	var objective := Rect2(obj_x, top_y, obj_w, 40)

	var card_w := 62.0
	var card_h := 68.0
	var gap := 6.0
	var pad := 8.0
	var eraser_w := 48.0
	var inner_w := 7.0 * card_w + 6.0 * gap + gap + 4.0 + eraser_w
	var pal_w := inner_w + pad * 2.0
	var pal_h := card_h + pad * 2.0
	var pal_x: float = clampf(w * 0.5 - pal_w * 0.5, 10.0, maxf(10.0, w - pal_w - 10.0))
	var pal_y := h - 14.0 - pal_h
	var palette := Rect2(pal_x, pal_y, pal_w, pal_h)

	var cards := []
	var x := pal_x + pad
	for i in range(WorldModel.BLOCK_ORDER.size()):
		var t: String = WorldModel.BLOCK_ORDER[i]
		cards.append({"type": t, "rect": Rect2(x, pal_y + pad, card_w, card_h)})
		x += card_w + gap
	x += 4.0
	cards.append({"type": "eraser", "rect": Rect2(x, pal_y + pad, eraser_w, card_h)})

	return {
		"brand": brand, "objective": objective, "shells": shells_r, "pop": pop_r,
		"voyage": voyage, "auto": auto_r, "menu": menu, "palette": palette, "cards": cards,
	}


func _modal_geometry() -> Dictionary:
	var cw: float = min(510.0, size.x - 32.0)
	var ch := 486.0 if menu_page == "main" else 552.0
	ch = min(ch, size.y - 24.0)
	var card := Rect2((size.x - cw) * 0.5, (size.y - ch) * 0.5, cw, ch)
	var bw := cw - 76.0
	var bx := card.position.x + 38.0
	var sub_h := 112.0 if menu_page == "help" else 72.0
	return {"card": card, "bx": bx, "bw": bw, "sub_h": sub_h}


func _modal_buttons() -> Array:
	var g := _modal_geometry()
	var card: Rect2 = g["card"]
	var bx: float = g["bx"]
	var bw: float = g["bw"]
	var out := []
	if menu_page == "main":
		var by := card.position.y + 250.0
		out.append({"rect": Rect2(bx, by, bw, 48), "action": "resume", "data": null})
		var half := (bw - 12.0) * 0.5
		out.append({"rect": Rect2(bx, by + 60.0, half, 44), "action": "voyage", "data": null})
		out.append({"rect": Rect2(bx + half + 12.0, by + 60.0, half, 44), "action": "help", "data": null})
		out.append({"rect": Rect2(bx, by + 116.0, bw * 0.62, 40), "action": "restart", "data": null})
		out.append({"rect": Rect2(bx + bw * 0.64, by + 116.0, bw * 0.36, 40), "action": "quit", "data": null})
	else:
		var close_rect := Rect2(card.position.x + card.size.x - 48, card.position.y + 18, 30, 30)
		out.append({"rect": close_rect, "action": "back", "data": null})
		out.append({"rect": Rect2(bx, card.end.y - 62.0, bw, 44), "action": "back", "data": null})
	return out


func _banner_rect() -> Rect2:
	var w: float = min(556.0, size.x - 40.0)
	var h := 64.0
	var x := (size.x - w) * 0.5
	var y := 66.0
	if not banners.is_empty():
		var age: float = float(banners[0]["age"])
		if age < 0.26:
			y -= (1.0 - age / 0.26) * 12.0
		elif age > float(banners[0]["dur"]):
			y -= ((age - float(banners[0]["dur"])) / 0.32) * 10.0
	return Rect2(x, y, w, h)


# ---------------------------------------------------------------------------
# 绘制
# ---------------------------------------------------------------------------

func _with_a(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)


func _draw() -> void:
	if model == null:
		return
	if menu_open:
		_draw_modal()
		_draw_cursor()
		return
	_draw_game_hud()
	_draw_banner()
	_draw_toast()
	_draw_cursor()


func _draw_game_hud() -> void:
	var lay := compute_layout()
	var rv: float = clampf(ui_reveal, 0.0, 1.0)
	var top_alpha: float = 0.42 + 0.58 * rv
	var soft_alpha: float = clampf((rv - 0.15) / 0.7, 0.0, 1.0)
	var top_off: float = (1.0 - rv) * -8.0

	# 顶部左侧：品牌胶囊与无限区块坐标
	if soft_alpha > 0.01:
		_draw_brand(Rect2(lay["brand"].position + Vector2(0, top_off), lay["brand"].size), soft_alpha)
	_draw_objective(Rect2(lay["objective"].position + Vector2(0, top_off), lay["objective"].size), soft_alpha)

	# 顶部右侧：资源 + 按钮（静置时保留微弱可见）
	_draw_shells(Rect2(lay["shells"].position + Vector2(0, top_off), lay["shells"].size), top_alpha)
	_draw_pop(Rect2(lay["pop"].position + Vector2(0, top_off), lay["pop"].size), top_alpha)
	_draw_round_button(Rect2(lay["voyage"].position + Vector2(0, top_off), lay["voyage"].size), "voyage", top_alpha)
	_draw_auto_button(Rect2(lay["auto"].position + Vector2(0, top_off), lay["auto"].size), top_alpha)
	_draw_round_button(Rect2(lay["menu"].position + Vector2(0, top_off), lay["menu"].size), "menu", top_alpha)

	# 底部调色板：静置后滑出画面
	var slide: float = (1.0 - rv) * 88.0
	_draw_palette(lay, slide, 0.35 + 0.65 * rv)

	# 悬浮提示 / 新手提示
	if rv > 0.72:
		_draw_tooltips(lay)


func _draw_brand(rect: Rect2, alpha: float) -> void:
	Art.rrect(self, rect, _with_a(Color(0.05, 0.21, 0.25, 0.80), alpha), 14, _with_a(Color(1, 1, 1, 0.11), alpha), 1, Color(0, 0, 0, 0.18 * alpha), 10, Vector2(0, 3))
	var badge := rect.position + Vector2(21, 20)
	Art.circle(self, badge, 14.5, _with_a(UI_CREAM, alpha))
	# 迷你岛徽
	Art.ellipse(self, badge + Vector2(0, 4.5), 10.5, 6.0, _with_a(Color("#6CA48D"), alpha), 0.0, 14)
	Art.ellipse(self, badge + Vector2(-0.5, 2.5), 8.2, 4.8, _with_a(Color("#9AC57D"), alpha), 0.0, 14)
	Art.circle(self, badge + Vector2(6.5, -6.5), 3.2, _with_a(UI_GOLD, alpha))
	Art.poly(self, [badge + Vector2(-5.8, 3.6), badge + Vector2(-1.2, -1.8), badge + Vector2(3.4, 3.6)], _with_a(UI_CORAL, alpha))
	Art.circle(self, badge + Vector2(1.0, 2.4), 1.1, _with_a(UI_PAPER, alpha))

	var tx := rect.position.x + 43.0
	var ty := rect.position.y + 19.0
	var tw := Art.text(self, FONT, "潮屿叠境", Vector2(tx, ty), 19, _with_a(UI_CREAM, alpha), 0)
	Art.text(self, FONT, "TIDEFOLD", Vector2(tx + tw + 7.0, ty + 1.5), 8, _with_a(UI_GOLD, 0.92 * alpha), 0)

	# 区块坐标小字
	var coord := "无限画布 · 区块 %d, %d" % [cam_chunk.x, cam_chunk.y]
	Art.text(self, FONT, coord, Vector2(27, 68), 12, _with_a(Color(0.98, 0.95, 0.87, 0.88), alpha), 0, 3, _with_a(Color(0.05, 0.21, 0.25, 0.55), alpha))


func _draw_objective(rect: Rect2, alpha: float) -> void:
	if alpha <= 0.01 or not model:
		return
	var done_all: bool = model.objective_index >= WorldModel.OBJECTIVES.size()
	var idx: int = min(model.objective_index, WorldModel.OBJECTIVES.size() - 1)
	var obj: Dictionary = WorldModel.OBJECTIVES[idx]
	var pop_scale := 1.0
	if objective_pop < 0.35:
		pop_scale = 1.0 + 0.035 * sin((objective_pop / 0.35) * PI)

	var draw_rect := rect
	if pop_scale != 1.0:
		var c := rect.get_center()
		draw_rect = Rect2(rect.position - (rect.size * (pop_scale - 1.0)) * 0.5, rect.size * pop_scale)
	Art.rrect(self, draw_rect, _with_a(Color(0.992, 0.965, 0.902, 0.95), alpha), 20, _with_a(Color("#EAD2A0", 0.9), alpha), 1, Color(0, 0, 0, 0.18 * alpha), 12, Vector2(0, 4))

	var cy := draw_rect.position.y + 19.0
	var x := draw_rect.position.x
	var avail_w := draw_rect.size.x

	# 左侧步骤徽章
	var badge := Vector2(x + 22.0, cy)
	Art.circle(self, badge, 12.0, _with_a(UI_INK, alpha))
	if done_all:
		_draw_check(badge, 6.0, _with_a(UI_GOLD, alpha), 2.2)
	else:
		Art.text(self, FONT, "%02d" % (idx + 1), Vector2(badge.x, badge.y + 0.3), 10, _with_a(UI_GOLD, alpha), 1)

	var reward_w := 0.0
	if not done_all:
		var reward := int(obj["reward"])
		var rt := "+%d" % reward
		var rtw := Art.text_w(FONT, rt, 13)
		reward_w = rtw + 20.0
		Art.text(self, FONT, rt, Vector2(draw_rect.end.x - 14.0, cy), 13, _with_a(UI_GOLD_DARK.darkened(0.15), alpha), 2)
		_draw_shell(Vector2(draw_rect.end.x - 14.0 - rtw - 9.0, cy), 5.6, _with_a(UI_GOLD_DARK, alpha))

	var title := "群岛已苏醒" if done_all else str(obj["title"])
	var desc := "自由叠岛，世界没有边界" if done_all else str(obj["desc"])
	var tx := x + 41.0
	var type_w := Art.text_w(FONT, title, 16)
	var tw := Art.text(self, FONT, title, Vector2(tx, cy), 16, _with_a(UI_INK, alpha), 0)
	var dx := tx + tw + 9.0
	var max_desc_w := draw_rect.end.x - 14.0 - reward_w - 10.0 - dx
	if max_desc_w > 62.0:
		var ds := desc
		while ds.length() > 4 and Art.text_w(FONT, ds, 13) > max_desc_w:
			ds = ds.substr(0, ds.length() - 1)
		if ds != desc:
			ds = ds.substr(0, ds.length() - 1) + "…"
		Art.circle(self, Vector2(dx - 2.0, cy), 1.6, _with_a(UI_GOLD_DARK, 0.8 * alpha))
		Art.text(self, FONT, ds, Vector2(dx + 4.0, cy), 13, _with_a(UI_INK_SOFT, alpha), 0)

	# 底部极细进度线
	var prog := 1.0 if done_all else float(model.objective_index) / float(WorldModel.OBJECTIVES.size())
	var bar_x0 := x + 22.0
	var bar_x1 := draw_rect.end.x - 22.0
	var bar_y := draw_rect.end.y - 4.5
	draw_line(Vector2(bar_x0, bar_y), Vector2(bar_x1, bar_y), _with_a(Color(0.08, 0.25, 0.27, 0.10), alpha), 2.0, true)
	if prog > 0.0:
		draw_line(Vector2(bar_x0, bar_y), Vector2(bar_x0 + (bar_x1 - bar_x0) * prog, bar_y), _with_a(UI_GOLD_DARK, 0.9 * alpha), 2.0, true)


func _draw_shells(rect: Rect2, alpha: float) -> void:
	Art.rrect(self, rect, _with_a(Color(0.992, 0.965, 0.902, 0.95), alpha), 14, _with_a(Color("#EAD2A0", 0.75), alpha), 1, Color(0, 0, 0, 0.16 * alpha), 10, Vector2(0, 3))
	var c := rect.position + Vector2(19, 20)
	var pulse: float = 0.0
	if time - shell_pulse_at < 0.45:
		pulse = 1.0 - (time - shell_pulse_at) / 0.45
		Art.circle(self, c, 11.0 + pulse * 5.0, _with_a(UI_GOLD, 0.28 * pulse * alpha))
	_draw_shell(c, 9.2, _with_a(UI_GOLD_DARK, alpha))
	Art.text(self, FONT, str(model.shells), Vector2(rect.position.x + 35, rect.position.y + 14), 16, _with_a(UI_INK, alpha), 0)
	Art.text(self, FONT, "潮贝", Vector2(rect.position.x + 35, rect.position.y + 29), 9, _with_a(UI_INK_SOFT, alpha), 0)
	if income_flash > 0.0:
		var a := clampf(income_flash * 1.8, 0.0, 1.0) * alpha
		Art.text(self, FONT, "+%d" % income_amount, Vector2(rect.position.x + rect.size.x - 9.0, rect.position.y - 4.0 - (1.0 - income_flash) * 10.0), 13, _with_a(Color("#FCE29A"), a), 2, 3, _with_a(Color(0.05, 0.2, 0.24, 0.55), a))


func _draw_pop(rect: Rect2, alpha: float) -> void:
	Art.rrect(self, rect, _with_a(Color(0.992, 0.965, 0.902, 0.95), alpha), 14, _with_a(Color("#EAD2A0", 0.75), alpha), 1, Color(0, 0, 0, 0.16 * alpha), 10, Vector2(0, 3))
	_draw_person(rect.position + Vector2(19, 20), 9.6, _with_a(UI_TEAL, alpha))
	Art.text(self, FONT, str(model.pop), Vector2(rect.position.x + 35, rect.position.y + 14), 16, _with_a(UI_INK, alpha), 0)
	Art.text(self, FONT, "居民", Vector2(rect.position.x + 35, rect.position.y + 29), 9, _with_a(UI_INK_SOFT, alpha), 0)


func _draw_round_button(rect: Rect2, kind: String, alpha: float) -> void:
	var hovered := hover_action == kind
	var bg := Color(0.07, 0.25, 0.29, 0.86) if not hovered else Color(0.12, 0.36, 0.40, 0.95)
	Art.rrect(self, rect, _with_a(bg, alpha), 14, _with_a(Color(1, 1, 1, 0.13), alpha), 1, Color(0, 0, 0, 0.16 * alpha), 10, Vector2(0, 3))
	var c := rect.get_center()
	if kind == "menu":
		for i in range(3):
			var yy := c.y - 5.0 + i * 5.0
			draw_line(Vector2(c.x - 7.5, yy), Vector2(c.x + 7.5, yy), _with_a(UI_GOLD if hovered else UI_CREAM, alpha), 2.4, true)
	else:
		_draw_sail_icon(c, _with_a(UI_GOLD if hovered else UI_CREAM, alpha))


func _draw_auto_button(rect: Rect2, alpha: float) -> void:
	var on: bool = model.auto_on
	var hovered := hover_action == "auto"
	var c := rect.get_center()
	if on:
		var breathe := 0.5 + 0.5 * sin(time * 3.2)
		Art.rrect(self, rect.grow(2.0 + breathe * 2.0), _with_a(Color(0.96, 0.80, 0.42, 0.14), alpha), 18)
		Art.rrect(self, rect, _with_a(UI_GOLD, alpha), 14, _with_a(Color(1, 0.95, 0.75, 0.65), alpha), 1.5, Color(0, 0, 0, 0.16 * alpha), 10, Vector2(0, 3))
		_draw_cycle(Vector2(c.x - 36.0, c.y), 7.0, _with_a(UI_INK, alpha))
		Art.text(self, FONT, "自动生长", Vector2(c.x - 22.0, c.y), 14, _with_a(UI_INK, alpha), 0)
		Art.circle(self, Vector2(rect.end.x - 12.0, c.y), 2.8 + breathe * 1.0, _with_a(UI_CORAL_DARK, 0.85 * alpha))
	else:
		Art.rrect(self, rect, _with_a(Color(0.07, 0.25, 0.29, 0.86) if not hovered else Color(0.12, 0.36, 0.40, 0.95), alpha), 14, _with_a(Color(1, 1, 1, 0.13), alpha), 1, Color(0, 0, 0, 0.16 * alpha), 10, Vector2(0, 3))
		_draw_cycle(Vector2(c.x - 36.0, c.y), 7.0, _with_a(UI_GOLD, alpha))
		Art.text(self, FONT, "自动生长", Vector2(c.x - 22.0, c.y), 14, _with_a(UI_CREAM, alpha), 0)


func _draw_palette(lay: Dictionary, slide: float, alpha: float) -> void:
	var pal: Rect2 = lay["palette"]
	var pal_rect := Rect2(pal.position + Vector2(0, slide), pal.size)
	# 背景胶囊
	Art.rrect(self, pal_rect, _with_a(Color(0.05, 0.20, 0.24, 0.82), alpha), 27, _with_a(Color(1, 1, 1, 0.12), alpha), 1, Color(0, 0, 0, 0.25 * alpha), 18, Vector2(0, 8))
	# 顶部小提手
	var handle_c := Vector2(pal_rect.get_center().x, pal_rect.position.y + 4.0)
	draw_line(handle_c + Vector2(-16, 0), handle_c + Vector2(16, 0), _with_a(Color(1, 1, 1, 0.20), alpha), 2.2, true)

	for card in lay["cards"]:
		var base: Rect2 = card["rect"]
		var rect := Rect2(base.position + Vector2(0, slide), base.size)
		_draw_card(card["type"], rect, alpha)


func _draw_card(type: String, rect: Rect2, alpha: float) -> void:
	var is_eraser: bool = type == "eraser"
	var hovered: bool = hover_action == "tool" and str(hover_data) == type
	var selected: bool = selected_tool == type
	var locked: bool = (not is_eraser) and (not bool(model.unlocked.get(type, false)))
	var raise := 0.0
	if selected:
		raise = 7.0
	elif hovered:
		raise = 3.0
	var r := Rect2(rect.position - Vector2(0, raise), rect.size)

	# 解锁闪光
	if not is_eraser and card_flash.has(type):
		var fa: float = time - float(card_flash[type])
		if fa >= 0.0 and fa < 2.2:
			var p: float = 0.5 + 0.5 * sin(fa * 8.0)
			Art.rrect(self, r.grow(3.0 + p * 2.5), _with_a(Color(0.98, 0.82, 0.46, 0.28 * (1.0 - fa / 2.2)), alpha), 20)
	# 卡片底
	var bg := Color(0.08, 0.27, 0.31, 0.90)
	var border := Color(1, 1, 1, 0.10)
	var bc := 1
	if selected:
		bg = Color(0.985, 0.955, 0.885, 0.985)
		border = Color(0.94, 0.79, 0.50, 0.95)
		bc = 2
	elif locked:
		bg = Color(0.09, 0.24, 0.28, 0.76)
		border = Color(1, 1, 1, 0.06)
	elif hovered:
		bg = Color(0.12, 0.36, 0.40, 0.96)
		border = Color(1, 1, 1, 0.28)
	Art.rrect(self, r, _with_a(bg, alpha), 15, _with_a(border, alpha), bc, Color(0, 0, 0, (0.26 if selected else 0.16) * alpha), 10 if selected else 6, Vector2(0, 5 if selected else 3))

	var cx := r.get_center().x
	var cy := r.position.y + 27.0
	var icon_alpha: float = (0.30 if locked else 1.0) * alpha
	if not locked or is_eraser:
		Art.draw_block_icon(self, type, Vector2(cx, cy), float(CARD_SCALE.get(type, 0.6)), 0)
		# draw_block_icon 无法直接乘 alpha，锁定卡用后半透明遮罩压暗
	if locked:
		# 遮罩压暗图标，再画锁
		Art.rrect(self, Rect2(r.position + Vector2(4, 4), Vector2(r.size.x - 8, 44)), Color(0.07, 0.22, 0.26, 0.55 * alpha), 10)

	# 快捷键
	if is_eraser:
		Art.text(self, FONT, "X", Vector2(r.position.x + 8, r.position.y + 11), 9, _with_a(Color(1, 1, 1, 0.48 if not selected else 0.55), alpha), 0)
	elif not locked:
		var key_no := str(WorldModel.BLOCK_ORDER.find(type) + 1)
		var kc := _with_a(UI_INK_SOFT if selected else Color(1, 1, 1, 0.55), alpha)
		Art.text(self, FONT, key_no, Vector2(r.position.x + 8, r.position.y + 11), 9, kc, 0)

	# 成本 / 锁
	if locked:
		var lb := Vector2(cx, r.end.y - 12.0)
		_draw_lock(lb + Vector2(-13, 0), 5.0, _with_a(Color(0.97, 0.92, 0.82, 0.75), alpha))
		Art.text(self, FONT, "未解锁", Vector2(cx - 5.0, r.end.y - 11.5), 10, _with_a(Color(0.97, 0.92, 0.82, 0.72), alpha), 0)
		# 锁角标
		_draw_lock(Vector2(r.end.x - 11.0, r.position.y + 12.0), 5.2, _with_a(UI_GOLD, 0.9 * alpha))
	elif is_eraser:
		Art.text(self, FONT, "拆除", Vector2(cx, r.end.y - 11.5), 10, _with_a(UI_INK if selected else Color(0.96, 0.92, 0.83, 0.8), alpha), 1)
	else:
		var cost := int(WorldModel.BLOCKS[type]["cost"])
		var affordable: bool = model.shells >= cost
		var cost_col := UI_INK if selected else Color(0.98, 0.94, 0.85, 0.94)
		if not affordable:
			cost_col = UI_CORAL_DARK if selected else Color("#F4A38F")
		var txt := str(cost)
		var tw := Art.text_w(FONT, txt, 12)
		var start_x := cx - (tw + 12.0) * 0.5
		_draw_shell(Vector2(start_x + 5.0, r.end.y - 11.5), 4.8, _with_a(UI_GOLD_DARK if selected else UI_GOLD, alpha))
		Art.text(self, FONT, txt, Vector2(start_x + 12.0, r.end.y - 11.5), 12, _with_a(cost_col, alpha), 0)


func _draw_tooltips(lay: Dictionary) -> void:
	# 顶部按钮提示
	if hover_action in ["auto", "voyage", "menu"]:
		var text := ""
		match hover_action:
			"auto": text = "暂停自动生长" if model.auto_on else "让小镇自己填海修路盖房，静置时镜头跟随"
			"voyage": text = "远航 · 去下一片海域"
			"menu": text = "菜单（Esc）"
		var anchor_x: float = lay[hover_action].get_center().x
		_draw_tooltip_pill(Vector2(anchor_x, 74.0), text, 0)

	# 地块提示
	if hover_action == "tool":
		var t := str(hover_data)
		var text := ""
		if t == "eraser":
			text = "橡皮擦 · 拆除建筑或浮土，浮土会恢复为海面"
		else:
			var info: Dictionary = WorldModel.BLOCKS[t]
			if not bool(model.unlocked.get(t, false)):
				text = "%s · %s" % [info["name"], model.unlock_hint(t)]
			else:
				text = "%s · %s" % [info["name"], info["desc"]]
				if model.shells < int(info["cost"]):
					text += " · 潮贝不足"
		var pal: Rect2 = lay["palette"]
		var card_center_x := pal.get_center().x
		for card in lay["cards"]:
			if str(card["type"]) == t:
				card_center_x = card["rect"].get_center().x
				break
		_draw_tooltip_pill(Vector2(card_center_x, pal.position.y - 28.0), text, 0, true)
		return

	# 新手提示
	if hint_visible and toasts.is_empty() and ui_reveal > 0.9 and hover_action == "":
		var pal2: Rect2 = lay["palette"]
		_draw_tooltip_pill(Vector2(pal2.get_center().x, pal2.position.y - 28.0), "左键放置 · 右键拆除 · 拖拽 / WASD 平移 · 滚轮缩放", 0, true, 0.82)


func _draw_tooltip_pill(anchor: Vector2, text: String, align_mode: int = 1, clamp_inside: bool = false, alpha_mul: float = 1.0) -> void:
	var fs := 12
	var tw := Art.text_w(FONT, text, fs)
	var w := tw + 28.0
	var h := 30.0
	var left: float = anchor.x - w * 0.5
	if clamp_inside:
		left = clampf(left, 12.0, size.x - w - 12.0)
	var rect := Rect2(left, anchor.y - h * 0.5, w, h)
	Art.rrect(self, rect, Color(0.05, 0.21, 0.25, 0.91 * alpha_mul), 15, Color(1, 1, 1, 0.10 * alpha_mul), 1, Color(0, 0, 0, 0.18 * alpha_mul), 8, Vector2(0, 3))
	Art.text(self, FONT, text, Vector2(rect.get_center().x, rect.get_center().y), fs, Color(0.98, 0.95, 0.87, 0.95 * alpha_mul), 1)


func _draw_banner() -> void:
	if banners.is_empty():
		return
	var b: Dictionary = banners[0]
	var age: float = float(b["age"])
	var dur: float = float(b["dur"])
	var a := 1.0
	if age < 0.26:
		a = clampf(age / 0.26, 0.0, 1.0)
	elif age > dur:
		a = clampf(1.0 - (age - dur) / 0.32, 0.0, 1.0)
	if a <= 0.01:
		return
	var rect := _banner_rect()
	Art.rrect(self, rect, Color(0.995, 0.97, 0.91, 0.97 * a), 20, Color(0.93, 0.80, 0.52, 0.9 * a), 1.2, Color(0, 0, 0, 0.24 * a), 18, Vector2(0, 7))
	var cy := rect.get_center().y
	var badge := Vector2(rect.position.x + 33.0, cy)
	Art.circle(self, badge, 16.0, Color(UI_TEAL.r, UI_TEAL.g, UI_TEAL.b, a))
	Art.circle(self, badge, 12.0, Color(1, 1, 1, 0.13 * a))
	_draw_check(badge, 7.0, Color(1, 1, 1, a), 2.8)

	var title := "目标达成 · %s" % str(b.get("title", ""))
	var desc := str(b.get("desc", ""))
	var unlock := str(b.get("unlock", ""))
	var tx := rect.position.x + 58.0
	Art.text(self, FONT, title, Vector2(tx, rect.position.y + 22.0), 18, Color(UI_INK.r, UI_INK.g, UI_INK.b, a), 0)
	var dtext := "已解锁新地块「%s」" % _block_name(unlock) if unlock != "" else desc
	var dcol := Color(UI_CORAL_DARK.r, UI_CORAL_DARK.g, UI_CORAL_DARK.b, a) if unlock != "" else Color(UI_INK_SOFT.r, UI_INK_SOFT.g, UI_INK_SOFT.b, a)
	Art.text(self, FONT, dtext, Vector2(tx, rect.position.y + 45.0), 13, dcol, 0)

	var reward := int(b.get("reward", 0))
	if reward > 0:
		var rt := "+%d 潮贝" % reward
		var rtw := Art.text_w(FONT, rt, 14)
		Art.text(self, FONT, rt, Vector2(rect.end.x - 22.0, cy), 14, Color(UI_GOLD_DARK.darkened(0.12).r, UI_GOLD_DARK.darkened(0.12).g, UI_GOLD_DARK.darkened(0.12).b, a), 2)
		_draw_shell(Vector2(rect.end.x - 22.0 - rtw - 13.0, cy), 6.2, Color(UI_GOLD_DARK.r, UI_GOLD_DARK.g, UI_GOLD_DARK.b, a))


func _block_name(type: String) -> String:
	if WorldModel.BLOCKS.has(type):
		return str(WorldModel.BLOCKS[type]["name"])
	return type


func _draw_toast() -> void:
	if toasts.is_empty():
		return
	var t: Dictionary = toasts[0]
	var age: float = float(t["age"])
	var dur: float = float(t["dur"])
	var a := 1.0
	if age < 0.18:
		a = age / 0.18
	elif age > dur:
		a = clampf(1.0 - (age - dur) / 0.25, 0.0, 1.0)
	if a <= 0.01:
		return
	var kind: String = str(t.get("kind", "info"))
	var accent := UI_GOLD
	if kind == "error":
		accent = UI_CORAL
	elif kind == "good":
		accent = UI_TEAL
	var text: String = str(t["text"])
	var tw := Art.text_w(FONT, text, 13)
	var w: float = min(size.x - 24.0, tw + 44.0)
	var h := 34.0
	var x := (size.x - w) * 0.5
	var pal_top: float = size.y - 14.0 - 84.0
	var y := pal_top - 48.0 - (1.0 - clampf(age / 0.18, 0.0, 1.0)) * 6.0
	var rect := Rect2(x, y - h * 0.5, w, h)
	Art.rrect(self, rect, Color(0.05, 0.21, 0.25, 0.92 * a), 17, Color(accent.r, accent.g, accent.b, 0.55 * a), 1, Color(0, 0, 0, 0.2 * a), 10, Vector2(0, 4))
	Art.circle(self, Vector2(rect.position.x + 17.0, rect.position.y + 17.0), 3.6, Color(accent.r, accent.g, accent.b, a))
	Art.text(self, FONT, text, Vector2(rect.position.x + 28.0, rect.position.y + 16.7), 13, Color(0.98, 0.95, 0.88, 0.96 * a), 0)


# ---------------------------------------------------------------------------
# 菜单
# ---------------------------------------------------------------------------

func _draw_modal() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.13, 0.16, 0.53))
	var g := _modal_geometry()
	var card: Rect2 = g["card"]
	var bx: float = g["bx"]
	var bw: float = g["bw"]
	Art.rrect(self, card, Color("#FBF4E4"), 28, Color("#E8CF9C"), 1.2, Color(0.01, 0.08, 0.10, 0.42), 34, Vector2(0, 14))
	var buttons := _modal_buttons()

	if menu_page == "main":
		# 徽标 + 标题
		var badge := Vector2(card.position.x + 56.0, card.position.y + 53.0)
		Art.circle(self, badge, 24.0, UI_INK)
		Art.ellipse(self, badge + Vector2(0, 8.0), 17.0, 9.0, Color("#6EA695"))
		Art.ellipse(self, badge + Vector2(-0.8, 5.0), 13.0, 7.2, Color("#9EC77F"))
		Art.circle(self, badge + Vector2(10.5, -11.0), 5.2, UI_GOLD)
		Art.poly(self, [badge + Vector2(-9.0, 6.0), badge + Vector2(-1.8, -3.0), badge + Vector2(5.2, 6.0)], UI_CORAL)
		Art.circle(self, badge + Vector2(1.5, 4.2), 1.8, UI_PAPER)

		Art.text(self, FONT, "潮屿叠境", Vector2(card.position.x + 92.0, card.position.y + 45.0), 28, UI_INK, 0)
		Art.text(self, FONT, "TIDEFOLD · 永远俯瞰的无限叠岛画布", Vector2(card.position.x + 93.0, card.position.y + 72.0), 12, UI_INK_SOFT, 0)
		draw_line(Vector2(card.position.x + 38, card.position.y + 96), Vector2(card.end.x - 38, card.position.y + 96), Color(UI_INK, 0.09), 1.2, true)

		# 三项统计
		var sy := card.position.y + 110.0
		var gap := 8.0
		var cw := (bw - gap * 2.0) / 3.0
		var vals := [["潮贝", str(model.shells)], ["居民", str(model.pop)], ["地块", str(model.block_count())]]
		for i in range(3):
			var r := Rect2(bx + i * (cw + gap), sy, cw, 56)
			Art.rrect(self, r, Color("#F3E9D3"), 14)
			Art.text(self, FONT, vals[i][0], Vector2(r.position.x + 14, r.position.y + 17), 10.5, UI_INK_SOFT, 0)
			Art.text(self, FONT, vals[i][1], Vector2(r.position.x + 14, r.position.y + 38), 21, UI_INK, 0)

		# 当前目标
		var gy := card.position.y + 178.0
		Art.rrect(self, Rect2(bx, gy, bw, 54), Color("#EAF0E0"), 14)
		var done_all: bool = model.objective_index >= WorldModel.OBJECTIVES.size()
		var label := "全部目标完成 · 自由叠岛" if done_all else "当前目标 %02d / %02d" % [model.objective_index + 1, WorldModel.OBJECTIVES.size()]
		Art.text(self, FONT, label, Vector2(bx + 16, gy + 17), 10.5, UI_GREEN.darkened(0.15), 0)
		var desc_txt := "世界仍在生长，没有终点，只有下一座岛。" if done_all else "%s · %s" % [WorldModel.OBJECTIVES[model.objective_index]["title"], WorldModel.OBJECTIVES[model.objective_index]["desc"]]
		Art.text(self, FONT, desc_txt, Vector2(bx + 16, gy + 36), 13, UI_INK, 0)

		# 按钮
		for b in buttons:
			var r: Rect2 = b["rect"]
			var act: String = str(b["action"])
			var hov: bool = hover_action == act
			if act == "resume":
				var col := UI_INK.lightened(0.06) if hov else UI_INK
				Art.rrect(self, r, col, 16, Color(1, 1, 1, 0.12), 1, Color(0.05, 0.2, 0.24, 0.25), 10, Vector2(0, 4))
				Art.text(self, FONT, "继续叠岛", Vector2(r.get_center().x - 7.0, r.get_center().y), 17, UI_CREAM, 1)
				Art.text(self, FONT, "›", Vector2(r.get_center().x + 45.0, r.get_center().y - 1.0), 21, UI_GOLD, 1)
			elif act == "voyage":
				Art.rrect(self, r, Color("#F2E3C1") if not hov else Color("#EBD7AA"), 14, Color("#DABF88"), 1)
				_draw_sail_icon(Vector2(r.position.x + 26.0, r.get_center().y), UI_INK, 0.85)
				Art.text(self, FONT, "启程远航", Vector2(r.position.x + 44.0, r.get_center().y), 14.5, UI_INK, 0)
			elif act == "help":
				Art.rrect(self, r, Color("#F1E7D3") if not hov else Color("#E9DCC2"), 14, Color("#DDCFB2"), 1)
				Art.circle(self, Vector2(r.position.x + 24.0, r.get_center().y), 8.0, Color(UI_INK, 0.9))
				Art.text(self, FONT, "?", Vector2(r.position.x + 24.0, r.get_center().y + 0.5), 12, UI_CREAM, 1)
				Art.text(self, FONT, "操作指南", Vector2(r.position.x + 42.0, r.get_center().y), 14.5, UI_INK, 0)
			elif act == "restart":
				if restart_armed:
					Art.rrect(self, r, Color("#F6DAD0") if not hov else Color("#F1CCBF"), 12, Color("#D98974"), 1)
					Art.text(self, FONT, "再点一次确认重来", Vector2(r.get_center().x, r.get_center().y), 13, UI_CORAL_DARK, 1)
				else:
					if hov:
						Art.rrect(self, r, Color(UI_CORAL, 0.09), 12)
					Art.text(self, FONT, "重新开始", Vector2(r.get_center().x, r.get_center().y), 13, Color(UI_CORAL_DARK, 0.92), 1)
			elif act == "quit":
				if hov:
					Art.rrect(self, r, Color(UI_INK, 0.06), 12)
				Art.text(self, FONT, "退出游戏", Vector2(r.get_center().x, r.get_center().y), 13, UI_INK_SOFT, 1)

		Art.text(self, FONT, "进度自动保存在本地 · Esc 关闭菜单", Vector2(card.get_center().x, card.end.y - 24.0), 11.5, Color(UI_INK_SOFT, 0.75), 1)
	else:
		# 操作指南
		Art.text(self, FONT, "操作指南", Vector2(card.position.x + 40.0, card.position.y + 48.0), 26, UI_INK, 0)
		Art.text(self, FONT, "像搭积木一样，把小镇叠到世界尽头。", Vector2(card.position.x + 41.0, card.position.y + 74.0), 12.5, UI_INK_SOFT, 0)
		draw_line(Vector2(card.position.x + 38, card.position.y + 92), Vector2(card.end.x - 38, card.position.y + 92), Color(UI_INK, 0.09), 1.2, true)
		# 关闭按钮
		var cr := Rect2(card.position.x + card.size.x - 48, card.position.y + 18, 30, 30)
		if hover_action == "back":
			Art.rrect(self, cr, Color(UI_INK, 0.07), 10)
		draw_line(cr.get_center() + Vector2(-5, -5), cr.get_center() + Vector2(5, 5), UI_INK_SOFT, 2.2, true)
		draw_line(cr.get_center() + Vector2(5, -5), cr.get_center() + Vector2(-5, 5), UI_INK_SOFT, 2.2, true)

		var x := card.position.x + 40.0
		var y := card.position.y + 112.0
		Art.text(self, FONT, "基本操作", Vector2(x, y), 13, UI_GREEN.darkened(0.2), 0)
		y += 22.0
		var lines1 := [
			["左键点击 / 拖动", "放置当前地块（浮土、小径可按住拖动连铺）"],
			["右键点击", "拆除建筑，返还一半潮贝"],
			["橡皮擦  X", "拆除建筑或浮土；浮土会恢复成海面"],
			["滚轮", "以光标为中心缩放（0.55× – 2.2×）"],
			["拖拽画布", "按住右键拖动 / 中键拖动 / 空格 + 左键拖动"],
			["键盘", "W A S D 或方向键平移 · H 回到起点 · F11 全屏"],
		]
		for item in lines1:
			Art.text(self, FONT, item[0], Vector2(x, y), 12.5, UI_INK, 0)
			Art.text(self, FONT, item[1], Vector2(x + 128.0, y), 12.5, UI_INK_SOFT, 0)
			y += 25.0
		y += 2.0
		draw_line(Vector2(x, y), Vector2(card.end.x - 40.0, y), Color(UI_INK, 0.08), 1.0, true)
		y += 18.0
		Art.text(self, FONT, "无限画布与自动生长", Vector2(x, y), 13, UI_GREEN.darkened(0.2), 0)
		y += 22.0
		var paras := [
			"地图没有边界：向任意方向平移，海与岛都会持续生成。",
			"「远航」会带你前往下一片海域，每一块新岸都能继续叠岛。",
			"「自动生长」会自己填海、修路、盖房、开集市、伸码头、点灯塔。",
			"开启后静置几秒，镜头会温柔地跟随新街区 —— 世界会一直长下去。",
		]
		for line in paras:
			Art.text(self, FONT, line, Vector2(x, y), 12.5, UI_INK_SOFT, 0)
			y += 23.0
		y += 4.0
		draw_line(Vector2(x, y), Vector2(card.end.x - 40.0, y), Color(UI_INK, 0.08), 1.0, true)
		y += 18.0
		Art.text(self, FONT, "快捷键", Vector2(x, y), 12.5, UI_INK, 0)
		Art.text(self, FONT, "1–7 地块 · G 自动生长 · X 橡皮 · H 回到起点 · Esc 菜单", Vector2(x + 56.0, y), 12.5, UI_INK_SOFT, 0)

		var back_rect: Rect2 = buttons[1]["rect"]
		var hov2 := hover_action == "back"
		Art.rrect(self, back_rect, UI_INK.lightened(0.08) if hov2 else UI_INK, 14, Color(1, 1, 1, 0.12), 1)
		Art.text(self, FONT, "返回", Vector2(back_rect.get_center().x, back_rect.get_center().y), 15, UI_CREAM, 1)


# ---------------------------------------------------------------------------
# 图标
# ---------------------------------------------------------------------------

func _draw_shell(center: Vector2, r: float, col: Color) -> void:
	# 扇贝：四片圆润扇瓣 + 铰链 + 纹路
	Art.circle(self, center + Vector2(-r * 0.44, -r * 0.12), r * 0.43, col)
	Art.circle(self, center + Vector2(0.0, -r * 0.40), r * 0.47, col)
	Art.circle(self, center + Vector2(r * 0.44, -r * 0.12), r * 0.43, col)
	Art.circle(self, center + Vector2(0.0, r * 0.12), r * 0.52, col)
	var dark := col.darkened(0.16)
	Art.ellipse(self, center + Vector2(0, r * 0.56), r * 0.33, r * 0.20, dark, 0.0, 10)
	var rib := Color(1, 1, 1, 0.34 * col.a)
	for ang in [-0.72, -0.36, 0.0, 0.36, 0.72]:
		var from := center + Vector2(0, r * 0.46)
		var to := center + Vector2(sin(ang) * r * 0.86, r * 0.46 - cos(ang) * r * 1.12)
		draw_line(from, to, rib, maxf(1.0, r * 0.12), true)


func _draw_person(center: Vector2, r: float, col: Color) -> void:
	Art.ellipse(self, center + Vector2(0, r * 0.44), r * 0.55, r * 0.42, col, 0.0, 14)
	Art.circle(self, center + Vector2(0, -r * 0.30), r * 0.34, col)


func _draw_cycle(center: Vector2, r: float, col: Color) -> void:
	var lw := 2.1
	var a0 := -0.85
	var a1 := 1.85
	draw_arc(center, r, a0, a1, 14, col, lw, true)
	_arrow_head(center, r, a1, col, 1.0)
	var b0 := a1 + 0.36
	var b1 := b0 + (a1 - a0)
	draw_arc(center, r, b0, b1, 14, col, lw, true)
	_arrow_head(center, r, b1, col, 1.0)


func _arrow_head(center: Vector2, r: float, ang: float, col: Color, dir_sign: float) -> void:
	var p := center + Vector2(cos(ang), sin(ang)) * r
	var tangent := Vector2(-sin(ang), cos(ang)) * dir_sign
	var normal := Vector2(cos(ang), sin(ang))
	var tip := p + tangent * 3.6
	var a := p - tangent * 0.6 + normal * 3.1
	var b := p - tangent * 0.6 - normal * 3.1
	Art.poly(self, [tip, a, b], col)


func _draw_sail_icon(center: Vector2, col: Color, sc: float = 1.0) -> void:
	# 一叶小帆
	draw_line(center + Vector2(-3.0, -8.5) * sc, center + Vector2(-3.0, 4.0) * sc, col, 2.0 * sc, true)
	Art.poly(self, [center + Vector2(-1.2, -8.0) * sc, center + Vector2(-1.2, 1.6) * sc, center + Vector2(7.2, 1.6) * sc], col)
	Art.poly(self, [center + Vector2(-4.8, -3.4) * sc, center + Vector2(-4.8, 1.6) * sc, center + Vector2(-9.0, 1.6) * sc], Color(col.r, col.g, col.b, col.a * 0.82))
	Art.poly(self, [center + Vector2(-10.0, 4.2) * sc, center + Vector2(9.0, 4.2) * sc, center + Vector2(5.2, 8.2) * sc, center + Vector2(-6.0, 8.2) * sc], col)


func _draw_lock(center: Vector2, r: float, col: Color) -> void:
	Art.arc(self, center + Vector2(0, -r * 0.10), r * 0.42, PI, TAU, col, maxf(1.4, r * 0.24), 10)
	Art.rrect(self, Rect2(center.x - r * 0.58, center.y - r * 0.05, r * 1.16, r * 0.82), col, int(maxf(2.0, r * 0.25)), Color.TRANSPARENT, 0)


func _draw_check(center: Vector2, r: float, col: Color, width: float = 2.4) -> void:
	var pts := PackedVector2Array([
		center + Vector2(-r * 0.55, 0.02 * r), center + Vector2(-r * 0.12, r * 0.42), center + Vector2(r * 0.62, -r * 0.42),
	])
	draw_polyline(pts, col, width, true)


func _draw_cursor() -> void:
	if not mouse_in_window:
		return
	if not menu_open and ui_reveal < 0.12:
		return
	var p := mouse_pos
	if p.x < -50:
		return
	var pts := [
		Vector2(0, 0), Vector2(0, 18.5), Vector2(4.8, 14.2), Vector2(8.3, 21.8),
		Vector2(11.4, 20.3), Vector2(8.0, 12.9), Vector2(14.0, 12.9),
	]
	var sh := PackedVector2Array()
	var fill := PackedVector2Array()
	for v in pts:
		sh.append(p + v + Vector2(1.2, 1.6))
		fill.append(p + v)
	draw_colored_polygon(sh, Color(0.02, 0.10, 0.12, 0.26))
	draw_colored_polygon(fill, Color("#FFF2CC") if hover_action != "" else UI_PAPER)
	var outline := PackedVector2Array()
	for v in pts:
		outline.append(p + v)
	outline.append(p)
	draw_polyline(outline, UI_INK, 1.8, true)
