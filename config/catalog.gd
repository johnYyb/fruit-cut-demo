extends RefCounted

const LEVELS := preload("res://config/levels.json")
const FRUITS := preload("res://config/fruits.json")
const BLADES := preload("res://config/blades.json")

class Level:
	var duration: int
	var spawn_interval: float
	var flight: float
	var waves := PackedInt32Array()
	var bomb_interval: int
	var rare_probability: float
	var max_misses: int

	func count_for_wave(wave: int) -> int:
		return waves[(wave - 1) % waves.size()]


class Fruit:
	var name: String
	var texture: Texture2D
	var juice: Color
	var score: int
	var seeds: bool
	var effect: String
	var duration: int
	var miss_penalty: bool


class Blade:
	var name: String
	var price: int
	var style: String
	var color: Color


var levels: Array[Level] = []
var fruits: Array[Fruit] = []
var rare: Array[Fruit] = []
var bomb: Fruit
var blades: Array[Blade] = []
var error := ""


func _init() -> void:
	for source in [LEVELS, FRUITS, BLADES]:
		if not source.data is Array or source.data.is_empty():
			error = "%s 需要非空数组" % source.resource_path
			break
		for i in source.data.size():
			var row: Variant = source.data[i]
			if not row is Dictionary:
				error = "需要 JSON 对象"
			elif source == LEVELS:
				error = _add_level(row)
			elif source == FRUITS:
				error = _add_fruit(row)
			else:
				error = _add_blade(row)
			if not error.is_empty():
				error = "%s 第 %d 项：%s" % [source.resource_path, i + 1, error]
				break
		if not error.is_empty():
			break
	if error.is_empty() and (fruits.is_empty() or rare.is_empty() or bomb == null):
		error = "fruits.json 需要普通水果、派对水果和炸弹"
	if not error.is_empty():
		push_error(error)


static func _number(value: Variant, minimum: float) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= minimum


static func _integer(value: Variant, minimum: int) -> bool:
	return _number(value, minimum) and value == floorf(value)


static func _text(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()


func _add_level(row: Dictionary) -> String:
	if row.get("level") != levels.size() + 1:
		return "level 必须从 1 连续递增"
	if not _integer(row.get("duration"), 1) or not _number(row.get("flight"), 0.13) or row.flight > row.duration - 0.2:
		return "关卡时长 duration 或飞行时间 flight 无效"
	if not _number(row.get("spawn_interval"), 0.1):
		return "spawn_interval 不能小于 0.1 秒"
	if not _integer(row.get("bomb_interval"), 0) or not _integer(row.get("max_misses"), 1):
		return "bomb_interval 应为非负整数，max_misses 应为正整数"
	if not _number(row.get("rare_probability"), 0) or row.rare_probability > 1:
		return "rare_probability 必须在 0 到 1 之间"
	if not row.get("waves") is Array or row.waves.is_empty():
		return "waves 需要至少一波水果"
	var level := Level.new()
	for count in row.waves:
		if not _integer(count, 1):
			return "waves 中的水果数量必须为正整数"
		level.waves.append(int(count))
	level.duration = int(row.duration)
	level.spawn_interval = row.spawn_interval
	level.flight = row.flight
	level.bomb_interval = int(row.bomb_interval)
	level.rare_probability = row.rare_probability
	level.max_misses = int(row.max_misses)
	levels.append(level)
	return ""


func _add_fruit(row: Dictionary) -> String:
	if not _text(row.get("name")) or not _text(row.get("texture")):
		return "缺少 name 或 texture"
	var fruit := Fruit.new()
	fruit.name = row.name
	fruit.texture = load(row.texture) as Texture2D
	if fruit.texture == null:
		return "无法加载图片 %s" % row.texture
	if row.get("effect", "normal") not in ["normal", "party", "bomb"]:
		return "未知水果效果 effect"
	fruit.effect = row.get("effect", "normal")
	if fruit.effect == "bomb":
		if bomb != null:
			return "只能配置一种炸弹"
		bomb = fruit
		return ""
	if not _text(row.get("juice")) or not Color.html_is_valid(row.juice) or not _integer(row.get("score"), 0):
		return "juice 需要十六进制颜色，score 需要非负整数"
	if not row.get("seeds", false) is bool or not row.get("miss_penalty", true) is bool:
		return "seeds 和 miss_penalty 必须为布尔值"
	fruit.juice = Color.html(row.juice)
	fruit.score = int(row.score)
	fruit.seeds = row.get("seeds", false)
	fruit.miss_penalty = row.get("miss_penalty", fruit.effect == "normal")
	if fruit.effect == "party":
		if not _integer(row.get("duration"), 1):
			return "派对时间 duration 必须为正整数"
		fruit.duration = int(row.duration)
		rare.append(fruit)
	else:
		fruits.append(fruit)
	return ""


func _add_blade(row: Dictionary) -> String:
	if row.get("id") != blades.size():
		return "刀光 id 必须从 0 连续递增"
	if not _text(row.get("name")) or not _integer(row.get("price"), 0) or (blades.is_empty() and row.price != 0):
		return "刀光需要名称和非负整数价格，初始刀光必须免费"
	if row.get("style") not in ["plain", "blossom", "flame", "rainbow"]:
		return "未知刀光样式 style"
	if not _text(row.get("color")) or not Color.html_is_valid(row.color):
		return "color 需要十六进制颜色"
	var blade := Blade.new()
	blade.name = row.name
	blade.price = int(row.price)
	blade.style = row.style
	blade.color = Color.html(row.color)
	blades.append(blade)
	return ""
