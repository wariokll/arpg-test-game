extends RefCounted
## Packaged fixture; data/items/catalog_v1.json is the authoritative source.
const BUNDLE := preload("res://core/items/catalog_v1.json")

static func copy_v1() -> Dictionary:
	return BUNDLE.data.duplicate(true)
