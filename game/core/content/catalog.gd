extends RefCounted
## Read-only view over the version-checked build resource (not a mod loader).
## Construct once per context. Every returned collection is a detached copy.
const BUNDLE = preload("res://core/content/catalog_v1.json")
const GROUPS := ["effects", "enemies", "skills"]

var _records: Dictionary = {}
var _ids: Dictionary = {}

func _init() -> void:
	var doc: Dictionary = BUNDLE.data
	for group: String in GROUPS:
		var records := {}
		var keys: Array[String] = []
		for row: Dictionary in doc[group]:
			var entry := row.duplicate(true)
			# Godot's JSON parser represents numbers as floats. Validation proved
			# that every numeric field in this v1 vocabulary is a small integer.
			for key: String in entry:
				if typeof(entry[key]) == TYPE_FLOAT:
					entry[key] = int(entry[key])
			keys.append(entry.id)
			records[entry.id] = entry
		_ids[group] = keys
		_records[group] = records

func ids(group: String) -> Array:
	return _ids.get(group, []).duplicate()

func record(group: String, id: String) -> Dictionary:
	return _records.get(group, {}).get(id, {}).duplicate(true)
