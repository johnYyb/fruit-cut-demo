extends SceneTree

const Progress = preload("res://progress.gd")
const UI = preload("res://main.gd")
const Playfield = preload("res://playfield.gd")

var ui: UI
var field: Playfield
var sliced_fruits: Dictionary[Texture2D, Color] = {}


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
	ui.progress = Progress.new(ui.catalog, path)
	ui._home()
	for frame in 5:
		await process_frame
	print("Viewport: ", root.get_visible_rect().size)
	_tap(Vector2(640, 430))
	await process_frame
	assert(ui.page == UI.Page.PLAY and field.level == 1, "After start: page %d, level %d, focus %s" % [ui.page, field.level, root.has_focus()])
	field._process(0.25)
	field._process(0.9)
	for fruit in field.fruits:
		if fruit.data.effect == "normal":
			_swipe(fruit.pos)
			assert(field.score == fruit.data.score)
			break
	assert(field.cut == 1)
	_tap(Vector2(1204, 62))
	await process_frame
	var frozen := field.elapsed
	field._process(2)
	assert(ui.page == UI.Page.PAUSED and field.elapsed == frozen)
	ui._resume()
	_play(3)
	assert(ui.rating == 0 and field.misses == 3 and field.remaining > 0)
	ui._start(1)
	_play(3, true)
	assert(ui.rating == 0 and field.remaining > 0 and ui.reward == 0)
	assert(ui.progress.coins == 0 and ui.progress.unlocked() == 1)
	assert(not ui.progress.equip(1) and ui.progress.blade == 0)
	_test_party()

	var level_count := ui.catalog.levels.size()
	for level in range(1, level_count + 1):
		assert(ui.progress.unlocked() == level)
		ui._start(level)
		var before := ui.progress.coins
		var missed := level % mini(3, field.rules.max_misses)
		_play(missed, level == 1)
		assert(field.remaining == 0 and field.cut > 0)
		assert(ui.rating == 3 - missed)
		assert(ui.progress.coins == before + (3 - missed) * 10)
		await process_frame
	assert(ui.progress.unlocked() == level_count)
	assert(sliced_fruits.size() == ui.catalog.fruits.size(), "Expected all regular fruits across the campaign")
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
	var saved := Progress.new(ui.catalog, path)
	assert(saved.coins == balance + 10 - 50 and saved.blade == 1)
	assert(saved.stars == ui.progress.stars and saved.owned.has(1))
	await _test_expansion(path)
	assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK)
	print("PASS: %d fruits, %d levels, touch, bombs, party, score, rewards, shop, paging and save expansion" % [sliced_fruits.size(), level_count])
	quit()


func _test_expansion(path: String) -> void:
	var count := ui.catalog.levels.size()
	var row := {"level": count + 1, "duration": 45, "spawn_interval": 0.8, "flight": 1.4,
		"waves": [4, 1], "bomb_interval": 0, "rare_probability": 0, "max_misses": 2}
	assert(ui.catalog._add_level(row).is_empty())
	ui.progress = Progress.new(ui.catalog, path)
	assert(ui.progress.unlocked() == count + 1 and ui.progress.stars[count] == 0)
	assert(ui.progress.blade == 1 and ui.progress.owned.has(1))
	ui._show_page(UI.Page.LEVELS)
	await process_frame
	var last_page := ui.page_index
	assert(last_page == floori(float(count) / UI.LEVELS_PER_PAGE))
	if last_page > 0:
		_tap(Vector2(54, 360))
		await process_frame
		assert(ui.page_index == last_page - 1)
		_tap(Vector2(1226, 360))
		await process_frame
		assert(ui.page_index == last_page)
	var slot := count % UI.LEVELS_PER_PAGE
	_tap(Vector2(254 + (slot % 5) * 193, 201 + floori(slot / 5.0) * 128))
	await process_frame
	assert(field.level == count + 1 and field.remaining == 45)
	field._process(0.2)
	assert(field.fruits.size() == 4)
	field._process(0.8)
	assert(field.fruits.size() == 5)
	field._process(0.65)
	assert(ui.page == UI.Page.RESULT and ui.rating == 0 and field.misses == 2)


func _test_party() -> void:
	ui._start(1)
	for attempt in 100:
		field.start(1, 0)
		field._process(0.2)
		if field.fruits.size() == 2:
			break
	assert(field.fruits.size() == 2)
	field._process(0.65)
	var expected_score := 0
	for fruit in field.fruits.duplicate():
		expected_score += fruit.data.score
		_swipe(fruit.pos)
	assert(field.party_left == 5 and field.score == expected_score)
	var frozen := field.elapsed
	ui._pause()
	field._process(2.0)
	assert(field.party_left == 5)
	ui._resume()
	var launches: Array[int] = []
	for frame in 300:
		field._process(1.0 / 60)
		for fruit in field.fruits.duplicate():
			assert(fruit.party_bonus and fruit.data.effect == "normal")
			if fruit.age == 0.0:
				launches.append(frame)
			if field.cut == 2 and fruit.age >= 0.5:
				expected_score += fruit.data.score
				_swipe(fruit.pos)
	assert(launches.size() == 7 and absf((launches[1] - launches[0]) / 60.0 - 0.8185) < 0.017)
	assert(field.party_left == 0 and field.elapsed == frozen)
	assert(field.score == expected_score and field.misses == 0)
	for frame in 135:
		field._process(1.0 / 60)
	assert(is_equal_approx(field.elapsed, frozen + 2.25) and field.misses == 0)
	for fruit in field.fruits:
		assert(not fruit.party_bonus)


func _play(miss_count: int, hit_bomb := false) -> void:
	var skip := miss_count - int(hit_bomb)
	var ignored: Array[Playfield.Fruit] = []
	var longest_party := 0
	for source in ui.catalog.rare:
		longest_party = maxi(longest_party, source.duration)
	var max_waves := ceili(field.rules.duration / field.rules.spawn_interval)
	var max_seconds := field.rules.duration + max_waves * longest_party
	for frame in range((max_seconds + 1) * 60):
		if not field.active:
			break
		field._process(1.0 / 60)
		for i in range(ignored.size() - 1, -1, -1):
			if not field.fruits.has(ignored[i]) or ignored[i].age < 0.45:
				ignored.remove_at(i)
		for fruit in field.fruits.duplicate():
			if not field.active or fruit.age < 0.45 or ignored.has(fruit):
				continue
			if fruit.data == field.catalog.bomb:
				if hit_bomb:
					var before := field.cut
					_swipe(fruit.pos, miss_count == 3)
					assert(field.cut == before and field.misses == miss_count)
					hit_bomb = false
			elif fruit.data.effect == "party" and (hit_bomb or skip > 0 or not ignored.is_empty()):
				continue
			elif skip > 0 and not fruit.party_bonus:
				ignored.append(fruit)
				skip -= 1
			else:
				if field.fruits.any(func(other):
					return (other.data == field.catalog.bomb or ignored.has(other)) and other.pos.distance_to(fruit.pos) < 140
				):
					continue
				var before := field.score
				_swipe(fruit.pos)
				assert(not field.fruits.has(fruit))
				assert(field.score >= before + fruit.data.score)
				if fruit.data.effect == "normal":
					sliced_fruits[fruit.data.texture] = fruit.data.juice
	assert(ui.page == UI.Page.RESULT, "Level %d did not finish within %d seconds" % [field.level, max_seconds + 1])
	assert(not hit_bomb and field.misses == miss_count, "Level %d: expected %d misses, got %d" % [field.level, miss_count, field.misses])


func _tap(local: Vector2) -> void:
	var pos := root.get_final_transform() * (ui.global_transform * local)
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = pos
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _swipe(pos: Vector2, release_only := false) -> void:
	var event := InputEventScreenTouch.new()
	event.pressed = true
	event.position = pos - Vector2(80, 0)
	root.push_input(event, true)
	if not release_only:
		var drag := InputEventScreenDrag.new()
		drag.position = pos + Vector2(80, 0)
		root.push_input(drag, true)
	event.pressed = false
	event.position = pos + Vector2(80, 0)
	root.push_input(event, true)
