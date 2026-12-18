extends RefCounted

const LEVEL_COUNT := 20
const BLADES := ["薄荷微风", "落樱花雨", "烈焰流星", "彩虹极光"]
const PRICES := [0, 50, 120, 240]

var coins := 0
var stars := PackedInt32Array()
var owned := PackedInt32Array([0])
var blade := 0
var save_error := OK
var _path: String


func _init(path := "user://orchard.cfg") -> void:
	_path = path
	stars.resize(LEVEL_COUNT)
	var config := ConfigFile.new()
	var error := config.load(_path)
	if error == ERR_FILE_NOT_FOUND:
		return
	if error != OK:
		save_error = error
		push_error("读取进度失败：%s" % error_string(error))
		return
	coins = maxi(0, config.get_value("game", "coins", 0))
	stars = config.get_value("game", "stars", stars)
	stars.resize(LEVEL_COUNT)
	owned = config.get_value("game", "owned", owned)
	blade = config.get_value("game", "blade", 0)
	if not owned.has(blade) or blade < 0 or blade >= BLADES.size():
		blade = 0


func unlocked() -> int:
	var first_empty := stars.find(0)
	return LEVEL_COUNT if first_empty == -1 else first_empty + 1


func complete(level: int, rating: int) -> int:
	assert(level >= 1 and level <= unlocked() and rating in [1, 2, 3])
	stars[level - 1] = maxi(stars[level - 1], rating)
	var reward := rating * 10
	coins += reward
	_save()
	return reward


func equip(index: int) -> bool:
	if not owned.has(index):
		if coins < PRICES[index]:
			return false
		coins -= PRICES[index]
		owned.append(index)
	blade = index
	_save()
	return true


func _save() -> void:
	var config := ConfigFile.new()
	config.set_value("game", "coins", coins)
	config.set_value("game", "stars", stars)
	config.set_value("game", "owned", owned)
	config.set_value("game", "blade", blade)
	save_error = config.save(_path)
	if save_error != OK:
		push_error("保存进度失败：%s" % error_string(save_error))
