class_name GladeJournal
extends RefCounted

const VERSION := 1
var directory := "user://"
var revision := 0

func read(kind: String) -> Dictionary:
	var best: Dictionary = {}
	for slot in range(2):
		var file := FileAccess.open(directory.path_join("%s-%d.json" % [kind, slot]), FileAccess.READ)
		if file == null:
			continue
		var parser := JSON.new()
		if parser.parse(file.get_as_text()) != OK:
			continue
		var data: Variant = parser.data
		if data is Dictionary and data.get("version") == VERSION and data.get("revision", -1) > best.get("revision", -1):
			best = data
	revision = int(best.get("revision", 0))
	return best

func write(kind: String, data: Dictionary) -> bool:
	var next := revision + 1
	var saved := data.duplicate()
	saved["version"] = VERSION
	saved["revision"] = next
	var file := FileAccess.open(directory.path_join("%s-%d.json" % [kind, next % 2]), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(saved))
	file.flush()
	if file.get_error() != OK:
		return false
	revision = next
	return true
