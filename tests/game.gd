extends SceneTree

const Progress = preload("res://progress.gd")
const UI = preload("res://main.gd")
const Playfield = preload("res://playfield.gd")

var ui: UI
var field: Playfield


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(2026)
	var scene := preload("res://main.tscn").instantiate()
	root.add_child(scene)
	ui = scene.get_node("UI")
	field = scene.get_node("Playfield")
	field.set_process(false)
	var path := "user://test-%d.cfg" % OS.get_process_id()
	ui.progress = Progress.new(path)
	ui._home()
	for frame in 5:
		await process_frame
	print("Viewport: ", root.get_visible_rect().size)
	_tap(Vector2(640, 430))
	await process_frame
	assert(ui.page == UI.Page.PLAY and field.level == 1, "After start: page %d, level %d, focus %s" % [ui.page, field.level, root.has_focus()])
	field._process(0.25)
	field._process(0.9)
	_swipe(field.fruits[0].pos)
	assert(field.cut == 1 and field.fruits.is_empty())
	_tap(Vector2(1204, 62))
	await process_frame
	var frozen := field.elapsed
	field._process(2)
	assert(ui.page == UI.Page.PAUSED and field.elapsed == frozen)
	ui._resume()
	_play(3)
	assert(ui.rating == 0 and field.misses == 3 and field.remaining > 0)
	assert(ui.progress.coins == 0 and ui.progress.unlocked() == 1)
	assert(not ui.progress.equip(1) and ui.progress.blade == 0)

	for level in range(1, 21):
		assert(ui.progress.unlocked() == level)
		ui._start(level)
		var before := ui.progress.coins
		var missed := level % 3
		_play(missed)
		assert(field.remaining == 0 and field.cut > 0)
		assert(ui.rating == 3 - missed)
		assert(ui.progress.coins == before + (3 - missed) * 10)
		await process_frame
	assert(ui.progress.unlocked() == 20)
	var balance := ui.progress.coins
	ui._start(3)
	_play(2)
	assert(ui.progress.coins == balance + 10 and ui.progress.stars[2] == 3)
	_tap(Vector2(510, 517))
	await process_frame
	assert(ui.page == UI.Page.HOME)
	_tap(Vector2(772, 558))
	await process_frame
	assert(ui.page == UI.Page.SHOP)
	_tap(Vector2(505, 489))
	await process_frame
	assert(ui.progress.blade == 1 and ui.progress.coins == balance + 10 - 50)
	assert(ui.progress.equip(0) and ui.progress.equip(1))
	var saved := Progress.new(path)
	assert(saved.coins == balance + 10 - 50 and saved.blade == 1)
	assert(saved.stars == ui.progress.stars and saved.owned.has(1))
	assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK)
	print("PASS: touch, pause, third miss, 20 timed levels, rewards, replay, shop and reload")
	quit()


func _play(miss_count: int) -> void:
	var skip := miss_count
	var ignored: Array[Playfield.Fruit] = []
	for frame in 2500:
		if not field.active:
			break
		field._process(1.0 / 60)
		for fruit in field.fruits.duplicate():
			if fruit.age < 0.45 or ignored.has(fruit):
				continue
			if skip > 0:
				ignored.append(fruit)
				skip -= 1
			elif miss_count < 3:
				_swipe(fruit.pos)
	assert(ui.page == UI.Page.RESULT and field.misses == miss_count)


func _tap(local: Vector2) -> void:
	var pos := root.get_final_transform() * (ui.global_transform * local)
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = pos
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _swipe(pos: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.pressed = true
	event.position = pos - Vector2(80, 0)
	root.push_input(event, true)
	var drag := InputEventScreenDrag.new()
	drag.position = pos + Vector2(80, 0)
	root.push_input(drag, true)
	event.pressed = false
	event.position = drag.position
	root.push_input(event, true)
