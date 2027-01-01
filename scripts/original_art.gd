## The Original graphics (Configure → Screen): the battlefield drawn from the 1996 game's own shapes and pictures. Both
## are read from the player's own copy, which `OriginalImport` keeps them from (art/ART.CAR and art/RFIRE.BIN); nothing
## of them ships with Open Fire. The rules, the map and what a round hits are the same in either look, so each player
## has their own, online too.
##
## The world is the same size in both (8 px to a world unit), so a shape stands where Open Fire's own model would:
## `Models` hands out these meshes while the Original graphics are `in_use`, `TerrainView` lays `OriginalGround` for the
## land and the sea, `OriginalVehicle` moves a vehicle's parts, `OriginalSprites` has what is little more than a picture
## (soldiers, rounds, mines, the flag, drones, the submarine) and `OriginalFx` plays the explosions. `OriginalPool` is
## the motor pool, a flat picture on the screen.
##
## Shapes: `OriginalShapes`; x east, y south, z up, in px. A face is a quad with a whole picture (a "cel" of ART.CAR)
## stretched over it. Pictures stay palette entries on one sheet (`shaders/original_art.gdshader`), so a team colour the
## original never had is only another row of the palette (`_palette_image`).
class_name OriginalArt
extends RefCounted

const SETTING := "graphics"
const OPEN_FIRE := "openfire"
const ORIGINAL := "original"
## Where `OriginalImport` keeps the two files, under `GamePaths.media()`.
const CAR_FILE := "art/ART.CAR"
const BIN_FILE := "art/RFIRE.BIN"

## px to world units.
const PX := 1.0 / MapWorld.PX_PER_WORLD
const SHEET_WIDTH := 2048
## Larger entries aren't pictures (the last ones of the table hold other data).
const MAX_CEL := 160
const CELS := 2419
## Type 13 cels are shadow masks: spans per row, no pixels (`MASK_MARK` at +48 of the entry).
const MASK_MARK: Array[int] = [0xFF, 0xFF, 0xFF, 0xFF, 0x0D, 0, 0, 0]
## A palette entry that isn't clear, which stands for a mask's filled texels.
const MASK_ENTRY := 10
## White pictures the original draws as a darkening though their faces lack the shadow flag: the wrecks' scorch marks.
const SCORCHES: Array[int] = [274, 412]
const FACE_TEAM := 0x8
const FACE_SHADOW := 0x10
const FACE_PIECE := 0x300
## The ground's pictures are cels 0–111, one per ground class.
const GROUND_CLASSES := 112
const DEEP_WATER := 2
const SHALLOW_WATER := 1
## The bunker's pad with its hatch open: a clear middle in the striped frame.
const PIT := 92

## The palette entries of the green team's ramp: nothing else on the battlefield uses them, so other team colours are
## the green pictures with these repainted. GREEN_BODY is the shade `TeamPalette.body` gives for green.
const GREEN_RAMP: Array[int] = [79, 89, 98, 170, 171, 172, 173, 174, 175, 177, 178, 179, 180, 181, 182, 183, 184, 185]
const GREEN_BODY := 180
## The flags have three shades of their own: the cloth's (105), its light and its dark.
const FLAG_SHADES: Array[int] = [104, 105, 113]
const FLAG_CLOTH := 105
## The motor pool's pictures of the vehicles (`OriginalPool`) have two more greens, which other things on the battlefield
## use as well.
const POOL_RAMP: Array[int] = [90, 176, 178, 180, 181, 182, 183]
const SKULL_CEL := 2126
const SKULL_FRAMES := 7

## `sub_402B80`: a house or factory shows other pictures from cell to cell, by the cell's die (`MapWorld.cell_die`): one
## of three roofs (face 4), a door on its front and windows on its other walls (faces 1–3: west, east and south), and a
## torn wall toward a neighbour that lies in ruins (BNO_STD_DEST). First cels: roof, torn wall, two doors, two windows;
## the west wall's own lighting is 2 further on.
const HOUSE_DRAW := 0x402B80
const HOUSE_CELS := {"BNO_BLDG": [909, 931, 915, 927, 919, 923], "BNO_FACT": [938, 960, 944, 956, 948, 952]}
const HOUSE_ROOFS: Array[int] = [0, 0, 2, 2, 2, 4, 4, 4]
const HOUSE_SIDES: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]
const HOUSE_WEST := 2
const RUINS := "BNO_STD_DEST"
## `sub_4029E0`: a crushed bush's leaves (face 1) lie turned by as many quarters as the cell's die says.
const LEAVES_DRAW := 0x4029E0
## A gate's halves (`sub_437170`, `sub_4371E0`, `sub_437250`, `sub_4372C0`): as it opens, the four inner corners draw in
## along the wall and one face changes picture. Draw function → [axis, side, face].
const GATE_HALVES := {0x437170: [0, 1.0, 6], 0x4371E0: [0, -1.0, 6], 0x437250: [1, 1.0, 7], 0x4372C0: [1, -1.0, 7]}
const GATE_CORNERS: Array[int] = [9, 10, 13, 14]
const GATE_OPEN_CEL := 858

## `sub_4034B0`: the tank's barrel (turret vertices 15–21) about its pivot, and `sub_4035B0`: the ASV's launcher (hull
## vertices 44–51) about its own. Both tip up about it for a high shot.
const BARREL_PIVOT := Vector3(0, -5.25, 7)
const BARREL_FIRST := 15
const BARREL: Array[Vector3] = [Vector3(-2.2, -6.75, 0), Vector3(0, -6.75, 2), Vector3(2.2, -6.75, 0), Vector3(-1, -6.75, 1.6),
	Vector3(1, -6.75, 1.6), Vector3(1, -6.75, -0.5), Vector3(-1, -6.75, -0.5)]
const BARREL_FACES: Array[int] = [5, 6, 7]
const POD_PIVOT := Vector3(0, 6, 12)
const POD_FIRST := 44
const POD: Array[Vector3] = [Vector3(-3.75, -8.25, 0), Vector3(3.75, -8.25, 0), Vector3(3.75, 1.5, 0), Vector3(-3.75, 1.5, 0),
	Vector3(-3.75, -6, -1), Vector3(3.75, -6, -1), Vector3(3.75, 0, -1), Vector3(-3.75, 0, -1)]
const POD_FACE := 13
const POD_LOADED_CEL := 326
## `sub_403C40`: a helicopter with its rotor folded has its tail folded in too, 18 px, so that it fits the lift. The
## hull's vertices that move, and its shadow's.
const TAIL_FOLD := 18
const TAIL_VERTS: Array[int] = [28, 29, 22, 23, 24, 25, 37, 38]
const TAIL_SHADOW_VERTS: Array[int] = [2, 3]
## `sub_4036B0`: the jeep's wheels are faces 9 and 10, one cel per px driven east. With the floats out they swing under
## the hull: vertices 36–43, from `Models.FLOAT_STEPS`.
const JEEP_WHEEL_FACES: Array[int] = [9, 10]
const JEEP_WHEEL_CEL := 457
const JEEP_FLOAT_CEL := 2074
const JEEP_FLOAT_HALF := 12.0
## The wakes' first cels, and the floating jeep's, which goes all round it (`sub_403870`).
const FLOAT_WAKE_AROUND := 2038
const FLOAT_WAKE_BEHIND := 2056
const FLOAT_WAKE_REACH := 36.0
## The bunker's lift (`sub_437940`, `sub_437A10`): the deck, the hatch's halves (each about its own middle) and the
## striped lip over their north edge, as rectangles (x, y, width, height) px.
const DECK_RECT := Rect2(-16, -15, 32, 30)
const DECK_CEL := 829
const DOOR_RECT := Rect2(-8, -15, 16, 31)
const DOOR_CELS := [822, 824]
const LIP_RECT := Rect2(-16, -16, 32, 4)
const LIP_CEL := 831
## The light on the hatch while its player can go down (`sub_419E70`).
const LIGHT_CEL := 1778

## A face counts as this much nearer the camera (world units): more for each part and each face of a shape, so what lies
## flat on the ground or on another face comes out on top of it in the original's drawing order.
const LIFT := 0.04
const LIFT_PART := 0.02
const LIFT_FACE := 0.004
const LIFT_SHADOW := 0.07
## A gun's head lies lower than the top of the large tower it stands on, and is drawn after it.
const LIFT_TURRET := 1.2
## Shadows lie this high (px), whatever their faces say.
const SHADOW_Y := 0.4
## How finely a face that isn't a parallelogram is cut, so its picture bends the way the original stretches it.
const CUTS := 5

## Set for this run from the command line (`--graphics=<key>`): it takes the saved choice's place. "" for none.
static var forced := ""

static var _in_use := false
static var _loaded := false
static var _bin: OriginalShapes
static var _car := PackedByteArray()
static var _shapes := {}
static var _facts := {}
static var _heads := {}
static var _vehicles := {}
static var _tile_ground := PackedByteArray()
static var _rects := {}  # cel → its rectangle on the sheet
static var _masks := {}  # the cels drawn as shadows
static var _sheet: ImageTexture
static var _palette := PackedColorArray()
static var _palette_texture: ImageTexture
static var _material: ShaderMaterial
static var _shadow_material: ShaderMaterial
static var _light_material: ShaderMaterial
static var _fade_material: ShaderMaterial
static var _flash_material: ShaderMaterial
static var _pictures: Texture2DArray
static var _averages: ImageTexture
static var _cache := {}


# ── the setting ───────────────────────────────────────────────────────────────


## Whether a match is to be drawn in the Original graphics: picked, and the files for them are here.
static func wanted() -> bool:
	return picked() and available()


## Whether the player picked them (Configure → Screen, or `forced`).
static func picked() -> bool:
	return (forced if forced != "" else str(Progress.setting(SETTING, ORIGINAL if OS.has_feature("quest") else OPEN_FIRE))) == ORIGINAL


## Whether the copy in use has the two files. One read before there were Original graphics lacks them
## (`OriginalImport.fetch_art`).
static func available() -> bool:
	return FileAccess.file_exists(GamePaths.media().path_join(CAR_FILE)) and FileAccess.file_exists(GamePaths.media().path_join(BIN_FILE))


static func in_use() -> bool:
	return _in_use


## Switches the Original graphics on or off for everything built after this; meshes made for the other look are dropped.
## Files that aren't the original's leave them off. Returns whether they are on.
static func use(on: bool) -> bool:
	on = on and _load()
	if on != _in_use:
		_in_use = on
		Models.forget_meshes()
	return _in_use


## Reads the files if the next match needs them, without switching to them yet (`ShaderWarmup`). Whether it does, and
## they are in.
static func prepare() -> bool:
	return wanted() and _load()


## Drops the meshes made so far (`Models.forget_meshes`): the team colours changed, or the look.
static func forget_meshes() -> void:
	_cache.clear()
	if _loaded:
		_paint_teams()


## Reads the two files. False when they aren't there or aren't what they should be.
static func _load() -> bool:
	if _loaded:
		return true
	if not available():
		return false
	_car = FileAccess.get_file_as_bytes(GamePaths.media().path_join(CAR_FILE))
	_bin = OriginalShapes.new()
	if not fits(_car, FileAccess.get_file_as_bytes(GamePaths.media().path_join(BIN_FILE)), _bin):
		push_warning("The Original graphics need another version of ART.CAR and RFIRE.BIN than this copy's.")
		_car.clear()
		return false
	_shapes = _bin.buildings()
	_facts = _bin.building_facts()
	_heads = _bin.turret_heads()
	_vehicles = _bin.vehicles()
	_tile_ground = _bin.tile_grounds()
	_palette.clear()
	for i in 256:
		var p := ArtCar.PALETTE + i * 4
		_palette.append(Color.TRANSPARENT if _car[p + 3] == 1 else Color8(_car[p], _car[p + 1], _car[p + 2]))
	_build_sheet()
	_build_ground()
	_material = _new_material(preload("res://shaders/original_art.gdshader"))
	_shadow_material = _new_material(preload("res://shaders/original_shadow.gdshader"))
	_light_material = _new_material(preload("res://shaders/original_light.gdshader"))
	_fade_material = _new_material(preload("res://shaders/original_fade.gdshader"))
	_fade_material.render_priority = 1  # over the shadows
	_flash_material = _new_material(preload("res://shaders/original_flash.gdshader"))
	_flash_material.render_priority = 2
	_loaded = true
	_paint_teams()
	return true


## Whether these are the files the Original graphics read: the archive by its mark, the program by what its tables hold
## where one of the two known builds has them (`OriginalShapes.EUROPEAN`). `shapes` is left open on `bin`.
static func fits(car: PackedByteArray, bin: PackedByteArray, shapes: OriginalShapes = OriginalShapes.new()) -> bool:
	if car.size() < ArtCar.PALETTE + 1024 or car.slice(0, 4).get_string_from_ascii() != "CCBA" or not shapes.open(bin):
		return false
	var named := shapes.buildings()
	for n in ["BNO_FLAG", "BNO_PALM_1S", "BNO_GATE_H", "BNO_TOWER", "BNO_STD_DEST"]:
		if (named.get(n, []) as Array).is_empty():
			return false
	var vehicles := shapes.vehicles()
	for kind: String in OriginalShapes.VEHICLE_KINDS:
		if ((vehicles.get(kind, {}) as Dictionary).get("def82", []) as Array).is_empty():
			return false
	return not shapes.part_at(OriginalShapes.TANK_TURRET).is_empty()


# ── the pictures ──────────────────────────────────────────────────────────────


static func _new_material(shader: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("atlas", _sheet)
	return m


## Every picture on one sheet, each with its edge texels repeated round it (a face's edge can fall a hair outside).
static func _build_sheet() -> void:
	_rects.clear()
	_masks.clear()
	for cel in SCORCHES:
		_masks[cel] = true
	var sizes: Array[Vector3i] = []
	for cel in CELS:
		var e := ArtCar.ENTRY_TABLE + cel * ArtCar.ENTRY_SIZE
		var w := _car.decode_s32(e + 60)
		var h := _car.decode_s32(e + 64)
		if w > 0 and h > 0 and w <= MAX_CEL and h <= MAX_CEL and _car.decode_s32(e + 8) > 0:
			sizes.append(Vector3i(cel, w, h))
	sizes.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a.z > b.z if a.z != b.z else a.x < b.x)
	var at := Vector2i.ZERO
	var shelf := 0
	for s in sizes:
		if at.x + s.y + 2 > SHEET_WIDTH:
			at = Vector2i(0, at.y + shelf)
			shelf = 0
		_rects[s.x] = Rect2i(at.x + 1, at.y + 1, s.y, s.z)
		at.x += s.y + 2
		shelf = maxi(shelf, s.z + 2)
	var sheet := Image.create_empty(SHEET_WIDTH, at.y + shelf, false, Image.FORMAT_R8)
	for cel: int in _rects:
		var r: Rect2i = _rects[cel]
		var img := _cel_image(cel, r.size)
		if img == null:
			continue
		var p := r.position
		sheet.blit_rect(img, Rect2i(0, 0, r.size.x, 1), p - Vector2i(0, 1))
		sheet.blit_rect(img, Rect2i(0, r.size.y - 1, r.size.x, 1), p + Vector2i(0, r.size.y))
		sheet.blit_rect(img, Rect2i(0, 0, 1, r.size.y), p - Vector2i(1, 0))
		sheet.blit_rect(img, Rect2i(r.size.x - 1, 0, 1, r.size.y), p + Vector2i(r.size.x, 0))
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, r.size), p)
	_sheet = ImageTexture.create_from_image(sheet)


## A picture as palette entries, one byte a texel (null when the archive doesn't hold it).
static func _cel_image(cel: int, size: Vector2i) -> Image:
	var e := ArtCar.ENTRY_TABLE + cel * ArtCar.ENTRY_SIZE
	var at := _car.decode_s32(e + 8)
	var mask := true
	for i in MASK_MARK.size():
		mask = mask and _car[e + 48 + i] == MASK_MARK[i]
	if not mask:
		if at + size.x * size.y > _car.size():
			return null
		return Image.create_from_data(size.x, size.y, false, Image.FORMAT_R8, _car.slice(at, at + size.x * size.y))
	_masks[cel] = true
	var img := Image.create_empty(size.x, size.y, false, Image.FORMAT_R8)
	for y in size.y:
		# A row is pairs of (from, to) in 256ths of the width, 0 the end, 255 the right edge.
		if at + 2 * y + 2 > _car.size():
			break
		var cur := at + _car.decode_u16(at + 2 * y)
		var edges: Array[int] = []
		while cur < _car.size() and _car[cur] != 0:
			@warning_ignore("integer_division")
			edges.append(size.x if _car[cur] == 0xFF else _car[cur] * size.x / 256)
			cur += 1
		for i in range(0, edges.size() - 1, 2):
			img.fill_rect(Rect2i(edges[i], y, edges[i + 1] - edges[i], 1), Color8(MASK_ENTRY, 0, 0))
	return img


## The ground's pictures as layers by class, and each one's mean colour for far away.
static func _build_ground() -> void:
	var layers: Array[Image] = []
	var means := Image.create_empty(GROUND_CLASSES, 1, false, Image.FORMAT_RGBA8)
	for cel in GROUND_CLASSES:
		var img := _cel_image(cel, Vector2i(32, 32))
		layers.append(img)
		var data := img.get_data()
		var sum := Vector3.ZERO
		var n := 0
		for v in data:
			var c := _palette[v]
			if c.a > 0.0:
				sum += Vector3(c.r, c.g, c.b)
				n += 1
		sum /= maxf(n, 1.0)
		means.set_pixel(cel, 0, Color(sum.x, sum.y, sum.z))
	_pictures = Texture2DArray.new()
	_pictures.create_from_images(layers)
	_averages = ImageTexture.create_from_image(means)


## The palette: the original's own in row 0, then a row per team in which the green ramp is that team's colour.
static func _paint_teams() -> void:
	var img := Image.create_empty(256, 1 + RfmMap.MAX_SIDES, false, Image.FORMAT_RGBA8)
	for row in 1 + RfmMap.MAX_SIDES:
		for i in 256:
			img.set_pixel(i, row, _palette[i])
	for team in RfmMap.MAX_SIDES:
		for i in GREEN_RAMP:
			img.set_pixel(i, team + 1, _shade(TeamPalette.body(team), i, GREEN_BODY))
		for i in FLAG_SHADES:
			img.set_pixel(i, team + 1, _shade(TeamPalette.cloth(team), i, FLAG_CLOTH))
	if _palette_texture == null:
		_palette_texture = ImageTexture.create_from_image(img)
	else:
		_palette_texture.update(img)
	for m in [_material, _shadow_material, _light_material, _fade_material]:
		(m as ShaderMaterial).set_shader_parameter("palette", _palette_texture)


## `colour` as much lighter or darker as palette entry `entry` is than `base`.
static func _shade(colour: Color, entry: int, base: int) -> Color:
	var share := _palette[entry].get_luminance() / _palette[base].get_luminance()
	var c := Color(colour.r * share, colour.g * share, colour.b * share)
	# What would go past full goes to the other channels, so a highlight pales instead of stopping short.
	var over := maxf(maxf(c.r, c.g), c.b) - 1.0
	return c if over <= 0.0 else Color(minf(c.r + over, 1.0), minf(c.g + over, 1.0), minf(c.b + over, 1.0))


## How a team's faces are drawn: (what is added to their cel, palette row). The original has brown and green pictures;
## any other colour is the green ones on the team's own row.
static func team_look(team: int) -> Vector2i:
	team = clampi(team, 0, RfmMap.MAX_SIDES - 1)
	var preset: int = TeamPalette.index(team)
	return Vector2i(preset, 0) if preset < 2 else Vector2i(1, team + 1)


# ── pictures for the screen (`OriginalPool`) ──────────────────────────────────


## `cel` in its own colours.
static func picture(cel: int) -> Image:
	return _painted(cel, _palette)


## Seven brown skull frames, then seven green ones, from the imported PC artwork.
static func skull_picture(frame: int, team: int) -> Image:
	var look := team_look(team)
	var cel := SKULL_CEL + look.x * SKULL_FRAMES + frame
	if not _rects.has(cel):
		push_error("The imported PC artwork is missing death skull frame %d." % cel)
		return null
	var colours := _palette.duplicate()
	if look.y > 0:
		for i in GREEN_RAMP:
			colours[i] = _shade(TeamPalette.body(team), i, GREEN_BODY)
	return _painted(cel, colours)


## `cel`, a team's brown picture with the green one next, as `team`'s vehicle in the motor pool.
static func team_picture(cel: int, team: int) -> Image:
	var look := team_look(team)
	var colours := _palette.duplicate()
	if look.y > 0:
		for i in POOL_RAMP:
			colours[i] = _shade(TeamPalette.body(team), i, GREEN_BODY)
	return _painted(cel + look.x, colours)


## `cel` as light, to be added to what is under it: 3 of 255 more for each entry further on in the palette.
static func light_picture(cel: int) -> Image:
	var colours := PackedColorArray()
	for i in 256:
		var v := minf(3.0 * (i + 1) / 255.0, 1.0)
		colours.append(Color(v, v, v) if _palette[i].a > 0.0 else Color.TRANSPARENT)
	return _painted(cel, colours)


static func _painted(cel: int, colours: PackedColorArray) -> Image:
	var size: Vector2i = (_rects[cel] as Rect2i).size
	var entries := _cel_image(cel, size).get_data()
	var img := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for i in entries.size():
		@warning_ignore("integer_division")
		img.set_pixel(i % size.x, i / size.x, colours[entries[i]])
	return img


static func palette_texture() -> Texture2D:
	return _palette_texture


static func ground_pictures() -> Texture2DArray:
	return _pictures


static func ground_averages() -> Texture2D:
	return _averages


## A material that draws these meshes only inside the world rectangle `rect` (min x, min z, max x, max z): the bunker's
## shaft. Set `clip_rect` on it to move it.
static func clip_material(rect: Vector4 = Vector4.ZERO) -> ShaderMaterial:
	var m := _material.duplicate() as ShaderMaterial
	m.set_shader_parameter("clip_rect", rect)
	return m


# ── meshes ────────────────────────────────────────────────────────────────────


## One surface's arrays: the corners, the sheet's texels there, and (how much nearer it counts, palette row).
class Faces:
	var corners := PackedVector3Array()
	var texels := PackedVector2Array()
	var looks := PackedVector2Array()
	var colours := PackedColorArray()


## A mesh being put together: the faces with pictures, the shadows, which are blended over what is under them, and the
## faces that are fading away.
class Builder:
	var solid := Faces.new()
	var shadows := Faces.new()
	var fading := Faces.new()

	## `c`: the corners (px, z up) of the picture's top left, top right, bottom right and bottom left. `strength`: below 1
	## it fades.
	func face(c: Array[Vector3], cel: int, row: int, lift: float, shadow: bool, strength := 1.0) -> void:
		if not OriginalArt._rects.has(cel):
			return
		var r := Rect2(OriginalArt._rects[cel] as Rect2i)
		var into := shadows if shadow else (solid if strength >= 1.0 else fading)
		var flat := (c[0] + c[2]).distance_to(c[1] + c[3]) < 0.01
		var cuts := 1 if flat else CUTS
		var grid: Array[Vector3] = []
		for y in cuts + 1:
			for x in cuts + 1:
				var u := x / float(cuts)
				var v := y / float(cuts)
				var p := c[0].lerp(c[1], u).lerp(c[3].lerp(c[2], u), v)
				grid.append(Vector3(p.x, SHADOW_Y if shadow else p.z, p.y) * PX)
		for y in cuts:
			for x in cuts:
				for k: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
					var g := Vector2i(x, y) + k
					into.corners.append(grid[g.y * (cuts + 1) + g.x])
					into.texels.append(r.position + r.size * Vector2(g) / cuts)
					into.looks.append(Vector2(lift, row))
					into.colours.append(Color(1.0, 1.0, 1.0, strength))

	## A flat rectangle of the ground (px).
	func flat(rect: Rect2, cel: int, row: int, lift: float) -> void:
		face([Vector3(rect.position.x, rect.position.y, 0), Vector3(rect.end.x, rect.position.y, 0), Vector3(rect.end.x, rect.end.y, 0),
			Vector3(rect.position.x, rect.end.y, 0)], cel, row, lift, false)

	func commit() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		for s: Array in [[solid, OriginalArt._material], [shadows, OriginalArt._shadow_material], [fading, OriginalArt._fade_material]]:
			var from: Faces = s[0]
			if from.corners.is_empty():
				continue
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = from.corners
			arrays[Mesh.ARRAY_TEX_UV] = from.texels
			arrays[Mesh.ARRAY_TEX_UV2] = from.looks
			if from == fading:
				arrays[Mesh.ARRAY_COLOR] = from.colours
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, s[1])
		return mesh


## The mesh kept under `key`; `fill` puts it together the first time, in the `Builder` it is given.
static func made(key: String, fill: Callable) -> Mesh:
	if not _cache.has(key):
		var b := Builder.new()
		fill.call(b)
		_cache[key] = b.commit()
	return _cache[key]


## Adds a part to `b` in `team`'s colours. `order`: its place in its shape. `opts`, all optional: verts {index: corner}
## and cels {face: cel} to use instead, only [faces], at (px, instead of the part's own offset), variant (added to a team
## face's cel in place of the team's: 2 is the yellow of a vehicle just hit), leaves (quarter turns, `LEAVES_DRAW`), lift
## (nearer the camera by this much more).
static func add_part(b: Builder, part: Dictionary, team: int, order: int, opts := {}) -> void:
	var look := team_look(team)
	if opts.has("variant"):
		look = Vector2i(opts["variant"], 0)
	var offset: Vector3 = opts.get("at", part["offset"])
	var verts: Array = part["verts"]
	var moved: Dictionary = opts.get("verts", {})
	var cels: Dictionary = opts.get("cels", {})
	var faces: Array = part["faces"]
	for f in faces.size():
		if opts.has("only") and not f in opts["only"]:
			continue
		var fc: Dictionary = faces[f]
		var team_face: bool = int(fc["flags"]) & FACE_TEAM != 0
		var cel: int = int(cels.get(f, fc["cel"])) + (look.x if team_face else 0)
		var turn: int = opts.get("leaves", 0) if f == 1 and part["draw_fn"] == LEAVES_DRAW else 0
		var corners: Array[Vector3] = []
		for k in 4:
			var i: int = fc["quad"][(k + turn) % 4]
			corners.append((moved[i] if moved.has(i) else verts[i]) + offset)
		var shadow: bool = int(fc["flags"]) & FACE_SHADOW != 0 or _masks.has(cel)
		b.face(corners, cel, look.y if team_face else 0, opts.get("lift", 0.0) + (LIFT_SHADOW if shadow else LIFT) + LIFT_PART * order + LIFT_FACE * f, shadow)


## A part by its address in the American build (`OriginalShapes`).
static func shape_at(va: int) -> Dictionary:
	return _bin.part_at(va)


static func _shape(name: String) -> Array:
	return _shapes.get(name, _shapes.get(name + ".", []))


static func _fact(name: String, what: String) -> int:
	var facts: Dictionary = _facts.get(name, _facts.get(name + ".", {}))
	return facts.get(what, OriginalShapes.NO_GROUND if what == "ground" else 0)


# ── what stands on the map ────────────────────────────────────────────────────


## The name of the shape a tile shows at `stage`, "" for none. `ends`: a wall's broken ends (`MapWorld.wall_ends`).
static func shape_name(tile: Dictionary, stage: int, ends: int = 0) -> String:
	var intact := str(tile["shape"]) if tile.get("shape") != null else ""
	if intact.begins_with("BNO_BRIGE"):
		return ""  # a bridge is laid span by span (`bridge_deck`, `bridge_stub`)
	if tile.get("item") == "wall":
		if stage == MapWorld.Stage.DESTROYED:
			return ""  # only the rubble on the ground is left (`ground_class`)
		return intact if ends == 0 else "BNO_%sDMG_%s" % [["", "L", "R", "B"][ends & 3], intact.trim_prefix("BNO_").trim_suffix(".")]
	if stage == MapWorld.Stage.INTACT:
		return intact
	var after = tile.get("damagedShape" if stage == MapWorld.Stage.DAMAGED else "destroyedShape")
	return str(after) if after != null else intact


## The mesh of what stands on a cell (null for nothing). An intact gate's halves move (`gate`) and a tower's gun turns
## (`turret_head`), so neither is in it.
static func prop(w: MapWorld, col: int, row: int) -> Mesh:
	var tile := w.tile_info(col, row)
	var stage := w.cell_stage(col, row)
	var name := shape_name(tile, stage, w.wall_ends[w.idx(col, row)])
	if name == "" or (tile.get("item") == "gate" and stage != MapWorld.Stage.DESTROYED):
		return null
	var team := maxi(w.cell_owner(col, row), 0)
	var die := w.cell_die(col, row)
	var leaves := die & 3 if name.begins_with("BNO_DEST_BUSH") else 0
	var walls := _house_cels(w, col, row, name, die)
	var key := "%s|%d|%d|%s" % [name, team, leaves, walls.values()]
	if not _cache.has(key):
		var b := Builder.new()
		var parts := _shape(name)
		for i in parts.size():
			var part: Dictionary = parts[i]
			if part["va"] in OriginalShapes.TURRET_HEADS.values():
				continue
			add_part(b, part, team, i, {"leaves": leaves, "cels": walls if part["draw_fn"] == HOUSE_DRAW else {}})
		_cache[key] = b.commit()
	return _cache[key]


## The pictures a house's cell picks for its faces, {} for anything else (`HOUSE_CELS`).
static func _house_cels(w: MapWorld, col: int, row: int, name: String, die: int) -> Dictionary:
	if not HOUSE_CELS.has(name.left(8)):
		return {}
	var cels: Array = HOUSE_CELS[name.left(8)]
	var front: int = _shape(name)[0]["facing"]
	var out := {4: int(cels[0]) + HOUSE_ROOFS[die & 7]}
	for i in HOUSE_SIDES.size():
		var n := Vector2i(col, row) + HOUSE_SIDES[i]
		var side := i + 1
		var pick := 4 + int((die >> 5) & 3 == side)
		if in_ruins(w, n.x, n.y):
			pick = 1
		elif front == side:
			pick = 2 + int(die & 0x18 == 0x18)
		out[side] = int(cels[pick]) + (HOUSE_WEST if side == 1 else 0)
	return out


## Whether what stood on a cell is the original's plain ruins, which tear the walls of the houses beside it.
static func in_ruins(w: MapWorld, col: int, row: int) -> bool:
	return w.in_map(col, row) and w.cell_stage(col, row) == MapWorld.Stage.DESTROYED and shape_name(w.tile_info(col, row), MapWorld.Stage.DESTROYED) == RUINS


## A gate with its halves drawn in `open_px` of their 16 px (`GATE_HALVES`).
static func gate(shape: String, team: int, open_px: int) -> Mesh:
	var key := "gate|%s|%d|%d" % [shape, team, open_px]
	if not _cache.has(key):
		var b := Builder.new()
		var parts := _shape(shape)
		for i in parts.size():
			var part: Dictionary = parts[i]
			var opts := {}
			if open_px > 0 and GATE_HALVES.has(part["draw_fn"]):
				var half: Array = GATE_HALVES[part["draw_fn"]]
				var verts := {}
				for v in GATE_CORNERS:
					var p: Vector3 = part["verts"][v]
					p[half[0]] = half[1] * (16.0 - open_px)
					verts[v] = p
				opts = {"verts": verts, "cels": {half[2]: GATE_OPEN_CEL}}
			add_part(b, part, team, i, opts)
		_cache[key] = b.commit()
	return _cache[key]


## A tower's gun head about the point its yaw and pitch turn on, `Models.TURRET_HEAD_Y` up (a large tower's 5 px more).
static func turret_head(team: int) -> Mesh:
	var key := "turret_head|%d" % team
	if not _cache.has(key):
		var b := Builder.new()
		var part: Dictionary = _heads["tower"]
		add_part(b, part, team, 0, {"at": Vector3(0, 0, (part["offset"] as Vector3).z - Models.TURRET_HEAD_Y / PX), "lift": LIFT_TURRET})
		_cache[key] = b.commit()
	return _cache[key]


static func bridge_deck(ew: bool) -> Mesh:
	return _whole("deck|%s" % ew, _shape("BNO_BRIGE_H" if ew else "BNO_BRIGE_V"))


## What a wrecked span leaves toward the neighbours that still stand (`sub_402EA0`): `low` the west or north one, `high`
## the east or south one.
static func bridge_stub(ew: bool, low: bool, high: bool) -> Mesh:
	var side := (1 if low else 0) + (2 if high else 0)
	if side == 0:
		return null
	var name := ("H" if ew else "V") + str(side)
	return _whole("stub|" + name, [_bin.part_at(OriginalShapes.BRIDGE_STUBS[name])])


static func _whole(key: String, parts: Array, team: int = 0) -> Mesh:
	if not _cache.has(key):
		var b := Builder.new()
		for i in parts.size():
			add_part(b, parts[i], team, i)
		_cache[key] = b.commit()
	return _cache[key]


## The ground class of a cell (`sub_437420`): what the thing on it stands on, else the map byte's own. A bunker's pad
## with its lift at work is `PIT`.
static func ground_class(w: MapWorld, col: int, row: int) -> int:
	var tile := w.tile_info(col, row)
	var id := w.tile_id(col, row)
	var own := _tile_ground[id] if id >= 0 and id < _tile_ground.size() else OriginalShapes.NO_GROUND
	var intact := str(tile["shape"]) if tile.get("shape") != null else ""
	if intact.begins_with("BNO_BRIGE"):
		return _water_beside(w, col, row)
	var stage := w.cell_stage(col, row)
	if tile.get("item") == "wall" and stage == MapWorld.Stage.DESTROYED:
		return _fact(intact, "rubble")
	for name: String in [shape_name(tile, stage), intact]:
		if name != "" and _fact(name, "ground") != OriginalShapes.NO_GROUND:
			return _fact(name, "ground")
	return own if own < GROUND_CLASSES else 0


## A bridge the map itself places has the sand's class under it; it shows the water it crosses.
static func _water_beside(w: MapWorld, col: int, row: int) -> int:
	for d: Vector2i in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
		var n := Vector2i(col, row) + d
		if w.in_map(n.x, n.y) and w.tile_info(n.x, n.y).get("terrain") == "water" and w.tile_info(n.x, n.y).get("shape") == null:
			return _tile_ground[w.tile_id(n.x, n.y)]
	return SHALLOW_WATER


# ── the bunker's lift ─────────────────────────────────────────────────────────


## One half of the hatch (`side` −1 west, 1 east), about the point `TerrainView.set_pad_lift` slides: `Models.pad_door`'s.
static func pad_door(team: int, side: float) -> Mesh:
	var key := "pad_door|%d|%d" % [team, int(side)]
	if not _cache.has(key):
		var b := Builder.new()
		var look := team_look(team)
		var aside := side * (8.0 - Models.SHAFT_HALF * 0.5 / PX)
		b.flat(Rect2(DOOR_RECT.position + Vector2(aside, 0), DOOR_RECT.size), DOOR_CELS[0 if side < 0.0 else 1] + look.x, look.y, 0.3)
		_cache[key] = b.commit()
	return _cache[key]


## The lift's deck.
static func pad_deck(team: int) -> Mesh:
	var key := "pad_deck|%d" % team
	if not _cache.has(key):
		var b := Builder.new()
		var look := team_look(team)
		b.flat(DECK_RECT, DECK_CEL + look.x, look.y, -0.02)  # up, the pad's striped frame lies over its edge
		_cache[key] = b.commit()
	return _cache[key]


## The striped edge over the hatch's halves as they slide.
static func pad_lip() -> Mesh:
	if not _cache.has("pad_lip"):
		var b := Builder.new()
		b.flat(LIP_RECT, LIP_CEL, 0, 0.35)
		_cache["pad_lip"] = b.commit()
	return _cache["pad_lip"]


## The dark shaft under an open hatch.
static func pit() -> Mesh:
	if not _cache.has("pit"):
		var box := BoxMesh.new()
		box.size = Vector3(MapWorld.TILE, MapWorld.TILE, MapWorld.TILE)
		box.flip_faces = true  # seen from inside, through the hole in the ground
		var black := ShaderMaterial.new()
		black.shader = preload("res://shaders/original_pit.gdshader")
		box.material = black
		_cache["pit"] = box
	return _cache["pit"]


## The light on a hatch its player can go down.
static func pad_light() -> Mesh:
	if not _cache.has("pad_light"):
		var b := Builder.new()
		b.flat(Rect2(-16, -16, 32, 32), LIGHT_CEL, 0, 0.1)
		var mesh := b.commit()
		mesh.surface_set_material(0, _light_material)
		_cache["pad_light"] = mesh
	return _cache["pad_light"]


## A face on its own, `corners` in px (z up); not kept, for one that changes as it falls (`Fx`).
static func face_mesh(corners: Array[Vector3], cel: int, row: int) -> Mesh:
	var b := Builder.new()
	b.face(corners, cel, row, LIFT, _masks.has(cel))
	return b.commit()


## The light an explosion throws for a tick (`OriginalFx`), `width` px across.
static func flash_mesh(cel: int, width: int) -> Mesh:
	var key := "flash|%d" % width
	if not _cache.has(key):
		var b := Builder.new()
		b.flat(Rect2(-width / 2.0, -width / 2.0, width, width), cel, 0, 0.0)
		var mesh := b.commit()
		mesh.surface_set_material(0, _flash_material)
		_cache[key] = mesh
	return _cache[key]


# ── vehicles (`OriginalVehicle`) ──────────────────────────────────────────────


static func _hull_part(kind: String) -> Dictionary:
	return _vehicles[kind]["def82"][0]


## A vehicle's hull without the parts that move on it. `hit`: the yellow pictures of the 10 ticks after a hit. `fold`:
## how far a helicopter's tail is folded in, px.
static func hull(kind: String, team: int, hit := false, fold := 0) -> Mesh:
	var key := "hull|%s|%d|%s|%d" % [kind, team, hit, fold]
	if not _cache.has(key):
		var part := _hull_part(kind)
		var opts := {"variant": 2} if hit else {}
		var all := range((part["faces"] as Array).size())
		if kind == "asv":
			all.erase(POD_FACE)
		elif kind == "jeep":
			for f in JEEP_WHEEL_FACES:
				all.erase(f)
		opts["only"] = all
		if fold > 0:
			opts["verts"] = _folded(part, TAIL_VERTS, fold)
		var b := Builder.new()
		add_part(b, part, team, 1, opts)
		_cache[key] = b.commit()
	return _cache[key]


static func _folded(part: Dictionary, which: Array[int], fold: int) -> Dictionary:
	var out := {}
	for i in which:
		out[i] = (part["verts"][i] as Vector3) - Vector3(0, fold, 0)
	return out


## The tank's turret, about the vehicle's middle; its barrel apart, about `BARREL_PIVOT`.
static func tank_turret(team: int, hit := false) -> Mesh:
	return _turret_piece("turret", team, hit, range(BARREL_FACES[0]), {})


static func tank_barrel(team: int, hit := false) -> Mesh:
	var verts := {12: Vector3(3, 0, 0), 13: Vector3(0, 0, 2), 14: Vector3(-3, 0, 0)}
	for i in BARREL.size():
		verts[BARREL_FIRST + i] = BARREL[i]
	return _turret_piece("barrel", team, hit, BARREL_FACES, verts)


static func _turret_piece(name: String, team: int, hit: bool, only: Array, verts: Dictionary) -> Mesh:
	var key := "%s|%d|%s" % [name, team, hit]
	if not _cache.has(key):
		var opts := {"only": only, "verts": verts}
		if hit:
			opts["variant"] = 2
		var b := Builder.new()
		add_part(b, _bin.part_at(OriginalShapes.TANK_TURRET), team, 4, opts)
		_cache[key] = b.commit()
	return _cache[key]


## The ASV's launcher about `POD_PIVOT`.
static func asv_pod() -> Mesh:
	if not _cache.has("asv_pod"):
		var verts := {}
		for i in POD.size():
			verts[POD_FIRST + i] = POD[i]
		var b := Builder.new()
		add_part(b, _hull_part("asv"), 0, 4, {"only": [POD_FACE], "verts": verts, "cels": {POD_FACE: POD_LOADED_CEL}})
		_cache["asv_pod"] = b.commit()
	return _cache["asv_pod"]


## The jeep's wheels, turned `roll` px (0–3), swung out `step` of the floats' eight steps.
static func jeep_wheels(roll: int, step: int) -> Mesh:
	var key := "wheels|%d|%d" % [roll, step]
	if not _cache.has(key):
		var part := _hull_part("jeep")
		var row: Array = Models.FLOAT_STEPS[step]
		var verts := {}
		for i in 8:
			var p: Vector3 = part["verts"][36 + i]
			var top := i % 4 < 2
			verts[36 + i] = Vector3((-1.0 if i < 4 else 1.0) * (row[0] if top else row[2]), p.y, row[1] if top else row[3])
		var b := Builder.new()
		add_part(b, part, 0, 2, {"only": JEEP_WHEEL_FACES, "verts": verts, "cels": {9: JEEP_WHEEL_CEL + roll, 10: JEEP_WHEEL_CEL + roll}})
		_cache[key] = b.commit()
	return _cache[key]


## The jeep's floats, full: scale them by how full they are.
static func jeep_float() -> Mesh:
	if not _cache.has("jeep_float"):
		var b := Builder.new()
		b.flat(Rect2(-JEEP_FLOAT_HALF, -JEEP_FLOAT_HALF, JEEP_FLOAT_HALF * 2, JEEP_FLOAT_HALF * 2), JEEP_FLOAT_CEL, 0, 0.05)
		_cache["jeep_float"] = b.commit()
	return _cache["jeep_float"]


## A folded rotor's one blade, over the nose.
static func rotor_blade() -> Mesh:
	return _whole("rotor_blade", [_bin.part_at(OriginalShapes.ROTOR_BLADE)])


## The turning rotor: `state` 0–2 as it speeds up (`sub_403D00`), the last twice as wide.
static func rotor(state: int) -> Mesh:
	var key := "rotor|%d" % state
	if not _cache.has(key):
		var part: Dictionary = _vehicles["helicopter"]["def82"][1]
		var verts := {}
		if state == 2:
			for i in (part["verts"] as Array).size():
				var p: Vector3 = part["verts"][i]
				verts[i] = Vector3(p.x * 2.0, p.y, p.z)
		var b := Builder.new()
		add_part(b, part, 0, 5, {"variant": state, "verts": verts})
		_cache[key] = b.commit()
	return _cache[key]


## A vehicle's shadow about its middle (its parts' own offsets are `shadow_offset`): on the ground, turned with it.
static func vehicle_shadow(kind: String, fold := 0) -> Mesh:
	var key := "shadow|%s|%d" % [kind, fold]
	if not _cache.has(key):
		var heli := kind == "helicopter"
		var part: Dictionary = _bin.part_at(OriginalShapes.HELI_SHADOW) if heli else _vehicles[kind]["def82"][1]
		var opts := {"at": Vector3.ZERO}
		if heli and fold > 0:
			opts["verts"] = _folded(part, TAIL_SHADOW_VERTS, fold)
		var b := Builder.new()
		add_part(b, part, 0, 0, opts)
		_cache[key] = b.commit()
	return _cache[key]


## The shadow of one of the rotor's blades.
static func rotor_shadow() -> Mesh:
	return _whole("rotor_shadow", [_bin.part_at(OriginalShapes.ROTOR_BLADE_SHADOW)])


## How far the sun throws a vehicle's shadow aside, in world units (x east, z south): the same way however it turns.
static func shadow_offset(kind: String) -> Vector3:
	if kind == "helicopter":
		return Vector3.ZERO
	var o: Vector3 = _vehicles[kind]["def82"][1]["offset"]
	return Vector3(o.x, 0, o.y) * PX


## The wake behind a vehicle going through water at frame `frame` of 13 (`sub_41BBA0`); a floating jeep's (`floating`),
## of 18, goes all round it and scales with its floats.
static func wake(kind: String, frame: int, floating := false) -> Mesh:
	var key := "wake|%s|%d|%s" % [kind, frame, floating]
	if not _cache.has(key):
		var b := Builder.new()
		if floating:
			var h := JEEP_FLOAT_HALF
			b.face([Vector3(h, -h, 0), Vector3(h, h, 0), Vector3(-h, h, 0), Vector3(-h, -h, 0)], FLOAT_WAKE_AROUND + frame, 0, LIFT, false)
			b.face([Vector3(h, h, 0), Vector3(h, FLOAT_WAKE_REACH, 0), Vector3(-h, FLOAT_WAKE_REACH, 0), Vector3(-h, h, 0)], FLOAT_WAKE_BEHIND + frame, 0, LIFT, false)
		else:
			add_part(b, _vehicles[kind]["def83"][0], 0, 0, {"variant": frame})
		_cache[key] = b.commit()
	return _cache[key]


## What is left of a vehicle: a scorch mark with the pieces on it.
static func vehicle_wreck(kind: String, team: int) -> Mesh:
	return _whole("wreck|%s|%d" % [kind, team], _vehicles[kind]["def89" if kind == "helicopter" else "def88"], team)


# ── what flies off ────────────────────────────────────────────────────────────


## The faces that fly off when `name` breaks up, a building or "helicopter" or "drone" (`sub_428E30`: those with a class
## in their flags, in the order of `Fx`'s debris table): {class, corners (px from its middle), from (where the piece flies
## away from), cel, row}.
static func pieces(name: String, team: int) -> Array[Dictionary]:
	var parts: Array
	match name:
		"helicopter":
			parts = _vehicles["helicopter"]["def82"]
		"drone":
			parts = [_bin.part_at(OriginalShapes.DRONE)]
		"BNO_AMMO":  # its record throws a shape of its own
			parts = [_bin.part_at(OriginalShapes.AMMO_DEBRIS)]
		_:
			parts = _shape(name)
	var look := team_look(team)
	var out: Array[Dictionary] = []
	for part: Dictionary in parts:
		for fc: Dictionary in part["faces"]:
			var kind := (int(fc["flags"]) & FACE_PIECE) >> 8
			if kind == 0:
				continue
			var team_face: bool = int(fc["flags"]) & FACE_TEAM != 0
			var corners: Array[Vector3] = []
			for i: int in fc["quad"]:
				corners.append((part["verts"][i] as Vector3) + part["offset"])
			out.append({"class": kind, "corners": corners, "from": part["offset"], "cel": int(fc["cel"]) + (look.x if team_face else 0), "row": look.y if team_face else 0})
	return out
