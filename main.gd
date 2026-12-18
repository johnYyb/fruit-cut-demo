extends Node2D

const Progress = preload("res://progress.gd")
const Playfield = preload("res://playfield.gd")
const Catalog = preload("res://config/catalog.gd")
const LEVELS_PER_PAGE := 20
const BLADES_PER_PAGE := 4
const DESIGN := Vector2(1280, 720)
const INK := Color("#19534e")
const CREAM := Color("#fffdf0")
const MINT := Color("#08ad87")
const ORANGE := Color("#ff9226")
const MUTED := Color("#8aaca2")
const SHADOW := Color("#16463e38")

enum Page { HOME, LEVELS, SHOP, PLAY, PAUSED, RESULT }

@onready var field: Playfield = $"../Playfield"
var catalog := Catalog.new()
var progress: Progress
var page := Page.HOME
var page_index := 0
var page_count := 1
var font := SystemFont.new()
var rating := 0
var reward := 0
var notice := ""
var bounds: Rect2


func _ready() -> void:
	font.font_names = PackedStringArray(["PingFang SC", "Noto Sans CJK SC", "Noto Sans SC", "Microsoft YaHei", "STHeiti"])
	font.font_weight = 900
	font.allow_system_fallback = true
	if not catalog.error.is_empty():
		_layout()
		return
	field.catalog = catalog
	progress = Progress.new(catalog)
	field.hud_changed.connect(queue_redraw)
	field.finished.connect(_finish)
	get_viewport().size_changed.connect(_layout)
	_show_page(Page.HOME)


func _layout() -> void:
	var viewport := get_viewport_rect()
	$"../Orchard".size = viewport.size
	var safe := viewport
	if OS.has_feature("mobile"):
		var display_area := DisplayServer.get_display_safe_area()
		if display_area.has_area():
			safe = viewport.intersection(get_viewport().get_screen_transform().affine_inverse() * Rect2(display_area))
	field.arena = safe
	scale = Vector2.ONE * minf(safe.size.x / DESIGN.x, safe.size.y / DESIGN.y)
	position = safe.get_center() - DESIGN * scale / 2
	if page == Page.PLAY:
		position.y = safe.position.y
	bounds = transform.affine_inverse() * viewport
	queue_redraw()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		if page == Page.PLAY:
			field.pause()
			_pause.call_deferred()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_back()


func _back() -> void:
	match page:
		Page.PLAY: _pause()
		Page.PAUSED: _resume()
		Page.LEVELS, Page.SHOP, Page.RESULT: _home()


func _home() -> void:
	field.clear()
	_show_page(Page.HOME)


func _start(level: int) -> void:
	field.start(level, progress.blade)
	_show_page(Page.PLAY)


func _pause() -> void:
	if page == Page.PLAY:
		field.pause()
		_show_page(Page.PAUSED)


func _resume() -> void:
	field.active = true
	_show_page(Page.PLAY)


func _finish(stars: int) -> void:
	rating = stars
	reward = progress.complete(field.level, stars) if stars > 0 else 0
	_show_page(Page.RESULT)


func _buy(index: int) -> void:
	if progress.equip(index):
		notice = "已装备 · " + catalog.blades[index].name
	else:
		notice = "还差 %d 金币，通关可获得更多" % (catalog.blades[index].price - progress.coins)
	_show_page(Page.SHOP)


func _turn_page(offset: int) -> void:
	page_index += offset
	notice = ""
	_show_page(page)


func _page_items(total: int, per_page: int) -> Array:
	page_count = ceili(float(total) / per_page)
	page_index = clampi(page_index, 0, page_count - 1)
	if page_index > 0:
		_button(Rect2(14, 320, 80, 80), "", _turn_page.bind(-1), CREAM, "previous")
	if page_index + 1 < page_count:
		_button(Rect2(1186, 320, 80, 80), "", _turn_page.bind(1), CREAM, "next")
	var first := page_index * per_page
	return range(first, mini(first + per_page, total))


func _show_page(next: Page) -> void:
	if page != next:
		notice = ""
		if next == Page.LEVELS:
			page_index = floori(float(progress.unlocked() - 1) / LEVELS_PER_PAGE)
		elif next == Page.SHOP:
			page_index = floori(float(progress.blade) / BLADES_PER_PAGE)
	page = next
	_layout()
	$"../Orchard".modulate.a = 0.62 if page == Page.PLAY else 1.0
	for child in get_children():
		child.hide()
		child.queue_free()
	match page:
		Page.HOME:
			_button(Rect2(442, 379, 396, 100), "开始游戏", _start.bind(progress.unlocked()), ORANGE, "play", 43)
			_button(Rect2(388, 519, 240, 78), "选择关卡", _show_page.bind(Page.LEVELS), CREAM, "grid")
			_button(Rect2(652, 519, 240, 78), "刀光商店", _show_page.bind(Page.SHOP), CREAM, "blade")
		Page.LEVELS, Page.SHOP:
			_button(Rect2(40, 28, 154, 72), "返回", _home, CREAM, "back")
			if page == Page.LEVELS:
				var unlocked := progress.unlocked()
				for i: int in _page_items(catalog.levels.size(), LEVELS_PER_PAGE):
					var slot := i % LEVELS_PER_PAGE
					var rect := Rect2(167 + (slot % 5) * 193, 147 + floori(slot / 5.0) * 128, 174, 109)
					var open := i < unlocked
					var color := CREAM if open else Color("#d7e6d9")
					if i + 1 == unlocked:
						color = MINT
					var tile := _button(rect, "%02d" % (i + 1), _start.bind(i + 1), color, "level", 38)
					tile.disabled = not open
			else:
				for i: int in _page_items(catalog.blades.size(), BLADES_PER_PAGE):
					var label := "%d 金币" % catalog.blades[i].price
					if progress.owned.has(i):
						label = "已装备" if i == progress.blade else "装备"
					var color := MINT if progress.owned.has(i) else ORANGE
					var action := _button(Rect2(112 + (i % BLADES_PER_PAGE) * 270, 450, 246, 78), label, _buy.bind(i), color)
					action.disabled = i == progress.blade
		Page.PLAY:
			_button(Rect2(1164, 24, 80, 76), "", _pause, CREAM, "pause")
		Page.PAUSED, Page.RESULT:
			_button(Rect2(400, 476, 222, 82), "回首页", _home)
			var label := "再试一次"
			var action := _start.bind(field.level)
			if page == Page.PAUSED:
				label = "继续游戏"
				action = _resume
			elif rating > 0:
				if field.level < catalog.levels.size():
					label = "下一关"
					action = _start.bind(field.level + 1)
				else:
					label = "再玩一次"
			_button(Rect2(658, 476, 222, 82), label, action, ORANGE)
	queue_redraw()


func _button(rect: Rect2, label: String, action: Callable, color := CREAM, icon := "", size := 30) -> Button:
	var button := Button.new()
	button.position = rect.position
	button.size = rect.size
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.pressed.connect(action)
	button.draw.connect(_paint_button.bind(button, label, color, icon, size))
	add_child(button)
	return button


func _paint_button(button: Button, label: String, color: Color, icon: String, size: int) -> void:
	var rect := Rect2(Vector2.ZERO, button.size)
	var down := button.button_pressed
	var base := color.darkened(0.22) if color != CREAM else Color("#c1dbc4")
	var radius := 27 if icon == "level" else int(rect.size.y / 2)
	_box(button, Rect2(0, 10, rect.size.x, rect.size.y), SHADOW, radius)
	_box(button, Rect2(0, 6, rect.size.x, rect.size.y), base, radius)
	if down:
		rect.position.y += 5
	_box(button, rect, color.lightened(0.08) if button.is_hovered() else color, radius, 4)
	var center := rect.get_center()
	var ink := INK if color == CREAM else CREAM
	if icon == "level":
		if button.disabled:
			_text(button, label, center - Vector2(0, 17), size, MUTED)
			_lock(button, center + Vector2(0, 23))
		else:
			_text(button, label, center - Vector2(0, 16), size, ink)
			_stars(button, center + Vector2(0, 23), progress.stars[int(label) - 1], 14)
		return
	if icon == "pause":
		for x in [-13, 4]:
			_box(button, Rect2(center.x + x, center.y - 16, 9, 32), INK, 4)
		return
	if icon in ["previous", "next"]:
		var dx := 9 if icon == "next" else -9
		button.draw_polyline([center + Vector2(-dx, -16), center + Vector2(dx, 0), center + Vector2(-dx, 16)], INK, 7, true)
		return
	var p := center - Vector2(size * label.length() * 0.5 + 6, 0)
	match icon:
		"play":
			button.draw_colored_polygon([p + Vector2(-9, -19), p + Vector2(20, 0), p + Vector2(-9, 19)], CREAM)
		"grid":
			for x in [-16, 2]:
				for y in [-16, 2]:
					_box(button, Rect2(p + Vector2(x, y), Vector2(14, 14)), MINT, 4)
		"blade":
			button.draw_colored_polygon([p + Vector2(-18, 17), p + Vector2(-6, -5), p + Vector2(16, -17), p + Vector2(3, 3)], MINT)
			_star(button, p + Vector2(9, 9), 9, ORANGE)
		"back":
			button.draw_polyline([p + Vector2(5, -12), p + Vector2(-8, 0), p + Vector2(5, 12)], INK, 6, true)
	if icon != "":
		center.x += 23
	_text(button, label, center, size, ink, 2)


func _draw() -> void:
	if not catalog.error.is_empty():
		_text(self, "配置加载失败", Vector2(640, 310), 42, INK, 6, CREAM)
		_text(self, catalog.error, Vector2(640, 395), 24, INK, 4, CREAM)
		return
	match page:
		Page.HOME:
			_draw_home()
		Page.LEVELS, Page.SHOP:
			draw_rect(bounds, Color("#145d643b"))
			_title("选择关卡" if page == Page.LEVELS else "刀光商店", Vector2(640, 69), 55)
			if page_count > 1:
				_text(self, "%d / %d" % [page_index + 1, page_count], Vector2(880, 68), 28, INK, 5, CREAM)
			if page == Page.SHOP:
				_draw_shop()
		Page.PLAY:
			_draw_hud()
		Page.PAUSED, Page.RESULT:
			_draw_result()
	if page in [Page.HOME, Page.LEVELS, Page.SHOP, Page.RESULT]:
		_box(self, Rect2(1048, 31, 192, 65), CREAM, 34)
		_coin(Vector2(1085, 64), 23)
		_text(self, str(progress.coins), Vector2(1167, 63), 31, INK, 1)
	if progress.save_error != OK:
		_text(self, "无法读写进度，请检查设备存储空间", Vector2(640, 681), 25, Color("#bb2946"), 5, CREAM)


func _draw_home() -> void:
	for item in [[2, 278, 274, 214, -0.38], [1, 939, 210, 164, 0.48], [3, 1010, 319, 119, 0.26], [0, 357, 145, 108, -0.5]]:
		var side: float = item[3]
		draw_set_transform(Vector2(item[1], item[2]), item[4])
		draw_texture_rect(catalog.fruits[item[0] % catalog.fruits.size()].texture, Rect2(-side / 2, -side / 2, side, side), false)
	draw_set_transform(Vector2.ZERO)
	for p in [Vector2(209, 167), Vector2(870, 111), Vector2(916, 328), Vector2(385, 335)]:
		_star(self, p, 19, CREAM)
		_star(self, p, 14, Color("#ffce31"))
	for i in 4:
		var p := Vector2(449 + 127 * i, 208 + [0, -13, -5, -17][i])
		draw_set_transform(p, [-0.13, -0.06, 0.045, 0.12][i])
		_title("果园快切"[i], Vector2.ZERO, 132, MINT if i < 2 else ORANGE)
	draw_set_transform(Vector2.ZERO)
	_box(self, Rect2(516, 294, 248, 54), INK, 27)
	var unlocked := progress.unlocked()
	_text(self, "第 %02d 关   ·   %d 秒" % [unlocked, catalog.levels[unlocked - 1].duration], Vector2(640, 321), 26, CREAM)


func _draw_shop() -> void:
	var first := page_index * BLADES_PER_PAGE
	for i in range(first, mini(first + BLADES_PER_PAGE, catalog.blades.size())):
		var x := 235 + (i - first) * 270
		_box(self, Rect2(x - 127, 172, 254, 323), CREAM, 39)
		_box(self, Rect2(x - 111, 188, 222, 169), Color("#185963"), 27)
		var points := PackedVector2Array()
		for j in 33:
			var t := j / 32.0
			points.append(Vector2(x - 90 + 176 * t, 314 - 91 * t + sin(t * PI) * 24))
		Playfield.draw_trail(self, points, catalog.blades[i])
		_text(self, catalog.blades[i].name, Vector2(x, 401), 34, INK, 1)
	_text(self, notice if notice else "每颗星可得 10 金币，重玩也有奖励", Vector2(640, 604), 29, CREAM, 8, INK)


func _draw_hud() -> void:
	_box(self, Rect2(36, 24, 408, 76), CREAM, 38)
	_text(self, "第 %02d 关" % field.level, Vector2(111, 62), 27, INK, 1)
	draw_texture_rect(catalog.fruits[0].texture, Rect2(177, 39, 44, 44), false)
	_text(self, "× %d" % field.cut, Vector2(261, 62), 25, INK)
	_text(self, "%d 分" % field.score, Vector2(371, 62), 30, INK, 1)
	if field.party_left > 0:
		_box(self, Rect2(465, 24, 350, 76), Color("#ffdc40"), 38, 4)
		draw_texture_rect(field.party_source.texture, Rect2(482, 30, 62, 62), false)
		_text(self, "水果派对  %d 秒" % ceili(field.party_left), Vector2(666, 62), 33, INK, 2)
		_text(self, "关卡暂停在 %d 秒  ·  金圈水果漏掉不罚" % field.remaining, Vector2(640, 132), 25, INK, 6, CREAM)
	else:
		_box(self, Rect2(544, 24, 192, 76), INK, 38, 4)
		_text(self, "%02d 秒" % field.remaining, Vector2(640, 62), 37, Color("#ffcd4a") if field.remaining <= 5 else CREAM, 1)
	_box(self, Rect2(890, 24, 253, 76), CREAM, 38)
	_text(self, "失误", Vector2(950, 62), 27, INK)
	if field.rules.max_misses == 3:
		for i in 3:
			var p := Vector2(1015 + 45 * i, 62)
			draw_circle(p, 18, Color("#fb5361") if i < field.misses else Color("#d8e9e3"))
			for offset in [Vector2(8, 8), Vector2(8, -8)]:
				draw_line(p - offset, p + offset, CREAM, 5, true)
	else:
		_text(self, "%d / %d" % [field.misses, field.rules.max_misses], Vector2(1060, 62), 29, INK)
	if field.level == 1 and field.cut == 0 and field.misses == 0:
		_text(self, "滑动切水果，避开炸弹！累计失误 %d 次就失败" % field.rules.max_misses, Vector2(640, 150), 29, INK, 7, CREAM)
	elif field.party_left == 0:
		for fruit in field.fruits:
			if fruit.data.effect == "party":
				_text(self, "切%s，开启 %d 秒水果派对！" % [fruit.data.name, fruit.data.duration], Vector2(640, 137), 28, INK, 7, Color("#fff7a2"))
				break


func _draw_result() -> void:
	draw_rect(bounds, Color("#0c494c8c"))
	_box(self, Rect2(344, 116, 592, 498), CREAM, 54)
	var paused := page == Page.PAUSED
	var title := "游戏暂停" if paused else "挑战失败"
	if not paused and rating > 0:
		title = "全部通关" if field.level == catalog.levels.size() else "挑战成功"
	_title(title, Vector2(640, 196), 60, ORANGE if rating > 0 and not paused else MINT)
	_text(self, "第 %02d 关  ·  %d 分  ·  切中 %d 个  ·  失误 %d 次" % [field.level, field.score, field.cut, field.misses], Vector2(640, 275), 25, INK)
	if paused:
		_text(self, "剩余 %d 秒" % field.remaining, Vector2(640, 363), 46, MINT)
	else:
		_stars(self, Vector2(640, 352), rating, 45)
		_coin(Vector2(589, 425), 22)
		_text(self, "+ %d" % reward, Vector2(667, 425), 35, INK, 1)


func _title(label: String, center: Vector2, size: int, ink := MINT) -> void:
	var outline := ceili(size * 0.15)
	_text(self, label, center + Vector2(0, size * 0.068), size, INK, outline + 5, INK)
	_text(self, label, center, size, CREAM, outline, CREAM)
	_text(self, label, center, size, ink, ceili(size * 0.045))


func _text(canvas: CanvasItem, label: String, center: Vector2, size: int, ink: Color, stroke := 0, edge := Color.TRANSPARENT) -> void:
	var origin := center - Vector2(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2, 0)
	origin.y += (font.get_ascent(size) - font.get_descent(size)) / 2
	if stroke:
		canvas.draw_string_outline(font, origin, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, stroke, ink if edge == Color.TRANSPARENT else edge)
	canvas.draw_string(font, origin, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)


func _box(canvas: CanvasItem, rect: Rect2, color: Color, radius: int, border := 0) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_border_width_all(border)
	style.border_color = CREAM
	canvas.draw_style_box(style, rect)


func _coin(p: Vector2, radius: float) -> void:
	draw_circle(p, radius, Color("#ed9020"))
	draw_circle(p, radius * 0.87, Color("#ffdc38"))
	draw_circle(p, radius * 0.67, Color("#ffb720"))
	_star(self, p, radius * 0.62, Color("#fff8a3"))


func _lock(canvas: CanvasItem, p: Vector2) -> void:
	canvas.draw_arc(p - Vector2(0, 3), 8, PI, TAU, 14, MUTED, 5, true)
	_box(canvas, Rect2(p - Vector2(14, 4), Vector2(28, 19)), MUTED, 5)
	canvas.draw_circle(p + Vector2(0, 5), 3, CREAM)


func _stars(canvas: CanvasItem, p: Vector2, amount: int, radius: float) -> void:
	for i in 3:
		var center := p + Vector2((i - 1) * radius * 2.4, 0)
		_star(canvas, center, radius, Color("#f49117") if i < amount else Color("#bbd4c9"))
		_star(canvas, center, radius * 0.8, Color("#ffda32") if i < amount else Color("#d9e8d9"))


func _star(canvas: CanvasItem, p: Vector2, radius: float, ink: Color) -> void:
	var points := PackedVector2Array()
	for i in 10:
		points.append(p + Vector2.from_angle(i * PI / 5 - PI / 2) * radius * (0.52 if i % 2 else 1.0))
	canvas.draw_colored_polygon(points, ink)
