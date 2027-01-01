class_name Art
extends RefCounted
## 潮屿叠境 · 程序化美术库
## 所有地形之外的建筑、植物、图标都由这里的矢量笔触在引擎内实时绘制，不依赖外部贴图。

const C := {
	"ink": Color("#163F46"),
	"ink_soft": Color("#46686A"),
	"cream": Color("#F8F1DF"),
	"paper": Color("#FFF9EA"),
	"ocean_deep": Color("#165462"),
	"ocean_mid": Color("#206B75"),
	"ocean_shallow": Color("#3C9696"),
	"ocean_pale": Color("#62B5AD"),
	"foam": Color("#F4F2DB"),
	"sand": Color("#EBD59E"),
	"sand_dark": Color("#CFB17A"),
	"grass": Color("#8CB86B"),
	"grass_light": Color("#A4CB7E"),
	"grass_dark": Color("#6C9D5E"),
	"forest": Color("#4F865C"),
	"forest_dark": Color("#3C6F52"),
	"stone": Color("#A6AD98"),
	"roof": Color("#D66E52"),
	"roof_light": Color("#E78A6A"),
	"roof_dark": Color("#B1513B"),
	"wall": Color("#F4E8CF"),
	"wall_shade": Color("#DFCEAD"),
	"wood": Color("#A9704C"),
	"wood_light": Color("#C88E62"),
	"wood_dark": Color("#724733"),
	"gold": Color("#F2C35B"),
	"gold_light": Color("#F8DC8C"),
	"coral": Color("#DD6F58"),
	"pink": Color("#F0A5A0"),
	"teal": Color("#3B9693"),
	"navy": Color("#1F4856"),
	"red": Color("#D9584B"),
	"white": Color("#FFF9EE"),
}

const ROOFS := [
	{"main": Color("#D66E52"), "light": Color("#E88B6B"), "dark": Color("#B1513B"), "edge": Color("#8E4132")},
	{"main": Color("#4F8492"), "light": Color("#6CA2AE"), "dark": Color("#3A6472"), "edge": Color("#2D4E5A")},
	{"main": Color("#E0A555"), "light": Color("#F1BD70"), "dark": Color("#BF8640"), "edge": Color("#98672F")},
	{"main": Color("#C9797C"), "light": Color("#E29697"), "dark": Color("#A65A60"), "edge": Color("#84464C")},
]


# ---------------------------------------------------------------------------
# 基础笔触
# ---------------------------------------------------------------------------

static func ac(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)


static func poly(ci: CanvasItem, pts: Array, color: Color) -> void:
	if pts.size() < 3:
		return
	ci.draw_colored_polygon(PackedVector2Array(pts), color)


static func pline(ci: CanvasItem, pts: Array, color: Color, width: float = 2.0, closed: bool = false) -> void:
	if pts.size() < 2:
		return
	var arr := PackedVector2Array(pts)
	if closed:
		arr.append(arr[0])
	ci.draw_polyline(arr, color, width, true)


static func ellipse(ci: CanvasItem, center: Vector2, rx: float, ry: float, color: Color, rot: float = 0.0, segments: int = 24) -> void:
	var pts := PackedVector2Array()
	for i in range(segments):
		var ang := TAU * float(i) / float(segments)
		var p := Vector2(cos(ang) * rx, sin(ang) * ry).rotated(rot) + center
		pts.append(p)
	ci.draw_colored_polygon(pts, color)


static func circle(ci: CanvasItem, center: Vector2, r: float, color: Color) -> void:
	ci.draw_circle(center, r, color)


static func arc(ci: CanvasItem, center: Vector2, r: float, a0: float, a1: float, color: Color, width: float = 2.0, points: int = 16) -> void:
	ci.draw_arc(center, r, a0, a1, points, color, width, true)


static func shadow(ci: CanvasItem, center: Vector2, rx: float, ry: float, a: float = 0.22, rot: float = 0.0) -> void:
	ellipse(ci, center, rx, ry, Color(0.04, 0.18, 0.22, a), rot, 20)


static func rrect(ci: CanvasItem, rect: Rect2, color: Color, radius: int = 10, border_color: Color = Color.TRANSPARENT, border_width: int = 0, shadow_color: Color = Color.TRANSPARENT, shadow_size: int = 0, shadow_offset: Vector2 = Vector2.ZERO) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	if border_width > 0:
		sb.border_color = border_color
		sb.set_border_width_all(border_width)
	if shadow_size > 0:
		sb.shadow_color = shadow_color
		sb.shadow_size = shadow_size
		sb.shadow_offset = shadow_offset
	ci.draw_style_box(sb, rect)
	return sb


static func rot_pts(pts: Array, ang: float, origin: Vector2) -> Array:
	var out := []
	var c := cos(ang)
	var s := sin(ang)
	for p in pts:
		var v: Vector2 = p - origin
		out.append(Vector2(v.x * c - v.y * s, v.x * s + v.y * c) + origin)
	return out


static func text_w(font: Font, txt: String, size: int) -> float:
	return font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## 在 center 处垂直居中绘制文字；align: 0 左对齐(center.x 为左边界), 1 居中, 2 右对齐(center.x 为右边界)
static func text(ci: CanvasItem, font: Font, txt: String, anchor: Vector2, size: int, color: Color, align: int = 0, outline: int = 0, outline_color: Color = Color.TRANSPARENT) -> float:
	var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := anchor.x
	if align == 1:
		x = anchor.x - w * 0.5
	elif align == 2:
		x = anchor.x - w
	var baseline := anchor.y + font.get_ascent(size) * 0.5 - font.get_descent(size) * 0.5
	# 中文字形的视觉中线略低于 ascent/descent 中点，稍作补偿
	baseline = anchor.y + float(size) * 0.34
	if outline > 0:
		ci.draw_string_outline(font, Vector2(x, baseline), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, outline_color)
	ci.draw_string(font, Vector2(x, baseline), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	return w


# ---------------------------------------------------------------------------
# 自然植物
# ---------------------------------------------------------------------------

## 阔叶树，俯视圆润树冠。variant: 0 青绿 1 橄榄 2 樱粉 3 金桂
static func draw_tree_deciduous(ci: CanvasItem, variant: int = 0, sway: float = 0.0, alpha: float = 1.0) -> void:
	var palettes := [
		[Color("#4C8358"), Color("#6C9F62"), Color("#99C479"), Color("#C0DA97")],
		[Color("#5C874F"), Color("#7FA65B"), Color("#A5C574"), Color("#C8DE95")],
		[Color("#D98490"), Color("#EEA2AB"), Color("#F7BDC0"), Color("#FBD8D4")],
		[Color("#C68F3E"), Color("#E0AC52"), Color("#F0C56C"), Color("#F8DC95")],
	]
	var p: Array = palettes[variant % palettes.size()]
	var sw := sway * 1.6
	shadow(ci, Vector2(6, 10), 17, 8.5, 0.22 * alpha)
	ellipse(ci, Vector2(0, 8), 4.5, 4.5, ac(C["wood_dark"], alpha))
	circle(ci, Vector2(-1 + sw, 1), 16.0, ac(p[0], alpha))
	circle(ci, Vector2(-9 + sw, 3), 10.5, ac(p[0], alpha))
	circle(ci, Vector2(8 + sw, 3), 11.5, ac(p[0], alpha))
	circle(ci, Vector2(-2 + sw * 1.3, -6), 12.0, ac(p[1], alpha))
	circle(ci, Vector2(-8 + sw * 1.3, -2), 8.2, ac(p[1], alpha))
	circle(ci, Vector2(5 + sw * 1.3, -4), 8.8, ac(p[1], alpha))
	circle(ci, Vector2(-3 + sw * 1.5, -8), 7.2, ac(p[2], alpha))
	circle(ci, Vector2(-8 + sw * 1.5, -5), 4.0, ac(p[2], alpha))
	circle(ci, Vector2(3 + sw * 1.5, -9), 3.6, ac(p[3], alpha))
	circle(ci, Vector2(-5 + sw * 1.5, -11), 2.2, ac(p[3], alpha))
	# 叶片小笔触
	for i in range(3):
		var ang := 0.4 + i * 1.1
		var base := Vector2(sw * 1.2, -2) + Vector2(cos(ang), sin(ang)) * 9.0
		arc(ci, base, 2.6, ang - 1.2, ang + 1.2, ac(p[3], 0.55 * alpha), 1.5, 6)
	if variant == 2:
		for i in range(5):
			var a := i * 1.37
			var fp := Vector2(cos(a) * 10.0, -2.0 + sin(a) * 8.0)
			circle(ci, fp, 1.5, ac(Color("#FFF0E8"), 0.9 * alpha))


static func _star_points(center: Vector2, outer: float, inner: float, points: int, rot: float) -> Array:
	var out := []
	for i in range(points * 2):
		var r := outer if i % 2 == 0 else inner
		var ang := rot + PI * float(i) / float(points)
		out.append(center + Vector2(cos(ang), sin(ang)) * r)
	return out


## 俯视松树：层叠星形针叶
static func draw_tree_pine(ci: CanvasItem, variant: int = 0, sway: float = 0.0, alpha: float = 1.0, scale_f: float = 1.0) -> void:
	var palettes := [
		[Color("#2E6652"), Color("#3F7F5A"), Color("#5A996B"), Color("#82B584")],
		[Color("#2B5F5B"), Color("#3B7870"), Color("#559387"), Color("#7FB5A3")],
	]
	var p: Array = palettes[variant % palettes.size()]
	var sw := sway * 1.4
	shadow(ci, Vector2(5, 9), 14 * scale_f, 7 * scale_f, 0.20 * alpha)
	ellipse(ci, Vector2(0, 8), 3.0, 3.2, ac(C["wood_dark"], alpha))
	poly(ci, _star_points(Vector2(sw, -1), 16.0 * scale_f, 9.0 * scale_f, 7, 0.12), ac(p[0], alpha))
	poly(ci, _star_points(Vector2(sw * 1.3, -2), 11.8 * scale_f, 6.8 * scale_f, 7, 0.55), ac(p[1], alpha))
	poly(ci, _star_points(Vector2(sw * 1.6, -3), 8.0 * scale_f, 4.7 * scale_f, 7, 0.98), ac(p[2], alpha))
	poly(ci, _star_points(Vector2(sw * 1.8, -4), 4.4 * scale_f, 2.5 * scale_f, 6, 1.35), ac(p[3], alpha))


static func draw_bush(ci: CanvasItem, variant: int = 0, alpha: float = 1.0) -> void:
	var g1 := Color("#5C9160") if variant % 2 == 0 else Color("#6F9C5C")
	var g2 := Color("#8FBD78") if variant % 2 == 0 else Color("#9EC274")
	shadow(ci, Vector2(2, 5), 10, 4.5, 0.18 * alpha)
	circle(ci, Vector2(-4, 0), 6.0, ac(g1, alpha))
	circle(ci, Vector2(4, 1), 5.6, ac(g1, alpha))
	circle(ci, Vector2(0, -3), 5.0, ac(g2, alpha))
	circle(ci, Vector2(-3, -5), 1.6, ac(Color("#D9E8AA"), 0.8 * alpha))


# ---------------------------------------------------------------------------
# 可放置地块
# ---------------------------------------------------------------------------

## 民居：近乎正俯视的坡屋顶，下缘露出一线米白墙面。
static func draw_house(ci: CanvasItem, variant: int = 0, alpha: float = 1.0, time: float = 0.0, smoke_seed: int = 0, smoke: bool = true) -> void:
	var r: Dictionary = ROOFS[variant % ROOFS.size()]
	shadow(ci, Vector2(5.5, 12), 26.5, 13.0, 0.22 * alpha)
	# 墙基
	poly(ci, [Vector2(-21, -5), Vector2(21, -5), Vector2(21, 16), Vector2(18, 20), Vector2(-18, 20), Vector2(-21, 16)], ac(C["wall"], alpha))
	poly(ci, [Vector2(-21, 7), Vector2(21, 7), Vector2(21, 16), Vector2(18, 20), Vector2(-18, 20), Vector2(-21, 16)], ac(C["wall_shade"], alpha))
	# 门与小窗
	rrect(ci, Rect2(-4.5, 8, 9, 11.5), ac(C["wood"], alpha), 2)
	ci.draw_rect(Rect2(-4.5, 8.5, 9, 1.2), ac(C["wood_dark"], 0.5 * alpha))
	circle(ci, Vector2(2.2, 15), 1.0, ac(C["gold"], alpha))
	for wx in [-15.0, 10.0]:
		ci.draw_rect(Rect2(wx, 10.5, 6.5, 5.6), ac(C["white"], alpha))
		ci.draw_rect(Rect2(wx + 1.0, 11.5, 4.5, 3.6), ac(C["navy"], alpha))
		ci.draw_rect(Rect2(wx + 2.2, 11.5, 0.9, 3.6), ac(C["white"], 0.55 * alpha))
		ci.draw_rect(Rect2(wx, 15.6, 6.5, 1.1), ac(C["wall_shade"], alpha))
	# 屋檐底板
	poly(ci, [Vector2(-27, 4), Vector2(-25.5, -17), Vector2(25.5, -17), Vector2(27, 4), Vector2(21, 11), Vector2(-21, 11)], ac(r["edge"], alpha))
	# 上坡面
	poly(ci, [Vector2(-25, -18.5), Vector2(25, -18.5), Vector2(21, -6.5), Vector2(-21, -6.5)], ac(r["light"], alpha))
	# 下坡面
	poly(ci, [Vector2(-21, -6.5), Vector2(21, -6.5), Vector2(25.5, 5.5), Vector2(21, 9.5), Vector2(-21, 9.5), Vector2(-25.5, 5.5)], ac(r["main"], alpha))
	# 瓦片横纹
	for i in range(3):
		var yy := -15.0 + i * 3.0
		pline(ci, [Vector2(-23.5 + i, yy), Vector2(23.5 - i, yy)], ac(r["dark"], 0.24 * alpha), 1.1)
	for i in range(2):
		var y2 := -2.0 + i * 4.0
		pline(ci, [Vector2(-22.5 - i * 0.8, y2), Vector2(22.5 + i * 0.8, y2)], ac(r["dark"], 0.22 * alpha), 1.1)
	# 屋脊
	pline(ci, [Vector2(-23, -6.5), Vector2(23, -6.5)], ac(r["light"].lightened(0.18), alpha), 3.0)
	pline(ci, [Vector2(-22, -5.0), Vector2(22, -5.0)], ac(r["edge"], 0.5 * alpha), 1.0)
	# 老虎窗
	poly(ci, [Vector2(-14, -13.5), Vector2(-6, -17.5), Vector2(2, -13.5), Vector2(-6, -9.5)], ac(C["wall"], alpha))
	ci.draw_rect(Rect2(-9.4, -14.2, 6.8, 4.0), ac(C["navy"], alpha))
	ci.draw_rect(Rect2(-8.4, -14.2, 1.2, 4.0), ac(C["white"], 0.55 * alpha))
	circle(ci, Vector2(-6, -12.2), 1.2, ac(C["gold_light"], alpha))
	# 烟囱
	ci.draw_rect(Rect2(10.5, -20.5, 7.0, 11.0), ac(C["wall_shade"], alpha))
	ci.draw_rect(Rect2(12.5, -20.5, 3.0, 11.0), ac(C["wall"], 0.7 * alpha))
	rrect(ci, Rect2(9.0, -23.0, 10.0, 4.4), ac(C["wood_dark"], alpha), 1.5)
	# 门廊花丛
	circle(ci, Vector2(17.5, 17.0), 3.6, ac(Color("#66985F"), alpha))
	circle(ci, Vector2(20.3, 18.2), 2.8, ac(Color("#84B070"), alpha))
	circle(ci, Vector2(16.2, 16.0), 1.2, ac(Color("#F7D279"), alpha))
	circle(ci, Vector2(20.0, 17.0), 1.0, ac(Color("#F5B3AE"), alpha))
	# 烟
	if smoke and time > 0.0:
		for i in range(3):
			var p := fmod(time * 0.26 + smoke_seed * 0.173 + float(i) * 0.34, 1.0)
			var sp := Vector2(13.0 + p * 10.0 + sin(p * 5.0 + smoke_seed) * 2.0, -25.0 - p * 34.0)
			var rad := 2.6 + p * 5.5
			circle(ci, sp, rad, Color(0.98, 0.95, 0.88, (1.0 - p) * 0.24 * alpha))


## 小径：暖砂土上散落着被潮水磨圆的石板，成排时会自然连成一条街
static func draw_path(ci: CanvasItem, variant: int = 0, alpha: float = 1.0) -> void:
	# 砂土底层让相邻小径在视觉上连成一条路
	ellipse(ci, Vector2(0, 2.0), 27.0, 22.5, ac(Color("#CDB17D"), 0.38 * alpha), 0.0, 22)
	ellipse(ci, Vector2(-1.0, 1.0), 22.5, 18.0, ac(Color("#E2CB9B"), 0.52 * alpha), -0.15, 20)
	var stones := [
		[-13.0, -8.5, 6.4], [-1.5, -11.0, 5.8], [11.0, -8.0, 6.2],
		[-9.0, 2.5, 6.8], [4.0, 2.0, 7.0], [15.5, 3.5, 5.4],
		[-15.5, 12.0, 5.2], [-3.0, 13.0, 6.4], [9.5, 13.0, 5.4],
	]
	var cols := [Color("#EBD9B3"), Color("#DFC89B"), Color("#F0DFBD"), Color("#D8C192")]
	for i in range(stones.size()):
		var st: Array = stones[i]
		var dx: float = st[0]
		var dy: float = st[1]
		var rr: float = st[2]
		var rot := -0.25 + 0.16 * sin(float(i * 2 + variant) * 1.7)
		ellipse(ci, Vector2(dx + 0.9, dy + 1.9), rr, rr * 0.72, Color(0.20, 0.16, 0.09, 0.20 * alpha), rot)
		ellipse(ci, Vector2(dx, dy), rr, rr * 0.74, ac(cols[(i + variant) % cols.size()], alpha), rot)
		ellipse(ci, Vector2(dx - rr * 0.18, dy - rr * 0.18), rr * 0.52, rr * 0.28, ac(Color("#FCF3DD"), 0.42 * alpha), rot)
		circle(ci, Vector2(dx + rr * 0.34, dy + rr * 0.20), 0.75, ac(C["sand_dark"], 0.38 * alpha))
	# 石缝苔藓
	for gp in [Vector2(7.0, -2.0), Vector2(-6.0, 8.5), Vector2(18.0, 10.5), Vector2(-12.0, -2.0)]:
		circle(ci, gp, 2.1, ac(Color("#79A663"), 0.85 * alpha))
		circle(ci, gp + Vector2(-1.0, -1.1), 1.3, ac(Color("#A4CA7E"), 0.9 * alpha))


## 花园：饱满的花坛、一株盛放的小树、鸟浴盆与一圈花
static func draw_garden(ci: CanvasItem, variant: int = 0, alpha: float = 1.0, time: float = 0.0) -> void:
	shadow(ci, Vector2(4, 11), 27.5, 15.0, 0.17 * alpha)
	# 花坛土台
	ellipse(ci, Vector2(0, 4.0), 28.0, 24.5, ac(Color("#588B61"), alpha), 0.0, 26)
	ellipse(ci, Vector2(0, 2.5), 25.5, 21.8, ac(Color("#7EAE6D"), alpha), 0.0, 24)
	ellipse(ci, Vector2(-3.5, -1.0), 18.5, 14.5, ac(Color("#99C37F"), 0.85 * alpha), -0.25, 20)
	# 踏石入口
	ellipse(ci, Vector2(21.0, 8.0), 4.2, 3.0, ac(Color("#EFE0BC"), alpha), 0.2, 12)
	ellipse(ci, Vector2(18.2, 14.0), 3.6, 2.6, ac(Color("#E9D6AE"), alpha), 0.3, 12)
	ellipse(ci, Vector2(21.8, 19.0), 3.0, 2.2, ac(Color("#E2CEA2"), alpha), 0.4, 12)

	# 花树（花冠向上生长，落下花瓣）
	var sw := 0.0
	if time > 0.0:
		sw = sin(time * 1.1 + float(variant)) * 0.9
	var bx := -3.0 + sw * 1.6
	shadow(ci, Vector2(-1.5, 8.0), 17.5, 7.5, 0.24 * alpha)
	ellipse(ci, Vector2(-4.0, 3.0), 5.0, 4.2, ac(C["wood_dark"], alpha))
	ellipse(ci, Vector2(-4.8, 1.6), 3.4, 2.4, ac(C["wood_light"], alpha), -0.4)
	var p: Array
	if variant % 2 == 0:
		p = [Color("#D77F8E"), Color("#EC9DA8"), Color("#F8BDC2"), Color("#FCDDD8")]
	else:
		p = [Color("#B8833A"), Color("#D9A64C"), Color("#EEC671"), Color("#F7DE9B")]
	# 深色树冠底
	circle(ci, Vector2(bx - 7.0, -4.0), 11.5, ac(p[0], alpha))
	circle(ci, Vector2(bx + 5.5, -6.0), 12.5, ac(p[0], alpha))
	circle(ci, Vector2(bx + 8.0, 1.0), 10.0, ac(p[0], alpha))
	circle(ci, Vector2(bx - 2.0, -11.0), 12.0, ac(p[0], alpha))
	# 中层
	circle(ci, Vector2(bx - 6.0, -5.5), 9.5, ac(p[1], alpha))
	circle(ci, Vector2(bx + 4.2, -7.5), 10.5, ac(p[1], alpha))
	circle(ci, Vector2(bx + 5.5, -0.5), 8.0, ac(p[1], alpha))
	circle(ci, Vector2(bx - 1.0, -12.5), 9.6, ac(p[1], alpha))
	# 顶部受光
	circle(ci, Vector2(bx - 1.0, -9.0), 6.2, ac(p[2], alpha))
	circle(ci, Vector2(bx + 5.5, -8.0), 4.6, ac(p[2], alpha))
	circle(ci, Vector2(bx - 5.5, -3.0), 4.2, ac(p[2], alpha))
	circle(ci, Vector2(bx - 2.0, -14.5), 3.2, ac(p[3], alpha))
	circle(ci, Vector2(bx + 6.8, -11.0), 2.2, ac(p[3], alpha))
	# 树冠上的小亮点
	for i in range(5):
		var a := i * 1.26 + 0.4
		var fp := Vector2(bx + cos(a) * 10.5, -5.2 + sin(a) * 8.0)
		circle(ci, fp, 1.5, ac(p[3] if i % 2 == 0 else Color("#FFF2E4"), 0.92 * alpha))

	# 鸟浴盆
	circle(ci, Vector2(11.5, 10.8), 6.8, ac(Color("#C7B593"), alpha))
	circle(ci, Vector2(11.5, 9.8), 5.8, ac(Color("#F4EAD4"), alpha))
	circle(ci, Vector2(11.5, 9.8), 4.0, ac(Color("#71BDB8"), alpha))
	circle(ci, Vector2(10.1, 8.7), 1.4, ac(Color("#F8F4E2"), 0.9 * alpha))
	# 一圈花圃
	var flower_cols := [Color("#FFF4D8"), Color("#F7B2B3"), Color("#F6D57C"), Color("#EFE7D2")]
	var spots := [
		Vector2(-21, 6), Vector2(-19, 14), Vector2(-12, 20), Vector2(-3, 22), Vector2(5, 21),
		Vector2(14, 18), Vector2(23, 3), Vector2(22, -3), Vector2(-23, -2), Vector2(-16, -11),
		Vector2(-6, -19), Vector2(6, -17), Vector2(15, -10),
	]
	for i in range(spots.size()):
		var sp: Vector2 = spots[i]
		circle(ci, sp, 2.9, ac(Color("#4F855C"), 0.9 * alpha))
		var fcol: Color = flower_cols[(i + variant) % flower_cols.size()]
		for k in range(4):
			var fa := k * PI * 0.5 + 0.4
			circle(ci, sp + Vector2(cos(fa), sin(fa)) * 1.8, 1.35, ac(fcol, alpha))
		circle(ci, sp, 1.0, ac(C["gold"], alpha))


## 集市：条纹雨棚与新鲜果箱
static func draw_market(ci: CanvasItem, alpha: float = 1.0, time: float = 0.0) -> void:
	shadow(ci, Vector2(4.5, 12.5), 28.5, 13.0, 0.23 * alpha)
	# 木台与货箱
	rrect(ci, Rect2(-24, -4, 48, 21), ac(Color("#9A6545"), alpha), 4)
	rrect(ci, Rect2(-22, -2, 44, 15), ac(Color("#B77E57"), alpha), 3)
	# 雨棚左右立柱
	for px in [-23.0, 23.0]:
		ci.draw_line(Vector2(px, 4), Vector2(px + px * 0.035, 15), ac(C["wood_dark"], alpha), 3.2, true)
	# 雨棚：奶油底 + 珊瑚条纹
	var stripes := 7
	var top_y := -22.0
	var bot_y := 6.0
	var top_x0 := -23.0
	var top_x1 := 23.0
	var bot_x0 := -27.0
	var bot_x1 := 27.0
	poly(ci, [Vector2(top_x0, top_y), Vector2(top_x1, top_y), Vector2(bot_x1, bot_y), Vector2(bot_x0, bot_y)], ac(Color("#F6E8CE"), alpha))
	for i in range(stripes):
		if i % 2 == 0:
			var t0 := float(i) / float(stripes)
			var t1 := float(i + 1) / float(stripes)
			poly(ci, [
				Vector2(lerpf(top_x0, top_x1, t0), top_y), Vector2(lerpf(top_x0, top_x1, t1), top_y),
				Vector2(lerpf(bot_x0, bot_x1, t1), bot_y), Vector2(lerpf(bot_x0, bot_x1, t0), bot_y),
			], ac(Color("#DD6F58"), alpha))
	# 波浪垂边
	for i in range(stripes):
		var t := (float(i) + 0.5) / float(stripes)
		var cx := lerpf(bot_x0, bot_x1, t)
		var col := Color("#DD6F58") if i % 2 == 0 else Color("#F6E8CE")
		circle(ci, Vector2(cx, bot_y + 0.5), 3.9, ac(col.darkened(0.06), alpha))
		circle(ci, Vector2(cx, bot_y - 0.6), 3.7, ac(col, alpha))
	# 顶边与阴影
	pline(ci, [Vector2(top_x0, top_y), Vector2(top_x1, top_y)], ac(Color("#FFF5E2"), 0.8 * alpha), 2.6)
	pline(ci, [Vector2(top_x0 + 2, top_y + 2.5), Vector2(top_x1 - 2, top_y + 2.5)], ac(Color("#B45745"), 0.35 * alpha), 1.3)
	# 果箱
	var crates := [[-20.5, 7.5, 16.0, 9.0, Color("#E48A52"), Color("#F3A568")], [4.0, 8.0, 16.0, 8.5, Color("#6CA064"), Color("#E8C65F")]]
	for cr in crates:
		var x: float = cr[0]
		var y: float = cr[1]
		var w: float = cr[2]
		var h: float = cr[3]
		rrect(ci, Rect2(x, y, w, h), ac(Color("#8D5C40"), alpha), 2)
		ci.draw_rect(Rect2(x + 1.5, y + 1.2, w - 3.0, 1.3), ac(C["wood_light"], 0.8 * alpha))
		for k in range(4):
			var fx := x + 3.0 + k * (w - 6.0) / 3.0
			var fy := y + h * 0.55 + (0.8 if k % 2 == 0 else -0.4)
			circle(ci, Vector2(fx, fy), 2.3, ac(cr[4], alpha))
			circle(ci, Vector2(fx - 0.6, fy - 0.6), 0.9, ac(cr[5], alpha))
	# 小灯
	for lx in [-17.0, 0.0, 17.0]:
		circle(ci, Vector2(lx, 1.5), 1.8, ac(C["gold_light"], 0.95 * alpha))
	# 小彩旗
	var bunting := [Vector2(-27, 4), Vector2(-22, 8), Vector2(-17, 4)]
	var bcols := [C["gold"], C["teal"], C["coral"]]
	for i in range(bunting.size() - 1):
		circle(ci, (bunting[i] + bunting[i + 1]) * 0.5 + Vector2(0, 2.5), 2.1, ac(bcols[i], 0.95 * alpha))


## 码头：假设 +x 朝向陆地（调用方已旋转坐标系）。小舟停在外侧。
static func draw_dock(ci: CanvasItem, alpha: float = 1.0, time: float = 0.0, phase: float = 0.0) -> void:
	# 栈桥投影
	ellipse(ci, Vector2(4, 4), 31, 13, Color(0.03, 0.16, 0.20, 0.18 * alpha), 0.0, 16)
	# 侧梁
	ci.draw_rect(Rect2(-25, -13, 59, 26), ac(Color("#724735"), alpha))
	# 木板
	var plank_cols := [Color("#C58E61"), Color("#B98157"), Color("#CE9869"), Color("#BA845B")]
	for i in range(8):
		var x := -24.0 + i * 7.35
		var col: Color = plank_cols[i % plank_cols.size()]
		ci.draw_rect(Rect2(x, -11.5, 6.3, 23), ac(col, alpha))
		ci.draw_rect(Rect2(x, -11.5, 6.3, 2.2), ac(col.lightened(0.15), alpha))
		circle(ci, Vector2(x + 1.4, -8.0), 0.7, ac(C["wood_dark"], 0.65 * alpha))
		circle(ci, Vector2(x + 4.8, 8.0), 0.7, ac(C["wood_dark"], 0.65 * alpha))
	# 横梁压边
	pline(ci, [Vector2(-25, -13), Vector2(34, -13)], ac(Color("#6D4432"), alpha), 2.8)
	pline(ci, [Vector2(-25, 13), Vector2(34, 13)], ac(Color("#6D4432"), alpha), 2.8)
	# 缆桩
	for pp in [Vector2(-21, -12), Vector2(5, -12), Vector2(-21, 12), Vector2(22, 12), Vector2(31, -12)]:
		circle(ci, pp + Vector2(0.8, 1.0), 3.6, Color(0.1, 0.2, 0.2, 0.25 * alpha))
		circle(ci, pp, 3.3, ac(Color("#5B3A2A"), alpha))
		circle(ci, pp + Vector2(-0.8, -0.8), 1.5, ac(Color("#9C7052"), alpha))
	# 救生圈
	circle(ci, Vector2(26, 0), 4.2, ac(Color("#F4E6C9"), alpha))
	circle(ci, Vector2(26, 0), 2.1, ac(Color("#9B6B4C"), alpha))
	arc(ci, Vector2(26, 0), 4.2, -0.4, 0.7, ac(C["coral"], alpha), 1.6, 8)
	arc(ci, Vector2(26, 0), 4.2, 2.7, 3.8, ac(C["coral"], alpha), 1.6, 8)
	# 小舟
	var bob := 0.0
	if time > 0.0:
		bob = sin(time * 1.7 + phase) * 1.25
	var bc := Vector2(-9.0, 20.5 + bob)
	ellipse(ci, bc + Vector2(1.5, 3.8 - bob * 0.5), 16.0, 6.2, Color(0.03, 0.16, 0.20, 0.22 * alpha), 0.12)
	# 船体
	var hull := [Vector2(-17, 0), Vector2(-11, -6), Vector2(9, -6.2), Vector2(17, 0), Vector2(9, 6.2), Vector2(-11, 6)]
	ellipse(ci, bc, 17.2, 6.6, ac(Color("#B95340"), alpha), 0.12, 22)
	ellipse(ci, bc + Vector2(0, -0.6), 15.2, 5.2, ac(C["coral"], alpha), 0.12, 22)
	ellipse(ci, bc + Vector2(0, -0.7), 11.5, 3.6, ac(Color("#F2E1C0"), alpha), 0.12, 20)
	# 坐板与船桨
	pline(ci, [bc + Vector2(-5.0, -4.2), bc + Vector2(-4.0, 3.6)], ac(C["wood"], alpha), 2.2)
	pline(ci, [bc + Vector2(3.0, -4.0), bc + Vector2(3.6, 3.4)], ac(C["wood"], alpha), 2.0)
	pline(ci, [bc + Vector2(2.0, 1.0), bc + Vector2(17.0, 5.6)], ac(Color("#E9D7B3"), alpha), 2.4)
	circle(ci, bc + Vector2(17.4, 5.8), 2.5, ac(Color("#E9D7B3"), alpha))
	# 系船绳
	arc(ci, Vector2(-1, 15), 9.0, 0.25, 1.35, ac(Color("#E8D5AA"), 0.85 * alpha), 1.5, 8)


## 灯塔：白石红纹塔身、金色灯室与柔和光晕
static func draw_lighthouse(ci: CanvasItem, alpha: float = 1.0, time: float = 0.0) -> void:
	shadow(ci, Vector2(7.5, 13.0), 26.5, 12.5, 0.22 * alpha)
	# 礁石基座
	ellipse(ci, Vector2(0, 7.0), 25.0, 18.0, ac(Color("#97A390"), alpha), 0.0, 26)
	ellipse(ci, Vector2(-1.0, 5.0), 21.5, 15.0, ac(Color("#BEC2AA"), alpha), 0.0, 24)
	ellipse(ci, Vector2(-5.0, 2.0), 11.0, 7.0, ac(Color("#D6D4BB"), 0.8 * alpha), -0.2, 16)
	# 石头细节
	for sp in [Vector2(-17, 9), Vector2(15, 11), Vector2(-13, 14), Vector2(9, 16), Vector2(19, 5)]:
		circle(ci, sp, 2.2, ac(Color("#7F8C7E"), 0.55 * alpha))
	# 草丛
	for gp in [Vector2(-20, 15), Vector2(-15, 18), Vector2(20, 12)]:
		circle(ci, gp, 3.6, ac(Color("#6A9B66"), alpha))
		circle(ci, gp + Vector2(-0.8, -1.2), 2.4, ac(Color("#93BD7A"), alpha))
	# 塔身
	var base_y := 6.0
	var top_y := -12.0
	var bw := 13.0
	var tw := 8.4
	poly(ci, [Vector2(-bw, base_y), Vector2(bw, base_y), Vector2(tw, top_y), Vector2(-tw, top_y)], ac(Color("#F7EEDA"), alpha))
	poly(ci, [Vector2(3.5, base_y), Vector2(bw, base_y), Vector2(tw, top_y), Vector2(3.4, top_y)], ac(Color("#E2D2B4"), 0.82 * alpha))
	# 红色环纹（按塔身宽度插值）
	for band in [[-9.0, -4.4], [1.2, 6.0]]:
		var y1: float = band[0]
		var y2: float = band[1]
		var w1: float = lerpf(bw, tw, (base_y - y1) / (base_y - top_y))
		var w2: float = lerpf(bw, tw, (base_y - y2) / (base_y - top_y))
		poly(ci, [Vector2(-w1, y1), Vector2(w1, y1), Vector2(w2, y2), Vector2(-w2, y2)], ac(Color("#D65A4C"), alpha))
		poly(ci, [Vector2(-w1, y1), Vector2(-w1 * 0.45, y1), Vector2(-w2 * 0.45, y2), Vector2(-w2, y2)], ac(Color("#EA7C6B"), 0.8 * alpha))
	# 小门与小窗
	rrect(ci, Rect2(-3.2, 1.8, 6.4, 5.8), ac(Color("#234C5A"), alpha), 2.4)
	circle(ci, Vector2(2.1, 5.0), 0.8, ac(C["gold_light"], alpha))
	rrect(ci, Rect2(-2.2, -2.0, 4.4, 3.8), ac(Color("#234C5A"), alpha), 1.4)
	# 环形观景台
	ellipse(ci, Vector2(0, -12.0), 11.8, 5.4, ac(Color("#1F4856"), alpha), 0.0, 22)
	ellipse(ci, Vector2(0, -13.0), 11.2, 4.8, ac(Color("#F3E6CA"), alpha), 0.0, 22)
	# 栏杆小柱
	for i in range(6):
		var ang := PI + PI * float(i) / 5.0
		circle(ci, Vector2(cos(ang) * 10.5, -13.0 + sin(ang) * 4.3), 1.35, ac(C["navy"], alpha))
	# 灯室
	poly(ci, [Vector2(-6.2, -13.0), Vector2(-5.2, -21.0), Vector2(5.2, -21.0), Vector2(6.2, -13.0)], ac(C["gold_light"], alpha))
	poly(ci, [Vector2(-2.2, -13.0), Vector2(-2.0, -21.0), Vector2(2.2, -21.0), Vector2(2.0, -13.0)], ac(Color("#FFF4C4"), alpha))
	for px in [-5.4, 0.0, 5.4]:
		pline(ci, [Vector2(px, -20.6), Vector2(px * 1.08, -13.4)], ac(C["navy"], 0.75 * alpha), 1.4)
	# 灯室光晕
	var pulse := 1.0
	if time > 0.0:
		pulse = 0.82 + 0.18 * sin(time * 2.2)
	circle(ci, Vector2(0, -17.0), 12.0, Color(1.0, 0.86, 0.45, 0.10 * pulse * alpha))
	circle(ci, Vector2(0, -17.0), 7.0, Color(1.0, 0.90, 0.55, 0.14 * pulse * alpha))
	circle(ci, Vector2(0, -17.0), 2.6, ac(Color("#FFF6D2"), alpha))
	# 红色塔顶
	poly(ci, [Vector2(-8.2, -20.2), Vector2(0, -30.0), Vector2(8.2, -20.2)], ac(Color("#C65145"), alpha))
	poly(ci, [Vector2(-8.2, -20.2), Vector2(0, -30.0), Vector2(-1.5, -20.2)], ac(Color("#E27060"), alpha))
	ellipse(ci, Vector2(0, -20.2), 8.4, 2.7, ac(Color("#A84036"), alpha), 0.0, 16)
	circle(ci, Vector2(0, -31.0), 2.3, ac(C["gold"], alpha))
	circle(ci, Vector2(-0.6, -31.6), 0.9, ac(Color("#FFF1BF"), alpha))


## 图标用：在指定中心和缩放下画一个地块图形
static func draw_block_icon(ci: CanvasItem, type: String, center: Vector2, s: float, variant: int = 0) -> void:
	ci.draw_set_transform(center, 0.0, Vector2(s, s))
	match type:
		"land":
			_glyph_land(ci)
		"house":
			draw_house(ci, variant, 1.0, 0.0, 0, false)
		"path":
			draw_path(ci, 0)
		"garden":
			draw_garden(ci, 0, 1.0, 0.0)
		"market":
			draw_market(ci, 1.0, 0.0)
		"dock":
			# 图标里不旋转，缩小让栈桥+小舟都完整入画
			ci.draw_set_transform(center + Vector2(-4, -3) * s, 0.0, Vector2(s, s))
			draw_dock(ci, 1.0, 0.0, 0.0)
		"lighthouse":
			ci.draw_set_transform(center + Vector2(0, 4) * s, 0.0, Vector2(s, s))
			draw_lighthouse(ci, 1.0, 0.0)
		"eraser":
			_glyph_eraser(ci)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _glyph_land(ci: CanvasItem) -> void:
	# 一小块草甸土块 + 小花
	shadow(ci, Vector2(4, 9), 23.0, 12.0, 0.2)
	ellipse(ci, Vector2(0, 4), 23.0, 17.0, Color("#6E8A5A"))
	ellipse(ci, Vector2(0, 1.5), 22.0, 16.0, Color("#8DBA70"))
	ellipse(ci, Vector2(-3, -2), 13.0, 9.0, Color("#A8CE84"))
	# 土层侧边
	arc(ci, Vector2(0, 3), 21.0, 0.3, PI - 0.3, Color("#607850"), 3.0, 18)
	for sp in [Vector2(-10, 3), Vector2(3, -7), Vector2(10, 5), Vector2(-2, 8), Vector2(13, -3)]:
		circle(ci, sp, 2.6, Color("#5A925F"))
	for fp in [Vector2(-10, 2), Vector2(2, -8), Vector2(10, 4)]:
		circle(ci, fp, 1.8, Color("#FFF0D4"))
		circle(ci, fp, 0.8, Color("#F2C35B"))


static func _glyph_eraser(ci: CanvasItem) -> void:
	# 橡皮擦：一块斜放的橡皮 + 小星屑
	shadow(ci, Vector2(3, 11), 18.0, 7.0, 0.18)
	var pts := [Vector2(-16, 4), Vector2(-3, -11), Vector2(16, -1), Vector2(3, 14)]
	poly(ci, rot_pts(pts, 0.0, Vector2.ZERO), Color("#F4E6CC"))
	poly(ci, [Vector2(-16, 4), Vector2(-3, -11), Vector2(3, -8), Vector2(-10, 7)], Color("#E39A8B"))
	poly(ci, [Vector2(-10, 7), Vector2(3, -8), Vector2(16, -1), Vector2(3, 14)], Color("#D7C6A5"))
	pline(ci, [Vector2(-16, 4), Vector2(3, 14), Vector2(16, -1)], Color("#8F7D63"), 2.2)
	circle(ci, Vector2(14, 12), 2.2, Color("#F2C35B"))
	circle(ci, Vector2(19, 7), 1.5, Color("#F8DC8C"))


# 供特效层使用的位置辅助
static func house_chimney() -> Vector2:
	return Vector2(13.0, -22.0)


static func lighthouse_lamp() -> Vector2:
	return Vector2(0.0, -17.0)
