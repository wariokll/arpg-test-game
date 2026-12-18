extends RefCounted
## Original pixel cels for the Heart's closing chest plates. The records are
## [row, column, count, palette] runs on the existing 72px wind-up texture.
const BASE:=preload("res://art/pixel_quarry/characters/heart_phase1_windup.png")
const PAL:=["101825","2f4157","53677b","28666e"]
const A:="HiYBAR4wAQEfJAICHyYBAR8vAgEgIQEBICICAiAkAQEgJQEAIC8CASEgAQEhIQECISICASEkAQAhJQEBIS8CASIeAQEiHwICIiEDASIkAQAiLwIBIx0BASMeAQIjHwQBIyMBACMuAgEkHQECJB4DASQhAgAkLQEBJC4CAiUcAwElHwIAJSEBASUtAQIlLgEBJh4BACYsAQE="
const B:="HSsBAR4nAgEeKQMCHiwBAB4wAQEfIwIBHyUEAh8pAgEfKwEAHy8CASAiAQEgIwICICUGASArAQAgLwIBISACASEiAQIhIwcBISoBACEvAQEhMAEDIh8BASIgAgIiIgcBIikBACIuAQEiLwEDIjABASMdAgEjHwECIyAIASMoAQAjLgEBIy8BAyQdAQEkHgECJB8IASQnAQAkLAIBJC4BAyQvAQIlHAoBJSYBACUrAQElLAIDJS4BAiYcCAEmJAIAJikCASYrAQMmLAECJi0BAScdBQEnIgIAJyQBAScoAQEnKQICJysCASgeAwEoIQEAKCIBASgnAQEoKAECKCkDASkhAQEpKAEB"
static func make(late:bool)->ImageTexture:
	var original:=BASE.get_image()
	if original==null or original.get_size()!=Vector2i(72,72):return null
	var img:Image=original.duplicate()
	if img.is_compressed() and img.decompress()!=OK:return null
	img.convert(Image.FORMAT_RGBA8)
	if img.has_mipmaps():img.clear_mipmaps()
	var rows:=Marshalls.base64_to_raw(B if late else A)
	if rows.size()!=(264 if late else 152):return null
	for i:int in range(0,rows.size(),4):
		var y:int=rows[i]
		var x:int=rows[i+1]
		var n:int=rows[i+2]
		var shade:int=rows[i+3]
		if y<29 or y>41 or x<28 or x+n>49 or n<=0 or shade>=PAL.size():return null
		for u:int in range(x,x+n):
			if img.get_pixel(u,y).a!=1.0:return null
		img.fill_rect(Rect2i(x,y,n,1),Color.html(PAL[shade]))
	return ImageTexture.create_from_image(img)
