extends RefCounted
## Quarry glass: slate, copper seams, a cool high-contrast focus and warm ink.
## All marks below are original 12×12 bitmaps, not screenshots or external art.
const BG := Color("#121821")
const PLATE := Color("#202b38")
const DEEP := Color("#151e2a")
const EDGE := Color("#405160")
const INK := Color("#f3eee1")
const SOFT := Color("#afc1cb")
const AMBER := Color("#ffbf68")
const ICE := Color("#79e7dc")
const EMBER := Color("#ef765e")
const MARKS := {
	"light":["..........ow",".........oww","........owwo",".......owwo.","......owwo..",".....owwo...","..o.owwo....","..waooo.....","...awo......","..aw.wo.....",".ao...o.....","oo.........."],
	"pulse":[".........oo.","........oaw.",".......oaww.","......oaww..",".....oiww...","....oiww....","...oiww.....","..oiww......",".oiww.......","owwo........","o...........","............"],
	"fan":["oo........oo","oao......oao","owao....oawo",".owao..oawo.","..owaooawo..","...owaiwo...","....oaoo....",".....oo.....",".....ii.....","....oiio....",".....oo.....","............"],
	"dash":["......oo....","....ooii....","...oiiwwo...","..ooiiwwo...",".....oiioo..","oo..oiioo...","iiooiio...oo","..oiwo..ooii",".oiwo..oiio.","oio...oio...","o.....oo....","............"],
	"guard":["....oooo....","..ooaiiaoo..",".oaiiwwiiao.",".oaiiwwiiao.",".oaiiwwiiao.",".oaiiwwiiao.","..oaiwwiao..","..oaiwwiao..","...oaiiao...","....oaao....",".....oo.....","............"],
	"mine":["....oo......","....owo.....",".....oao.oo.","..o...oaoao.",".oao..oaoo..","..oaoaaaaao.","...oawwwwao.","...oaawwaao.","..oaaoaaoaao",".oao.oao.oao","oo...oo...oo","............"],
	"heart":["............",".ooo...ooo..","oaaao.oaaao.","oaawaoaawao.","oaaawawaaao.","oaaaaaaaaao.",".oaaaaaaao..","..oaaaaao...","...oaaao....","....oao.....",".....o......","............"],
	"camp":[".....oo.....",".....oa.....","....ooao....","....oiao....","...oiiwao...","...oiwwao...","..oiwwaiao..",".oiwwa..iao.","oiwwao..oiao","ooaao....ooo","............","............"],
	"path":["........ooo.",".......oaao.","......oaao..",".oooooaoo...",".oiiiio.....","..ooio......","....io......","...oio......","..oiio......",".oiio.......","oio.........","oo.........."],
	"relic":[".....oo.....","....oaao....","...oawaio...","..oawwiiao..",".oawwwiiiao.","oawwwwiiiiao",".oaawwiiiao.","..oaaawiao..","...oaaiao...","....oaao....",".....oo.....","............"],
	"latch":["....oooo....","...oaiiao...","...oi..io...","...oi..io...","..oooooooo..","..oaiiiiao..","..oaiwwiao..","..oaiwwiao..","..oaiiiiao..","..oaaaaaao..","..oooooooo..","............"],
	"pause":["............","..ooo..ooo..","..owo..owo..","..owo..owo..","..owo..owo..","..owo..owo..","..owo..owo..","..owo..owo..","..owo..owo..","..ooo..ooo..","............","............"],
}
static var _icons := {}
static func icon(id: String) -> Texture2D:
	if _icons.has(id): return _icons[id]
	var pattern: Array = MARKS.get(id, MARKS.relic)
	var image := Image.create_empty(12,12,false,Image.FORMAT_RGBA8)
	var pixels := {"o":Color("#101823"),"w":INK,"a":AMBER,"i":ICE}
	if id == "heart": pixels.a = EMBER
	for y in pattern.size():
		var line: String = pattern[y]
		for x in mini(line.length(),12):
			if pixels.has(line[x]): image.set_pixel(x,y,pixels[line[x]])
	var value := ImageTexture.create_from_image(image)
	_icons[id] = value
	return value

static func glyph(id: String, edge := 30) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = icon(id)
	rect.set_meta("quarry_mark", id)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.custom_minimum_size = Vector2(edge,edge)
	return rect

static func frame(fill: Color, outline: Color, weight := 1, horizontal := 10, vertical := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = outline
	s.set_border_width_all(weight)
	s.content_margin_left=horizontal
	s.content_margin_right=horizontal
	s.content_margin_top=vertical
	s.content_margin_bottom=vertical
	return s

static func box(fill := PLATE, outline := EDGE, x := 10, y := 6) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",frame(fill,outline,1,x,y))
	return panel

static func label(value: String, sz: int, color := INK) -> Label:
	var l := Label.new()
	l.text=value
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size",sz)
	l.add_theme_color_override("font_color",color)
	return l

static func button(b: Button, accent := false) -> void:
	b.add_theme_font_size_override("font_size",16)
	for c in ["font_color","font_focus_color","font_hover_color","font_pressed_color"]:
		b.add_theme_color_override(c,INK)
	b.add_theme_color_override("font_disabled_color",SOFT)
	var normal := frame(PLATE,EDGE,1,11,6)
	normal.border_width_left=3
	normal.border_color=AMBER if accent else EDGE
	b.add_theme_stylebox_override("normal",normal)
	b.add_theme_stylebox_override("disabled",frame(DEEP,EDGE,1,11,6))
	b.add_theme_stylebox_override("hover",frame(Color("#304550"),ICE,1,11,6))
	b.add_theme_stylebox_override("pressed",frame(Color("#4b4236"),AMBER,2,11,6))
	var focus:=frame(Color.TRANSPARENT,ICE,2,11,6)
	focus.draw_center=false
	b.add_theme_stylebox_override("focus",focus)
	b.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST

static func meter(bar: ProgressBar, tint: Color, height := 9) -> void:
	bar.show_percentage=false
	bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size.y=height
	bar.add_theme_stylebox_override("background",frame(BG,EDGE,1,0,0))
	bar.add_theme_stylebox_override("fill",frame(tint,tint.lightened(0.17),1,0,0))
