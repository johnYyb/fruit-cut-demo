extends Node2D

signal hud_changed
signal finished(rating: int)

const Catalog = preload("res://config/catalog.gd")
const PETAL_TEXTURE := preload("res://art/blossom.svg")
const RADIUS := 58.0
const TRAIL_TIME := 0.17

class Fruit:
	var data: Catalog.Fruit
	var party_bonus: bool
	var origin: Vector2
	var travel: Vector2
	var height: float
	var age := 0.0
	var flight: float
	var spin: float
	var pos: Vector2
	var angle: float

	func advance(delta: float) -> void:
		age += delta
		var t := age / flight
		pos = origin + travel * t - Vector2(0, 4.0 * height * t * (1.0 - t))


class Swipe:
	var last: Vector2
	var points := PackedVector2Array()
	var ages := PackedFloat32Array()
	var released := false

	func add(point: Vector2) -> void:
		last = point
		# Keep one visual sample per frame, but test collisions on every input event.
		if points.size() > 1 and ages[-1] == 0.0:
			points[-1] = point
			return
		points.append(point)
		ages.append(0.0)


var catalog: Catalog
var level: int
var rules: Catalog.Level
var blade: Catalog.Blade
var elapsed: float
var remaining: int
var misses: int
var cut: int
var score: int
var party_left := 0.0
var party_source: Catalog.Fruit
var active := false
var arena: Rect2
var fruits: Array[Fruit] = []
var slices: Array[Fruit] = []
var _free_fruits: Array[Fruit] = []
var swipes: Dictionary[int, Swipe] = {}
var _wave: int
var _next_wave: float
var _party_wave: int


func start(number: int, effect: int) -> void:
	clear()
	level = number
	rules = catalog.levels[number - 1]
	blade = catalog.blades[effect]
	elapsed = 0.0
	remaining = rules.duration
	misses = 0
	cut = 0
	score = 0
	_wave = 0
	_next_wave = 0.2
	active = true


func clear() -> void:
	pause()
	party_left = 0.0
	party_source = null
	_free_fruits.append_array(fruits)
	_free_fruits.append_array(slices)
	fruits.clear()
	slices.clear()
	queue_redraw()


func pause() -> void:
	active = false
	swipes.clear()
	queue_redraw()


func _record_miss() -> void:
	misses += 1
	hud_changed.emit()
	if misses >= rules.max_misses:
		pause()
		finished.emit(0)


func _process(delta: float) -> void:
	if not active:
		return
	# Only the part of this frame outside the party advances the level clock.
	var party_step := minf(delta, party_left)
	var level_step := minf(delta - party_step, rules.duration - elapsed)
	var step := party_step + level_step
	elapsed += level_step
	var party_seconds := ceili(party_left)
	party_left -= party_step
	if party_left < 0.000001:
		party_left = 0.0
	var seconds := ceili(rules.duration - elapsed)
	if seconds != remaining or ceili(party_left) != party_seconds:
		remaining = seconds
		hud_changed.emit()
	for i in range(fruits.size() - 1, -1, -1):
		var fruit := fruits[i]
		fruit.advance(step)
		if fruit.age >= fruit.flight:
			fruits.remove_at(i)
			_free_fruits.append(fruit)
			if fruit.data.effect == "party":
				hud_changed.emit()
			if fruit.data.miss_penalty and not fruit.party_bonus:
				_record_miss()
				if not active:
					return
	if elapsed >= rules.duration:
		pause()
		finished.emit(maxi(1, 3 - misses))
		return
	if party_step > 0:
		while _party_wave * rules.spawn_interval * 0.5 < party_source.duration - party_left:
			_party_wave += 1
			_launch_wave(_party_wave, true)
	if party_left == 0 and elapsed >= _next_wave:
		if rules.duration - elapsed >= rules.flight:
			_wave += 1
			_launch_wave(_wave, false)
			_next_wave += rules.spawn_interval
		else:
			_next_wave = rules.duration
	for i in range(slices.size() - 1, -1, -1):
		slices[i].age += step
		if slices[i].age > 0.58:
			_free_fruits.append(slices[i])
			slices.remove_at(i)
	for id in swipes.keys():
		var swipe := swipes[id]
		for i in swipe.ages.size():
			swipe.ages[i] += step
		while not swipe.ages.is_empty() and swipe.ages[0] > TRAIL_TIME:
			swipe.ages.remove_at(0)
			swipe.points.remove_at(0)
		if swipe.released and swipe.points.is_empty():
			swipes.erase(id)
	queue_redraw()


func _launch_wave(wave: int, party: bool) -> void:
	var count := rules.count_for_wave(wave)
	var rare_lane := -1
	if not party and randf() < rules.rare_probability:
		rare_lane = randi_range(0, count)
		count += 1
	var bomb_lane := -1
	if not party and rules.bomb_interval > 0 and wave % rules.bomb_interval == 0:
		bomb_lane = randi_range(0, count)
		if rare_lane >= bomb_lane:
			rare_lane += 1
		count += 1
	var special := bomb_lane >= 0 or rare_lane >= 0
	var spread := 0.12 if special else 0.38
	var drift := 0.06 if special else 0.21
	var width := arena.size.x * 0.78 / count
	for i in count:
		var fruit: Fruit = Fruit.new() if _free_fruits.is_empty() else _free_fruits.pop_back()
		fruit.age = 0.0
		fruit.party_bonus = party
		if i == rare_lane:
			fruit.data = catalog.rare.pick_random()
		elif i == bomb_lane:
			fruit.data = catalog.bomb
		else:
			fruit.data = catalog.fruits.pick_random()
		var x := arena.position.x + arena.size.x * 0.11 + (i + 0.5 + randf_range(-spread, spread)) * width
		fruit.origin = Vector2(x, get_viewport_rect().end.y + RADIUS)
		fruit.travel = Vector2(randf_range(-drift, drift) * width, 0)
		fruit.height = fruit.origin.y - arena.position.y - arena.size.y * randf_range(0.24, 0.52)
		fruit.flight = rules.flight - randf_range(0, 0.12)
		fruit.spin = randf_range(-2.7, 2.7)
		fruit.advance(0)
		if fruit.data == catalog.bomb:
			fruits.append(fruit)
		else:
			# Keep airborne bombs visible above incoming party fruit.
			fruits.push_front(fruit)
	if rare_lane >= 0:
		hud_changed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not active or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		_touch(event.index, event.position, event.pressed, event.canceled)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_touch(-1, event.position, event.pressed, event.canceled)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_drag(-1, event.position)


func _touch(id: int, point: Vector2, pressed: bool, canceled: bool) -> void:
	if canceled:
		swipes.erase(id)
	elif pressed:
		swipes[id] = Swipe.new()
		swipes[id].add(point)
	elif swipes.has(id):
		var swipe := swipes[id]
		_drag(id, point)
		swipe.released = true


func _drag(id: int, point: Vector2) -> void:
	if not swipes.has(id) or swipes[id].released:
		return
	var swipe := swipes[id]
	var from := swipe.last
	if from.distance_squared_to(point) < 1.0:
		return
	if swipe.points.is_empty():
		swipe.add(from)
	swipe.add(point)
	for i in range(fruits.size() - 1, -1, -1):
		var fruit := fruits[i]
		var nearest := Geometry2D.get_closest_point_to_segment(fruit.pos, from, point)
		if fruit.pos.distance_squared_to(nearest) <= (RADIUS * 0.88) ** 2:
			fruit.age = 0.0
			fruit.angle = (point - from).angle() - PI / 2
			slices.append(fruit)
			fruits.remove_at(i)
			if fruit.data == catalog.bomb:
				_record_miss()
				if not active:
					return
			else:
				cut += 1
				score += fruit.data.score
				if fruit.data.effect == "party" and party_left == 0:
					party_source = fruit.data
					party_left = party_source.duration
					_party_wave = 0
				hud_changed.emit()


func _draw() -> void:
	for fruit in fruits:
		draw_set_transform(fruit.pos, fruit.spin * fruit.age)
		if fruit.data.effect == "party":
			var glow := RADIUS + 8 + 4 * sin(fruit.age * 12)
			draw_circle(Vector2.ZERO, glow, Color("#fff36088"), true, -1, true)
			draw_circle(Vector2.ZERO, glow, Color("#fffac9"), false, 4, true)
			for i in 5:
				var p := Vector2.from_angle(i * TAU / 5 + fruit.age) * glow
				draw_line(p - Vector2(8, 0), p + Vector2(8, 0), Color.WHITE, 4, true)
				draw_line(p - Vector2(0, 8), p + Vector2(0, 8), Color.WHITE, 4, true)
		var halo := Color("#ffe343") if fruit.party_bonus else Color("#ffffff8a")
		draw_circle(Vector2(0, 5), RADIUS * 0.97, halo, true, -1, true)
		draw_texture_rect(fruit.data.texture, Rect2(-RADIUS, -RADIUS, RADIUS * 2, RADIUS * 2), false)
	for piece in slices:
		_draw_slice(piece)
	draw_set_transform(Vector2.ZERO)
	for id in swipes:
		draw_trail(self, swipes[id].points, blade)


func _draw_slice(piece: Fruit) -> void:
	var t := piece.age
	var fade := Color(1, 1, 1, clampf((0.58 - t) * 5.0, 0, 1))
	if piece.data == catalog.bomb:
		draw_set_transform(piece.pos)
		var radius := 30 + t * 170
		draw_circle(Vector2.ZERO, radius, Color("#ff5239") * fade, false, 8, true)
		for i in 12:
			var ray := Vector2.from_angle(i * TAU / 12)
			draw_line(ray * radius * 0.6, ray * radius * 1.35, Color("#ffcb30") * fade, 7, true)
		return
	var texture := piece.data.texture
	var half := texture.get_width() * 0.5
	var juice := piece.data.juice
	var fall := Vector2(0, t * (970 * t - 170))
	for side in [-1, 1]:
		var offset := Vector2(side * (6 + 185 * t), 0).rotated(piece.angle)
		draw_set_transform(piece.pos + fall + offset, piece.angle + side * t * 2)
		var source := Rect2(0.0 if side < 0 else half, 0, half, texture.get_height())
		var region := Rect2(-RADIUS if side < 0 else 0.0, -RADIUS, RADIUS, RADIUS * 2)
		draw_texture_rect_region(texture, region, source, fade)
		var center := Vector2(0, 5).rotated(piece.angle + side * t * 2)
		draw_set_transform(piece.pos + fall + offset + center, piece.angle + side * t * 2, Vector2(0.32, 1))
		draw_circle(Vector2.ZERO, 43, Color("#ffefb3") * fade)
		draw_circle(Vector2.ZERO, 37, juice.lightened(0.23) * fade)
		if piece.data.seeds:
			for y in [-20, 0, 20]:
				draw_circle(Vector2(0, y), 5, Color("#613542") * fade)
	draw_set_transform(piece.pos + fall)
	for i in 12:
		var droplet := Vector2.from_angle(i * 2.4) * (35 + (i % 4 + 2) * t * 95)
		draw_circle(droplet, 3 + i % 6, juice * fade)


static func draw_trail(canvas: CanvasItem, points: PackedVector2Array, effect: Catalog.Blade) -> void:
	if points.size() < 2:
		return
	if effect.style == "rainbow":
		var colors := PackedColorArray()
		for i in points.size():
			colors.append(Color.from_hsv(0.83 * i / (points.size() - 1), 0.83, 1))
		canvas.draw_polyline(points, Color(effect.color, 0.33), 25, true)
		canvas.draw_polyline_colors(points, colors, 17, true)
	else:
		var color := effect.color
		canvas.draw_polyline(points, Color(color, 0.33), 22, true)
		canvas.draw_polyline(points, color, 12, true)
	canvas.draw_polyline(points, Color.WHITE, 4, true)
	if effect.style == "blossom" or effect.style == "flame":
		var stride := 3 if effect.style == "blossom" else 2
		for i in range(stride, points.size(), stride):
			var a := points[i - 1]
			var b := points[i]
			var normal := (b - a).normalized().orthogonal()
			if effect.style == "blossom":
				var center := b + normal * (19 if i % 2 else -19)
				canvas.draw_texture_rect(PETAL_TEXTURE, Rect2(center - Vector2(8, 8), Vector2(16, 16)), false)
			else:
				canvas.draw_line(a + normal * 3, b + normal * (13 + i % 5 * 3), Color("#ffbd28"), 5, true)
