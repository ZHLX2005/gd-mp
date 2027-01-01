extends Node2D
## 地表层（缓存版）：用 SubViewport 把可见地形烘焙为一张纹理。
## 镜头在屏幕余量内移动时无需重新烘焙，由 GPU 直接平移纹理；这使软件渲染 / Web 也保持流畅。

const EXTRA_X := 140.0
const EXTRA_Y := 140.0
const TRIGGER_X := 104.0
const TRIGGER_Y := 104.0

var model: WorldModel:
	set(value):
		model = value
		if _painter != null:
			_painter.model = value

var cam_pos: Vector2 = Vector2(32, 32)
var zoom: float = 1.0
var view_size: Vector2 = Vector2(1440, 900)

var _vp: SubViewport
var _painter: Node2D
var _bake_cam: Vector2 = Vector2.INF
var _bake_zoom: float = 0.0
var _bake_vp: Vector2 = Vector2.ZERO
var _bake_px: Vector2i = Vector2i(1660, 1120)


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.name = "TerrainBakeViewport"
	_vp.transparent_bg = false
	_vp.disable_3d = true
	_vp.gui_disable_input = true
	_vp.handle_input_locally = false
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_painter = load("res://scripts/terrain_painter.gd").new()
	_painter.name = "Painter"
	_vp.add_child(_painter)


func _bake() -> void:
	if _vp == null or _painter == null:
		return
	var dz := maxf(zoom, 0.01)
	var px := Vector2i(int(ceil(view_size.x + EXTRA_X * 2.0)), int(ceil(view_size.y + EXTRA_Y * 2.0)))
	_bake_cam = cam_pos
	_bake_zoom = dz
	_bake_vp = view_size
	_bake_px = px
	if _vp.size != px:
		_vp.size = px
	if model != null:
		_painter.configure(model, _bake_cam, _bake_zoom, Vector2(px))
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()


func set_camera(p: Vector2, z: float, vp: Vector2) -> void:
	cam_pos = p
	zoom = z
	view_size = vp
	if _bake_zoom <= 0.0:
		_bake()
		return
	if absf(z - _bake_zoom) > 0.0008 or vp.distance_squared_to(_bake_vp) > 0.05:
		_bake()
		return
	if absf(p.x - _bake_cam.x) * z > TRIGGER_X or absf(p.y - _bake_cam.y) * z > TRIGGER_Y:
		_bake()


func refresh() -> void:
	if _bake_zoom > 0.0 and _vp != null:
		_bake()


func _draw() -> void:
	if _bake_zoom <= 0.0 or model == null or _vp == null:
		var half := view_size * 0.5 / maxf(zoom, 0.01)
		draw_rect(Rect2(cam_pos - half, half * 2.0), Color("#165462"))
		return
	var half_world := Vector2(_bake_px) * 0.5 / _bake_zoom
	draw_texture_rect(_vp.get_texture(), Rect2(_bake_cam - half_world, half_world * 2.0), false)
