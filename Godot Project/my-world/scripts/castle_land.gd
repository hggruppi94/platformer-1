extends RefCounted
# The real hillside behind the castle school (Hayden, 4 Dec 2026, picked "Gentle real slope behind it"). The castle is
# Bojnice Castle at its real size, and the real Bojnice stands where a hillside climbs into the hills behind it, so
# the open fields behind ours climb the same way: the real ground behind Bojnice, turned to run straight back from the
# castle and squeezed to a gentle slope of a few metres, level wherever something is set at a fixed height.
# terrain/bojnice_relief.json is made by tools/make_bojnice_relief.py (which says how). tools/build_town.gd adds it to
# the town's ground; scripts/void_land.gd carries it on past the north wall, so the land outside meets it.

const RELIEF := "res://terrain/bojnice_relief.json"
static var _grid := {}


static func _load() -> Dictionary:
	if _grid.is_empty():
		var f := FileAccess.open(RELIEF, FileAccess.READ)
		var g: Dictionary = (JSON.parse_string(f.get_as_text()) as Dictionary).get("rise", {}) if f else {}
		if g.is_empty():
			push_error("CastleLand: no %s; run tools/make_bojnice_relief.py" % RELIEF)
			g = {"x0": 0.0, "z0": 0.0, "step": 1.0, "w": 2, "d": 2, "data": Marshalls.raw_to_base64(PackedByteArray([0x20, 0x4E, 0x20, 0x4E, 0x20, 0x4E, 0x20, 0x4E]))}
		var bytes := Marshalls.base64_to_raw(g.data)
		var hs := PackedFloat32Array()
		hs.resize(int(g.w) * int(g.d))
		for i in hs.size():
			hs[i] = bytes.decode_u16(i * 2) / 100.0 - 200.0
		_grid = {"x0": float(g.x0), "z0": float(g.z0), "step": float(g.step), "w": int(g.w), "d": int(g.d), "h": hs}
	return _grid


static func rise(x: float, z: float) -> float:
	# How much the real hillside lifts the ground here (0 away from behind the castle). Bilinear on its 2 m grid;
	# past the grid's edge it carries on at the edge's value.
	var g := _load()
	var w: int = g.w
	var d: int = g.d
	var fx := clampf((x - g.x0) / g.step, 0.0, w - 1.001)
	var fz := clampf((z - g.z0) / g.step, 0.0, d - 1.001)
	var i := int(fx)
	var j := int(fz)
	var hs: PackedFloat32Array = g.h
	var a := lerpf(hs[j * w + i], hs[j * w + i + 1], fx - i)
	var b := lerpf(hs[(j + 1) * w + i], hs[(j + 1) * w + i + 1], fx - i)
	return maxf(lerpf(a, b, fz - j), 0.0)
