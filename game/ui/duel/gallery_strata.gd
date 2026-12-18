extends RefCounted
## Low, non-colliding relief on the ordinary Gallery floor.
## Rows are original native texels, not a resampled sprite.
const PREFIX:="set_gallery_strata_"
const ANCHOR:=Vector2(660,-440)
const PIVOT:=Vector2(34,27)
const SCALE:=2.0
const MASK:=[
	"........................................................",
	"........................................................",
	"........................................................",
	"........................................................",
	"..........................ooo.....ooo...................",
	".........................oooooooobbbooo.................",
	"........................ooobbbbbbbbbbooo................",
	"................oooobbooobbbbbbbbssbbbbooo..............",
	"...............oooobbbbbssssbbbssssccbbbooooo...........",
	"..............oooobbbssssscccssscccccccbbbbooooo........",
	"......ooooooooobbbsccccccccccccccccccccccssbbboooo......",
	".....ooooooobbbscccccccsssccccccccodccccccccsssbboo.....",
	"....oooooobbbsssssssscccccssssccoocsssssccccgsssbboo....",
	"...oooobbbssssssssssssssssssssssssssssssvvvssssssbboo...",
	"..ooobbbsccssgssssssssssssssssssssssvvvvssgggsbcbbbboo..",
	".ooodbbbssssssgsssssssssssssssssvvsvggggggggbbbbbbddooo.",
	"..ooodbbbggssbbbbsssssssssssvvvvgggggbbbbbbbbddbbbbooo..",
	"..oooddbbbbbgggvvbbssssgvvvvgggggggdddddddddbbbbbboooo..",
	"...ooodddddddddggvvvvvvggggbbbbbbddbbbbbbbbbbssssooooo..",
	"....oooodddddddddddbbbbbbbbbbbbbbbbbbbbbbbbssssdooooo...",
	"........ooodddddddddddddbbbbbbbbbbbbbbbssssssooooooo....",
	".............oodddddddddddbbbbbbbbddssssssooooooo.......",
	"..............ooooooddddddddddoddddddddoooooooo.........",
	"................oooooooooddddddddooooooooooo............",
	"....................ooooooooooooooooooooo...............",
	".........................ooooooooooooo..................",
	"........................................................",
	"........................................................"
]
const TONES:={
	"o":Color("#182a34"),"d":Color("#283f4b"),"b":Color("#324e5d"),
	"s":Color("#3d626e"),"c":Color("#4c737d"),"g":Color("#375963"),
	"v":Color("#6b8f91"),
}
const DUST:=[
	[],
	[Vector2i(16,6),Vector2i(19,5),Vector2i(23,3)],
	[Vector2i(14,5),Vector2i(17,4),Vector2i(21,2)],
	[Vector2i(12,4),Vector2i(16,3)],
]

static func cel(snapshot:Dictionary,reduced:bool)->int:
	if reduced or snapshot.get("outcome")!="running" or snapshot.get("phase")!="approach":return 0
	var tick:int=snapshot.get("tick",0)
	if tick<1 or tick>17:return 0
	return 1 if tick<=6 else (2 if tick<=12 else 3)

static func make(frame:int)->ImageTexture:
	var pixels:=Image.create_empty(56,28,false,Image.FORMAT_RGBA8)
	for y:int in range(MASK.size()):
		var row:String=MASK[y]
		for x:int in range(row.length()):
			var c:=row.substr(x,1)
			if c!=".":pixels.set_pixel(x,y,TONES[c])
	for position:Vector2i in DUST[frame]:
		pixels.set_pixelv(position,Color("#4b6a72"))
	return ImageTexture.create_from_image(pixels)
