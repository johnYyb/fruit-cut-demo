extends RefCounted

const Catalog = preload("res://config/catalog.gd")

var coins := 0
var stars := PackedInt32Array()
var owned := PackedInt32Array([0])
var blade := 0
var save_error := OK
var _path: String
var _catalog: Catalog


func _init(catalog: Catalog, path := "user://orchard.cfg") -> void:
	_catalog = catalog
	_path = path
	stars.resize(catalog.levels.size())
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
	stars.resize(catalog.levels.size())
	owned = config.get_value("game", "owned", owned)
	blade = config.get_value("game", "blade", 0)
	if not owned.has(blade) or blade < 0 or blade >= catalog.blades.size():
		blade = 0


func unlocked() -> int:
	var first_empty := stars.find(0)
	return stars.size() if first_empty == -1 else first_empty + 1


func complete(level: int, rating: int) -> int:
	assert(level >= 1 and level <= unlocked() and rating in [1, 2, 3])
	stars[level - 1] = maxi(stars[level - 1], rating)
	var reward := rating * 10
	coins += reward
	_save()
	return reward


func equip(index: int) -> bool:
	if not owned.has(index):
		var price := _catalog.blades[index].price
		if coins < price:
			return false
		coins -= price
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
