extends Node

# Autoload "Explored": the mist on the maps (Hayden, 5 Dec 2026: the quarters "should stay mystery until you actually
# go there", then "I want to make the whole map that way"). Every place with a map (the Void, Earth, the places that
# get a picture from above: scripts/map_screen.gd) starts under mist, and a soft round clears wherever you walk, like
# drawing your own map. Kept per save, as "explored" in the save.
#
# How: each place has a GRID x GRID grid over its map (TownMap.to_map(): 0..1 across and down), one bit per cell, and
# the cells within REVEAL_M metres of you are cleared a few times a second. The maps draw the mist from image() (one
# pixel per cell, smoothed when it's stretched over the map) and ask seen() before they name a place, so a district,
# a building or a portal only gets its name once you've been near it. Quest stars always show through the mist: they
# say where to go.
#
# Saves from before the mist have none, so they start misty too (Hayden can have them start cleared instead).

signal changed

const GRID := 128
const REVEAL_M := 26.0                             # how far round you the mist clears
const EVERY := 0.2                                 # how often (seconds)
const MIST := Color(0.12, 0.09, 0.2, 0.97)          # the mist's colour (the map's own dusk purple)

var maps := {}                                     # scene path -> PackedByteArray, one bit per cell (GRID * GRID)
var _images := {}                                  # scene path -> Image (the mist, made from the bits when wanted)
var _textures := {}                                # scene path -> ImageTexture
var _dirty := {}                                   # scene path -> true when its picture needs updating
var _tick := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE       # paused: nothing clears


func key() -> String:
	# The place whose map you're on now ("" with no map: indoors, or a place whose picture isn't taken yet)
	var s := get_tree().current_scene
	if s == null or s.scene_file_path == "" or not TownMap.has_map():
		return ""
	return s.scene_file_path


func _process(delta: float) -> void:
	_tick += delta
	if _tick < EVERY:
		return
	_tick = 0.0
	if Loading.busy:
		return
	var p := TownMap.nina()
	if p and p.is_inside_tree():
		reveal_at(p.global_position)


func _bits(k: String) -> PackedByteArray:
	if not maps.has(k):
		var b := PackedByteArray()
		b.resize(GRID * GRID / 8)
		maps[k] = b
	return maps[k]


func _cell(world: Vector3) -> Vector2i:
	var uv := TownMap.to_map(world)
	return Vector2i(floori(uv.x * GRID), floori(uv.y * GRID))


func _cells_for(metres: float) -> float:
	return metres / maxf(TownMap._map_metres(), 1.0) * GRID


func reveal_at(world: Vector3, metres := REVEAL_M) -> int:
	# Clear the mist round a spot on the map you're on; how many cells were newly cleared
	var k := key()
	if k == "":
		return 0
	var b := _bits(k)
	var c := _cell(world)
	var r := _cells_for(metres)
	var ri := ceili(r)
	var img: Image = _images.get(k)
	var n := 0
	for y in range(maxi(c.y - ri, 0), mini(c.y + ri, GRID - 1) + 1):
		for x in range(maxi(c.x - ri, 0), mini(c.x + ri, GRID - 1) + 1):
			if Vector2(x - c.x, y - c.y).length() > r:
				continue
			var i := y * GRID + x
			if b[i >> 3] & (1 << (i & 7)):
				continue
			b[i >> 3] |= 1 << (i & 7)
			n += 1
			if img:
				img.set_pixel(x, y, Color(MIST, 0.0))
	if n > 0:
		maps[k] = b
		_dirty[k] = true
		changed.emit()
	return n


func seen(world: Vector3, slack_m := 0.0) -> bool:
	# Has the mist cleared at (or within slack_m metres of) a spot on the map you're on? Always yes with no map.
	var k := key()
	if k == "":
		return true
	if not maps.has(k):
		return false
	var b: PackedByteArray = maps[k]
	var c := _cell(world)
	var ri := floori(_cells_for(slack_m))
	for y in range(c.y - ri, c.y + ri + 1):
		for x in range(c.x - ri, c.x + ri + 1):
			if x < 0 or y < 0 or x >= GRID or y >= GRID or Vector2(x - c.x, y - c.y).length() > maxf(ri, 0.5):
				continue
			var i := y * GRID + x
			if b[i >> 3] & (1 << (i & 7)):
				return true
	return false


func cleared(k := "") -> float:
	# How much of a place's map is cleared (0..1)
	k = key() if k == "" else k
	if not maps.has(k):
		return 0.0
	var n := 0
	for byte in (maps[k] as PackedByteArray):
		for j in 8:
			n += (byte >> j) & 1
	return float(n) / float(GRID * GRID)


func texture(k := "") -> ImageTexture:
	# The mist over a place's map: one pixel per cell, see-through where it's cleared
	k = key() if k == "" else k
	if k == "":
		return null
	if not _images.has(k):
		var img := Image.create(GRID, GRID, false, Image.FORMAT_RGBA8)
		img.fill(MIST)
		var b := _bits(k)
		for i in GRID * GRID:
			if b[i >> 3] & (1 << (i & 7)):
				img.set_pixel(i % GRID, i / GRID, Color(MIST, 0.0))
		_images[k] = img
		_textures[k] = ImageTexture.create_from_image(img)
		_dirty.erase(k)
	elif _dirty.get(k, false):
		(_textures[k] as ImageTexture).update(_images[k])
		_dirty.erase(k)
	return _textures[k]


# -----------------------------------------------------------------------------
# Saving
# -----------------------------------------------------------------------------
func save_data() -> Dictionary:
	var out := {}
	for k in maps:
		out[k] = Marshalls.raw_to_base64((maps[k] as PackedByteArray).compress(FileAccess.COMPRESSION_DEFLATE))
	return out


func load_data(data: Dictionary) -> void:
	reset()
	for k in data:
		var raw := Marshalls.base64_to_raw(str(data[k]))
		var b := raw.decompress(GRID * GRID / 8, FileAccess.COMPRESSION_DEFLATE) if raw.size() > 0 else PackedByteArray()
		if b.size() == GRID * GRID / 8:
			maps[str(k)] = b


func reset() -> void:
	maps.clear()
	_images.clear()
	_textures.clear()
	_dirty.clear()
	changed.emit()
