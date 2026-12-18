extends RefCounted
## Authored 72px cel: a slate edge closes over a recessed shoulder plate.
## No pixels are added outside the source alpha or ink silhouette.
const BASE:=preload("res://art/pixel_quarry/characters/heart_phase2_attack.png")
const KEY:="heart_phase2_lunge_fold"
const INK:=Color("#101825")
const SLATE:=Color("#53677b")
# y, first column, fold crease, first excluded column. Endpoints are discrete.
const ROWS:=[
	[9,17,19,21],[10,18,20,22],[11,18,21,24],[12,19,22,25],
	[13,19,23,26],[14,20,24,27],[15,21,24,28],[16,21,25,29],
	[17,22,26,29],[18,23,27,29],[19,24,28,30],[20,25,28,30],
]

static func make()->ImageTexture:
	var original:=BASE.get_image()
	if original==null or original.get_size()!=Vector2i(72,72):return null
	var img:Image=original.duplicate() # Imported images may be shared.
	if img.is_compressed() and img.decompress()!=OK:return null
	img.convert(Image.FORMAT_RGBA8)
	if img.has_mipmaps():img.clear_mipmaps()
	for row:Array in ROWS:
		var y:int=row[0]
		for x:int in range(row[1],row[3]):
			var pixel:=img.get_pixel(x,y)
			if pixel.a==1.0 and pixel.to_rgba32()!=INK.to_rgba32():
				img.set_pixel(x,y,SLATE if x<row[2] else INK)
	return ImageTexture.create_from_image(img)
