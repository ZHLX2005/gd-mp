extends Node2D
## 潮屿叠境 · 主控
## 无限画布、点击叠放、右键拆除、自动生长、目标链、存档与原创音频都在这里衔接。

const SAVE_PATH := "user://tidefold_save.json"
const HOME_POS := Vector2(84.0, 92.0)
const HOME_ZOOM := 1.22
const ZOOM_MIN := 0.55
const ZOOM_MAX := 2.2
const AUTO_INTERVAL := 0.62
const FOLLOW_DELAY := 4.5
const SFX_NAMES := [
	"place_land", "place_house", "place_path", "place_garden", "place_market",
	"place_dock", "place_lighthouse", "erase", "ui_click", "objective", "error",
	"unlock", "voyage", "tax",
]
const PAINT_TOOLS := ["land", "path", "eraser"]

var model: WorldModel
var camera: Camera2D
var terrain_layer: Node2D
var entity_layer: Node2D
var fx_layer: Node2D
var hud: Control
var shader_rect: ColorRect

var cam_pos: Vector2 = HOME_POS
var zoom: float = HOME_ZOOM
var vp_size: Vector2 = Vector2(1440, 900)
var clock: float = 0.0
var selected_tool: String = "house"

# 鼠标 / 拖拽状态
var mouse_pos: Vector2 = Vector2(-200, -200)
var last_mouse_pos: Vector2 = Vector2(-200, -200)
var dragging_paint: bool = false
var last_paint_cell: Vector2i = Vector2i(999999, 999999)
var r_down: bool = false
var r_moved: bool = false
var r_start: Vector2 = Vector2.ZERO
var m_down: bool = false
var lpan_down: bool = false
var last_manual_cam_time: float = -100.0
var cam_tween: Dictionary = {}
var voyage_count: int = 0
var voyage_offsets: Array = [
	Vector2i(26, -8), Vector2i(-20, 22), Vector2i(24, 18), Vector2i(-24, -6), Vector2i(8, -28),
]

# 计时 / 存档
var auto_timer: float = 0.0
var save_dirty: bool = false
var save_timer: float = 0.0
var last_error_text: String = ""
var last_error_time: float = -10.0
var first_click_done: bool = false
var _auto_sfx_pitch: float = 1.0
var _world_anim_accum: float = 0.0
var _dbg_stats: bool = false
var _dbg_time: float = 0.0
var _dbg_frames: int = 0

# 音频
var music_player: AudioStreamPlayer
var sfx_players: Array = []
var sfx_cache: Dictionary = {}
var sfx_next: int = 0


func _ready() -> void:
	DisplayServer.window_set_title("潮屿叠境 Tidefold")
	_setup_audio()
	_build_scene()
	_load_or_new()
	_apply_model_to_views()
	if not OS.has_feature("headless"):
		Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
	# 窗口最小尺寸（Web 无意义，桌面端保证 HUD 不重叠）
	if DisplayServer.get_name() != "headless" and not OS.has_feature("web"):
		get_window().min_size = Vector2i(1024, 640)
	_dbg_stats = "--print-stats" in OS.get_cmdline_user_args()
	# 性能定位开关（正常游玩不会触发）
	var dargs := OS.get_cmdline_user_args()
	if "--perf-hide-hud" in dargs:
		hud.visible = false
	if "--perf-hide-entity" in dargs:
		entity_layer.visible = false
	if "--perf-hide-terrain" in dargs:
		terrain_layer.visible = false
	if "--perf-hide-fx" in dargs:
		fx_layer.visible = false
	if "--perf-hide-overlay" in dargs:
		shader_rect.visible = false
	set_process(true)


# ---------------------------------------------------------------------------
# 初始化
# ---------------------------------------------------------------------------

func _build_scene() -> void:
	camera = Camera2D.new()
	camera.name = "WorldCamera"
	camera.position = cam_pos
	camera.zoom = Vector2(zoom, zoom)
	camera.position_smoothing_enabled = false
	add_child(camera)
	camera.make_current()

	terrain_layer = load("res://scripts/terrain_layer.gd").new()
	terrain_layer.name = "TerrainLayer"
	add_child(terrain_layer)

	entity_layer = load("res://scripts/entity_layer.gd").new()
	entity_layer.name = "EntityLayer"
	add_child(entity_layer)

	fx_layer = load("res://scripts/fx_layer.gd").new()
	fx_layer.name = "FxLayer"
	add_child(fx_layer)

	# 全屏柔和暗角与暖光
	var fx_canvas := CanvasLayer.new()
	fx_canvas.name = "AtmosphereLayer"
	fx_canvas.layer = 3
	add_child(fx_canvas)
	shader_rect = ColorRect.new()
	shader_rect.name = "Vignette"
	shader_rect.color = Color.WHITE
	shader_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/overlay.gdshader")
	shader_rect.material = mat
	fx_canvas.add_child(shader_rect)
	shader_rect.position = Vector2.ZERO
	shader_rect.size = Vector2(1440, 900)

	# HUD
	var hud_canvas := CanvasLayer.new()
	hud_canvas.name = "HudLayer"
	hud_canvas.layer = 10
	add_child(hud_canvas)
	hud = load("res://scripts/hud.gd").new()
	hud.name = "Hud"
	hud_canvas.add_child(hud)
	hud.position = Vector2.ZERO
	hud.size = Vector2(1440, 900)
	hud.action_requested.connect(_on_hud_action)


func _setup_audio() -> void:
	music_player = AudioStreamPlayer.new()
	music_player.name = "Ambience"
	add_child(music_player)
	var music_path := "res://assets/audio/ambience.ogg"
	if ResourceLoader.exists(music_path):
		var ms = load(music_path)
		if ms != null:
			if ms is AudioStreamOggVorbis:
				ms.loop = true
			elif ms is AudioStreamWAV:
				ms.loop_mode = AudioStreamWAV.LOOP_FORWARD
			music_player.stream = ms
			music_player.volume_db = -11.5
			music_player.play()
	for nm in SFX_NAMES:
		var p := "res://assets/audio/%s.wav" % nm
		if ResourceLoader.exists(p):
			sfx_cache[nm] = load(p)
	for i in range(10):
		var sp := AudioStreamPlayer.new()
		sp.name = "Sfx%d" % i
		add_child(sp)
		sfx_players.append(sp)


func _play_sfx(sfx_name: String, db: float = 0.0, pitch: float = 1.0) -> void:
	if not sfx_cache.has(sfx_name) or sfx_players.is_empty():
		return
	var player: AudioStreamPlayer = null
	for i in range(sfx_players.size()):
		var cand: AudioStreamPlayer = sfx_players[(sfx_next + i) % sfx_players.size()]
		if not cand.playing:
			player = cand
			sfx_next = (sfx_next + i + 1) % sfx_players.size()
			break
	if player == null:
		player = sfx_players[sfx_next]
		sfx_next = (sfx_next + 1) % sfx_players.size()
	player.stream = sfx_cache[sfx_name]
	player.volume_db = -4.0 + db
	player.pitch_scale = pitch
	player.play()


func _load_or_new() -> void:
	var args := OS.get_cmdline_user_args()
	var fresh: bool = "--fresh" in args
	var loaded := false
	if not fresh:
		loaded = _load_game()
	if not loaded:
		model = WorldModel.new()
		cam_pos = HOME_POS
		zoom = HOME_ZOOM
		auto_timer = 0.0
		voyage_count = 0


func _load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var m := WorldModel.new(WorldModel.DEFAULT_SEED, false)
	if not m.load_dict(parsed):
		return false
	model = m
	cam_pos = HOME_POS
	zoom = HOME_ZOOM
	var ca = parsed.get("camera", null)
	if typeof(ca) == TYPE_ARRAY and ca.size() >= 2:
		var cx := float(ca[0])
		var cy := float(ca[1])
		if absf(cx) < 100000.0 and absf(cy) < 100000.0:
			cam_pos = Vector2(cx, cy)
	zoom = clampf(float(parsed.get("zoom", HOME_ZOOM)), ZOOM_MIN, ZOOM_MAX)
	return true


func _apply_model_to_views() -> void:
	terrain_layer.model = model
	entity_layer.model = model
	fx_layer.model = model
	hud.model = model

	selected_tool = "house"
	hud.selected_tool = selected_tool
	hud.hint_visible = model.objective_index == 0 and not _any_player_place()
	hud.banners.clear()
	hud.toasts.clear()
	hud.card_flash.clear()
	hud.income_flash = 0.0
	hud.restart_armed = false
	hud.note_activity()
	hud.ui_reveal = 1.0

	entity_layer.births.clear()
	fx_layer.particles.clear()
	fx_layer.rings.clear()
	fx_layer.floaters.clear()
	dragging_paint = false
	r_down = false
	r_moved = false
	m_down = false
	lpan_down = false
	cam_tween = {}
	last_paint_cell = Vector2i(999999, 999999)
	terrain_layer.refresh()


func _any_player_place() -> bool:
	for t in WorldModel.BLOCK_ORDER:
		if int(model.player_place.get(t, 0)) > 0:
			return true
	return false


# ---------------------------------------------------------------------------
# 主循环
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if model == null:
		return
	if _dbg_stats:
		_dbg_time += delta
		_dbg_frames += 1
		if _dbg_time >= 2.0:
			print("STATS fps=%.1f frames=%d auto_steps=%d buildings=%d blocks=%d camera=(%.0f,%.0f) zoom=%.2f" % [
				float(_dbg_frames) / _dbg_time, _dbg_frames, model.auto_step_count, model.buildings.size(),
				model.block_count(), cam_pos.x, cam_pos.y, zoom,
			])
			_dbg_time = 0.0
			_dbg_frames = 0
	var dt := minf(delta, 0.1)
	clock += dt

	var new_vp := get_viewport().get_visible_rect().size
	if new_vp != vp_size:
		vp_size = new_vp
		hud.position = Vector2.ZERO
		hud.size = vp_size
		shader_rect.position = Vector2.ZERO
		shader_rect.size = vp_size

	# 鼠标位置与自定义光标的活跃检测
	var prev_mouse := mouse_pos
	mouse_pos = get_viewport().get_mouse_position()
	hud.mouse_pos = mouse_pos
	var mdelta := mouse_pos - prev_mouse
	if mdelta.length_squared() > 0.35 and not hud.menu_open:
		hud.note_activity()
	last_mouse_pos = prev_mouse

	_update_keyboard_camera(dt)
	_update_drag_pan(mdelta)
	_update_camera_tween(dt)
	_update_auto_follow(dt)

	# 自动生长与潮汐税收（菜单打开时暂停经营计时）
	if not hud.menu_open:
		if model.auto_on:
			auto_timer += dt
			if auto_timer >= AUTO_INTERVAL:
				auto_timer -= AUTO_INTERVAL
				_do_auto_step()
		var before_shells := model.shells
		var got := model.add_tax(dt)
		if got > 0 and model.shells != before_shells:
			hud.pulse_shells(got)
			_play_sfx("tax", -9.0)
			save_dirty = true

	_update_paint_drag()

	# 同步镜头与各层
	camera.position = cam_pos
	camera.zoom = Vector2(zoom, zoom)
	terrain_layer.set_camera(cam_pos, zoom, vp_size)
	entity_layer.set_camera(cam_pos, zoom, vp_size)
	fx_layer.set_camera(cam_pos, zoom, vp_size)
	# 世界动态层（海浪、烟、光束、粒子）按约 30 FPS 更新，镜头/悬停仍保持即时响应
	_world_anim_accum += dt
	if _world_anim_accum >= 0.031:
		entity_layer.advance(_world_anim_accum)
		fx_layer.advance(_world_anim_accum)
		_world_anim_accum = 0.0

	var cam_cell := WorldModel.cell_from_world(cam_pos)
	hud.cam_chunk = Vector2i(int(floor(float(cam_cell.x) / 8.0)), int(floor(float(cam_cell.y) / 8.0)))

	_update_world_hover()
	hud.advance(dt)

	if save_dirty:
		save_timer += dt
		if save_timer > 0.9:
			_save_game()


func _update_keyboard_camera(dt: float) -> void:
	if hud.menu_open:
		return
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1.0
	if dir != Vector2.ZERO:
		dir = dir.normalized()
		cam_pos += dir * (600.0 / zoom) * dt
		cam_tween = {}
		last_manual_cam_time = clock
		hud.note_activity()
		# 平移时也定期写一次镜头位置
		if int(clock * 2.0) != int((clock - dt) * 2.0):
			save_dirty = true


func _update_drag_pan(mdelta: Vector2) -> void:
	if r_down and not r_moved:
		if mouse_pos.distance_to(r_start) > 7.0:
			r_moved = true
	var panning: bool = m_down or lpan_down or (r_down and r_moved)
	if panning and mdelta.length_squared() > 0.0:
		cam_pos -= mdelta / zoom
		cam_tween = {}
		last_manual_cam_time = clock
		save_dirty = true


func _update_camera_tween(dt: float) -> void:
	if cam_tween.is_empty():
		return
	cam_tween["t"] = float(cam_tween["t"]) + dt
	var k: float = clampf(float(cam_tween["t"]) / float(cam_tween["dur"]), 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k)
	cam_pos = (cam_tween["from_pos"] as Vector2).lerp(cam_tween["to_pos"], e)
	zoom = lerpf(float(cam_tween["from_zoom"]), float(cam_tween["to_zoom"]), e)
	if k >= 1.0:
		cam_tween = {}
		last_manual_cam_time = clock
		save_dirty = true


func _update_auto_follow(dt: float) -> void:
	if not model.auto_on or hud.menu_open or not cam_tween.is_empty():
		return
	if r_down or m_down or lpan_down or dragging_paint:
		return
	if clock - last_manual_cam_time < FOLLOW_DELAY:
		return
	var target := WorldModel.cell_visual_center(model.auto_focus, model.world_seed) + Vector2(0.0, 26.0)
	# 玩家远航或自由探索到远处时，不把镜头硬拽回自动生长的街区
	if cam_pos.distance_to(target) > 64.0 * 8.5:
		return
	var k := 1.0 - exp(-dt * 1.25)
	cam_pos = cam_pos.lerp(target, k)


func _update_paint_drag() -> void:
	if not dragging_paint:
		return
	if hud.menu_open or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or not (selected_tool in PAINT_TOOLS):
		dragging_paint = false
		return
	if hud.is_over_ui(mouse_pos):
		return
	var cell := WorldModel.cell_from_world(_screen_to_world(mouse_pos))
	if cell == last_paint_cell:
		return
	last_paint_cell = cell
	if selected_tool == "eraser":
		_erase_at(cell, true)
	else:
		_try_player_place(cell, true)


func _update_world_hover() -> void:
	if hud.menu_open or not hud.mouse_in_window or m_down or lpan_down or (r_down and r_moved) or hud.ui_reveal < 0.28:
		fx_layer.set_hover(Vector2i.ZERO, false, false, "")
		return
	if hud.is_over_ui(mouse_pos):
		fx_layer.set_hover(Vector2i.ZERO, false, false, "")
		return
	var cell := WorldModel.cell_from_world(_screen_to_world(mouse_pos))
	if selected_tool == "eraser":
		var has_target: bool = model.buildings.has(cell) or model.fills.has(cell)
		fx_layer.set_hover(cell, true, has_target, "eraser")
	else:
		var ok: bool = model.validate_place(selected_tool, cell) == "" and model.can_afford(selected_tool)
		fx_layer.set_hover(cell, true, ok, selected_tool)


# ---------------------------------------------------------------------------
# 输入
# ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if not ke.pressed or ke.echo:
			return
		hud.note_activity()
		var key := ke.keycode
		if key == KEY_F11:
			_toggle_fullscreen()
			return
		if key == KEY_ESCAPE:
			if hud.menu_open:
				if hud.menu_page == "help":
					hud.menu_page = "main"
				else:
					hud.close_menu()
			else:
				hud.open_menu("main")
			_play_sfx("ui_click", -8.0)
			return
		if hud.menu_open:
			return
		if key >= KEY_1 and key <= KEY_7:
			var idx := int(key - KEY_1)
			if idx < WorldModel.BLOCK_ORDER.size():
				_select_tool(str(WorldModel.BLOCK_ORDER[idx]))
				_play_sfx("ui_click", -10.0)
			return
		if key == KEY_X:
			_select_tool("eraser")
			_play_sfx("ui_click", -10.0)
			return
		if key == KEY_G:
			_toggle_auto()
			return
		if key == KEY_H:
			_go_home()
			return
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		hud.note_activity()
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_on_left_press(mouse_pos)
			else:
				dragging_paint = false
				lpan_down = false
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_on_right_press(mouse_pos)
			else:
				_on_right_release(mouse_pos)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			if mb.pressed:
				if not hud.menu_open and not hud.is_over_ui(mouse_pos):
					m_down = true
			else:
				m_down = false
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if not hud.menu_open and not hud.is_over_ui(mouse_pos):
				_zoom_at(mouse_pos, 1.11)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if not hud.menu_open and not hud.is_over_ui(mouse_pos):
				_zoom_at(mouse_pos, 1.0 / 1.11)


func _on_left_press(p: Vector2) -> void:
	if not first_click_done:
		first_click_done = true
		if music_player != null and not music_player.playing and music_player.stream != null:
			music_player.play()
	if hud.handle_click(p):
		_play_sfx("ui_click", -10.0)
		return
	if hud.is_over_ui(p) or hud.menu_open:
		return
	if Input.is_key_pressed(KEY_SPACE):
		lpan_down = true
		return
	var cell := WorldModel.cell_from_world(_screen_to_world(p))
	if selected_tool == "eraser":
		if _erase_at(cell, false):
			dragging_paint = true
			last_paint_cell = cell
	else:
		if _try_player_place(cell, false):
			if selected_tool in ["land", "path"]:
				dragging_paint = true
				last_paint_cell = cell


func _on_right_press(p: Vector2) -> void:
	if hud.menu_open or hud.is_over_ui(p):
		return
	r_down = true
	r_moved = false
	r_start = p


func _on_right_release(p: Vector2) -> void:
	if not r_down:
		return
	var was_click := not r_moved
	r_down = false
	r_moved = false
	if was_click and not hud.menu_open and not hud.is_over_ui(p):
		var cell := WorldModel.cell_from_world(_screen_to_world(p))
		_erase_at(cell, true)


func _zoom_at(p: Vector2, factor: float) -> void:
	var before := _screen_to_world(p)
	var nz := clampf(zoom * factor, ZOOM_MIN, ZOOM_MAX)
	if absf(nz - zoom) < 0.0001:
		return
	zoom = nz
	cam_pos = before - (p - vp_size * 0.5) / zoom
	cam_tween = {}
	last_manual_cam_time = clock
	save_dirty = true
	hud.note_activity()


func _toggle_fullscreen() -> void:
	if OS.has_feature("web"):
		return
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_ENTER:
		if hud != null:
			hud.mouse_in_window = true
		if not OS.has_feature("headless"):
			Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
	elif what == NOTIFICATION_WM_MOUSE_EXIT:
		if hud != null:
			hud.mouse_in_window = false
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		r_down = false
		r_moved = false
		m_down = false
		lpan_down = false
		dragging_paint = false
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if not OS.has_feature("headless"):
			Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_game()
		get_tree().quit()


# ---------------------------------------------------------------------------
# 建造与拆除
# ---------------------------------------------------------------------------

func _screen_to_world(p: Vector2) -> Vector2:
	return cam_pos + (p - vp_size * 0.5) / zoom


func _try_player_place(cell: Vector2i, dragging: bool) -> bool:
	if hud.menu_open:
		return false
	var type := selected_tool
	var reason := model.validate_place(type, cell)
	if reason != "":
		if not dragging:
			_fail(reason)
		return false
	if not model.can_afford(type):
		if not dragging:
			if type == "house":
				_fail("潮贝不足，稍等一次潮汐税收吧")
			else:
				_fail("潮贝不足，再攒一攒潮贝吧")
		return false
	if not model.place(type, cell, "player"):
		return false
	_after_placed(cell, type, "player")
	return true


func _erase_at(cell: Vector2i, quiet_empty: bool = true) -> bool:
	if hud.menu_open:
		return false
	var res := model.remove_at(cell, true)
	if res.is_empty():
		if not quiet_empty:
			_fail("这里没有可拆除的板块")
		return false
	entity_layer.clear_birth(cell)
	fx_layer.spawn_remove_fx(cell, str(res.get("removed", "")))
	var refund := int(res.get("refund", 0))
	if refund > 0:
		fx_layer.spawn_floater(cell, "+%d 潮贝" % refund, Color("#FCE3A0"), 16)
	_play_sfx("erase", -3.0)
	terrain_layer.refresh()
	hud.queue_redraw()
	save_dirty = true
	return true


func _after_placed(cell: Vector2i, type: String, source: String) -> void:
	if source == "player":
		hud.hint_visible = false
		hud.queue_redraw()
	else:
		_auto_sfx_pitch = 0.97 + fmod(float(model.auto_step_count) * 0.137, 0.09)
	if type not in ["land", "path"]:
		entity_layer.register_birth(cell)
	fx_layer.spawn_place_fx(cell, type)
	var pop_add := int(WorldModel.BLOCKS[type]["pop"])
	if pop_add > 0:
		if source == "auto":
			fx_layer.spawn_floater(cell, "+%d" % pop_add, Color("#DDF2DC"), 14)
		else:
			fx_layer.spawn_floater(cell, "+%d 居民" % pop_add, Color("#FFF3D2"), 16)
	var sfx := "place_" + type
	if source == "auto":
		_play_sfx(sfx, -8.0, _auto_sfx_pitch)
	else:
		_play_sfx(sfx, -1.0, 1.0)
	# 只有真正改变地表（浮土、小径、玩家亲手放置/拆除）才需要重新烘焙地形纹理；
	# 自动生长的房屋只绘制在动态实体层，不会触发高开销的地表重绘。
	if source == "player" or type in ["land", "path"]:
		terrain_layer.refresh()
	hud.queue_redraw()
	_process_objectives()
	save_dirty = true


func _select_tool(type: String) -> void:
	if type == "eraser":
		selected_tool = type
		hud.selected_tool = type
		hud.queue_redraw()
		dragging_paint = false
		return
	if not model.unlocked.get(type, false):
		_fail(model.unlock_hint(type))
		return
	selected_tool = type
	hud.selected_tool = type
	hud.queue_redraw()
	dragging_paint = false


func _fail(text: String) -> void:
	if text == last_error_text and clock - last_error_time < 0.55:
		return
	last_error_text = text
	last_error_time = clock
	hud.toast(text, "error")
	_play_sfx("error", -6.0)


func _process_objectives() -> void:
	var done := model.check_objectives()
	if done.is_empty():
		return
	for item in done:
		hud.show_banner({
			"title": item["title"], "desc": item["desc"], "reward": item["reward"],
			"unlock": item["unlock"], "dur": 3.6,
		})
		hud.pulse_objective()
		if str(item["unlock"]) != "":
			hud.flash_card(str(item["unlock"]))
		_play_sfx("objective", -1.0)
		if str(item["unlock"]) != "":
			_play_sfx("unlock", -8.0)
		save_dirty = true


func _do_auto_step() -> void:
	var res: Dictionary = model.auto_step()
	if not bool(res.get("ok", false)):
		model.auto_on = false
		hud.toast("这一带已经叠满了，点「远航」去新的海域吧", "info")
		save_dirty = true
		return
	_after_placed(res["cell"], str(res["type"]), "auto")


# ---------------------------------------------------------------------------
# 自动生长开关 / 远航 / 回起点
# ---------------------------------------------------------------------------

func _toggle_auto() -> void:
	model.auto_on = not model.auto_on
	auto_timer = 0.0
	dragging_paint = false
	if model.auto_on:
		hud.toast("自动生长已开启 · 静置时镜头会跟随新街区", "good")
		_play_sfx("unlock", -9.0)
	else:
		hud.toast("自动生长已暂停", "info")
		_play_sfx("ui_click", -6.0)
	_process_objectives()
	save_dirty = true


func _start_cam_tween(to_pos: Vector2, to_zoom: float, dur: float) -> void:
	cam_tween = {
		"from_pos": cam_pos, "to_pos": to_pos, "from_zoom": zoom, "to_zoom": to_zoom,
		"t": 0.0, "dur": dur,
	}
	last_manual_cam_time = clock
	dragging_paint = false


func _go_home() -> void:
	if not cam_tween.is_empty():
		return
	_start_cam_tween(HOME_POS, HOME_ZOOM, 0.8)
	_play_sfx("voyage", -10.0, 1.22)
	hud.toast("回到起始海岸", "info")


func _voyage() -> void:
	if not cam_tween.is_empty():
		return
	var cur_cell := WorldModel.cell_from_world(cam_pos)
	var step: Vector2i = voyage_offsets[voyage_count % voyage_offsets.size()]
	voyage_count += 1
	var target := cur_cell + step
	var land := model.find_land_near(target, 26)
	var to_pos := WorldModel.cell_center(land) + Vector2(0.0, 26.0)
	if hud.menu_open:
		hud.close_menu()
	_start_cam_tween(to_pos, HOME_ZOOM, 1.75)
	_play_sfx("voyage", -2.0)
	hud.toast("远航 · 抵达新海域，这里同样可以叠岛", "good")
	hud.hint_visible = false
	save_dirty = true


func _restart_game() -> void:
	model = WorldModel.new()
	cam_pos = HOME_POS
	zoom = HOME_ZOOM
	voyage_count = 0
	auto_timer = 0.0
	last_manual_cam_time = -100.0
	last_error_text = ""
	last_error_time = -10.0
	_apply_model_to_views()
	hud.close_menu()
	hud.toast("新的画布已经铺开", "good")
	cam_tween = {}
	terrain_layer.refresh()
	_save_game()


# ---------------------------------------------------------------------------
# HUD 动作
# ---------------------------------------------------------------------------

func _on_hud_action(action: String, data: Variant) -> void:
	hud.note_activity()
	match action:
		"tool":
			_select_tool(str(data))
		"auto":
			_toggle_auto()
		"voyage":
			_voyage()
		"menu":
			if not hud.menu_open:
				hud.open_menu("main")
		"resume":
			hud.close_menu()
		"help":
			hud.menu_page = "help"
			hud.restart_armed = false
			hud.queue_redraw()
		"back":
			if hud.menu_page == "help":
				hud.menu_page = "main"
			else:
				hud.close_menu()
			hud.restart_armed = false
			hud.queue_redraw()
		"restart":
			if not hud.restart_armed:
				hud.restart_armed = true
				hud.restart_timer = 3.2
				hud.queue_redraw()
			else:
				_restart_game()
		"quit":
			_save_game()
			get_tree().quit()


# ---------------------------------------------------------------------------
# 存档
# ---------------------------------------------------------------------------

func _save_game() -> void:
	if model == null:
		return
	var d := model.to_dict(cam_pos, zoom)
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(d))
		f.close()
		save_dirty = false
		save_timer = 0.0
