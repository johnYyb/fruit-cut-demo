extends Node2D

signal hud_changed
signal finished(rating: int)

const FRUIT := [
	preload("res://art/apple.svg"), preload("res://art/orange.svg"),
	preload("res://art/melon.svg"), preload("res://art/berry.svg")
]
const JUICE := [Color("#ff475a"), Color("#ffac14"), Color("#ff3759"), Color("#ff3161")]
const TRAIL_COLORS := [Color("#08dcb7"), Color("#ff5aa8"), Color("#ff6a16")]
const RADIUS := 58.0
const TRAIL_TIME := 0.17

class Fruit:
	var kind: int
	var origin: Vector2
	var travel: Vector2
	var height: float
	var age := 0.0
	var flight: float
	var spin: float
	var pos: Vector2

	func advance(delta: float) -> void:
		age += delta
		var t := age / flight
		pos = origin + travel * t - Vector2(0, 4.0 * height * t * (1.0 - t))


class Slice:
	var kind: int
	var pos: Vector2
	var age := 0.0
	var angle: float


class Swipe:
	var last: Vector2
	var points := PackedVector2Array()
	var ages := PackedFloat32Array()
	var released := false

	func add(point: Vector2) -> void:
		last = point
		points.append(point)
		ages.append(0.0)


var level: int
var blade: int
var duration: float
var elapsed: float
var remaining: int
var misses: int
var cut: int
var active := false
var arena: Rect2
var fruits: Array[Fruit] = []
var slices: Array[Slice] = []
var swipes: Dictionary[int, Swipe] = {}
var _wave: int
var _next_wave: float


static func level_time(number: int) -> int:
	return 20 + number


func start(number: int, effect: int) -> void:
	clear()
	level = number
	blade = effect
	duration = level_time(number)
	elapsed = 0.0
	remaining = int(duration)
	misses = 0
	cut = 0
	_wave = 0
	_next_wave = 0.2
	active = true


func clear() -> void:
	pause()
	fruits.clear()
	slices.clear()
	queue_redraw()


func pause() -> void:
	active = false
	swipes.clear()
	queue_redraw()


func _process(delta: float) -> void:
	if not active:
		return
	var step := minf(delta, duration - elapsed)
	elapsed += step
	var seconds := ceili(duration - elapsed)
	if seconds != remaining:
		remaining = seconds
		hud_changed.emit()
	for i in range(fruits.size() - 1, -1, -1):
		var fruit := fruits[i]
		fruit.advance(step)
		if fruit.age >= fruit.flight:
			fruits.remove_at(i)
			misses += 1
			hud_changed.emit()
			if misses == 3:
				pause()
				finished.emit(0)
				return
	if elapsed >= duration:
		pause()
		finished.emit(3 - misses)
		return
	if elapsed >= _next_wave:
		_launch_wave()
	for i in range(slices.size() - 1, -1, -1):
		slices[i].age += step
		if slices[i].age > 0.58:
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


func _launch_wave() -> void:
	var flight := 2.12 - 0.03 * level
	if duration - elapsed < flight:
		_next_wave = duration
		return
	_wave += 1
	_next_wave = elapsed + 1.68 - 0.043 * level
	var count := 1
	if level >= 3 and _wave % maxi(2, 6 - floori(level / 3.0)) == 0:
		count = 2
	if level >= 12 and _wave % 5 == 0:
		count = 3
	var width := arena.size.x * 0.78 / count
	for i in count:
		var fruit := Fruit.new()
		fruit.kind = randi_range(0, FRUIT.size() - 1)
		var x := arena.position.x + arena.size.x * 0.11 + (i + randf_range(0.12, 0.88)) * width
		fruit.origin = Vector2(x, get_viewport_rect().end.y + RADIUS)
		fruit.travel = Vector2(randf_range(-0.21, 0.21) * width, 0)
		fruit.height = fruit.origin.y - arena.position.y - arena.size.y * randf_range(0.24, 0.52)
		fruit.flight = flight - randf_range(0, 0.12)
		fruit.spin = randf_range(-2.7, 2.7)
		fruit.advance(0)
		fruits.append(fruit)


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
		_drag(id, point)
		swipes[id].released = true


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
		if fruit.pos.distance_to(nearest) <= RADIUS * 0.88:
			var piece := Slice.new()
			piece.kind = fruit.kind
			piece.pos = fruit.pos
			piece.angle = (point - from).angle() - PI / 2
			slices.append(piece)
			fruits.remove_at(i)
			cut += 1
			hud_changed.emit()


func _draw() -> void:
	for fruit in fruits:
		draw_set_transform(fruit.pos, fruit.spin * fruit.age)
		draw_circle(Vector2(0, 5), RADIUS * 0.97, Color("#ffffff8a"), true, -1, true)
		draw_texture_rect(FRUIT[fruit.kind], Rect2(-RADIUS, -RADIUS, RADIUS * 2, RADIUS * 2), false)
	for piece in slices:
		_draw_slice(piece)
	draw_set_transform(Vector2.ZERO)
	for swipe in swipes.values():
		draw_trail(self, swipe.points, blade)


func _draw_slice(piece: Slice) -> void:
	var t := piece.age
	var fade := Color(1, 1, 1, clampf((0.58 - t) * 5.0, 0, 1))
	var texture: Texture2D = FRUIT[piece.kind]
	var half := texture.get_width() * 0.5
	var juice: Color = JUICE[piece.kind]
	var fall := Vector2(0, t * (970 * t - 170))
	for side in [-1, 1]:
		var offset := Vector2(side * (6 + 185 * t), 0).rotated(piece.angle)
		draw_set_transform(piece.pos + fall + offset, piece.angle + side * t * 2)
		var source := Rect2(0 if side < 0 else half, 0, half, 2 * half)
		var region := Rect2(-RADIUS if side < 0 else 0.0, -RADIUS, RADIUS, RADIUS * 2)
		draw_texture_rect_region(texture, region, source, fade)
		var center := Vector2(0, 5).rotated(piece.angle + side * t * 2)
		draw_set_transform(piece.pos + fall + offset + center, piece.angle + side * t * 2, Vector2(0.32, 1))
		draw_circle(Vector2.ZERO, 43, Color("#ffefb3") * fade)
		draw_circle(Vector2.ZERO, 37, juice.lightened(0.23) * fade)
		if piece.kind == 2:
			for y in [-20, 0, 20]:
				draw_circle(Vector2(0, y), 5, Color("#613542") * fade)
	draw_set_transform(piece.pos + fall)
	for i in 12:
		var droplet := Vector2.from_angle(i * 2.4) * (35 + (i % 4 + 2) * t * 95)
		draw_circle(droplet, 3 + i % 6, juice * fade)


static func draw_trail(canvas: CanvasItem, points: PackedVector2Array, effect: int) -> void:
	for i in range(1, points.size()):
		var weight := float(i) / (points.size() - 1)
		var color: Color = Color.from_hsv(weight * 0.83, 0.83, 1.0) if effect == 3 else TRAIL_COLORS[effect]
		var a := points[i - 1]
		var b := points[i]
		var normal := (b - a).normalized().orthogonal()
		canvas.draw_line(a, b, Color(color, 0.33), 6 + weight * 23, true)
		canvas.draw_line(a, b, color, 3 + weight * 14, true)
		canvas.draw_line(a, b, Color.WHITE, 1 + weight * 5, true)
		if effect == 1 and i % 3 == 0:
			var center := b + normal * (19 if i % 2 else -19)
			for petal in 5:
				canvas.draw_circle(center + Vector2.from_angle(petal * TAU / 5) * 4, 3.5, Color("#ff9cca"))
			canvas.draw_circle(center, 2, Color.WHITE)
		elif effect == 2 and i % 2 == 0:
			canvas.draw_line(a + normal * 3, b + normal * (13 + i % 5 * 3), Color("#ffbd28"), 5, true)
		elif effect == 3:
			canvas.draw_line(a - normal * 8, b - normal * 8, color.lightened(0.35), 4, true)
