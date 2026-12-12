class_name Art
extends RefCounted
## Arte pixel generado por codigo: personajes, estructuras, suelo, luces y decoracion.
## Todo se dibuja con rectangulos y un contorno automatico para dar un aspecto coherente.

const OUT := Color("14101c")
const SKIN := Color("e0b48a")
const SKIN_D := Color("b88a64")
const Z_SKIN := Color("86b070")
const Z_SKIN_D := Color("557f4c")
const Z_SKIN_L := Color("b4d28a")
const BLOOD := Color("b8242c")
const WOOD := Color("8a5a30")
const WOOD_D := Color("5a361c")
const WOOD_L := Color("b88048")
const METAL := Color("8a8fa0")
const METAL_D := Color("50566a")
const METAL_L := Color("c8ccd8")

static var _cache: Dictionary = {}


static func get_tex(key: String) -> Texture2D:
	if not _cache.has(key):
		_cache[key] = ImageTexture.create_from_image(_build(key))
	return _cache[key]


static func person_frames(kind: String) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	for f in 3:
		out.append(get_tex("%s_%d" % [kind, f]))
	return out


static func _build(key: String) -> Image:
	if key.begins_with("player_"):
		return _person({"skin": SKIN, "hair": Color("3a2418"), "shirt": Color("3f6aa0"), "shirt_d": Color("2c4a74"),
			"pants": Color("3a3448"), "eyes": Color("1c1620")}, int(key.get_slice("_", 1)))
	if key.begins_with("walker_"):
		return _person({"skin": Z_SKIN, "shirt": Color("6a5a48"), "shirt_d": Color("463a2e"), "pants": Color("3a3a4a"),
			"eyes": Color("ffe64a"), "arm_len": 5, "ragged": true}, int(key.get_slice("_", 1)))
	if key.begins_with("runner_"):
		return _person({"skin": Color("a0c47a"), "shirt": Color("a03030"), "shirt_d": Color("701c24"), "pants": Color("302c3a"),
			"eyes": Color("ff5a3a"), "torso_w": 6, "head_w": 6, "arm_len": 6, "ragged": true}, int(key.get_slice("_", 1)))
	if key.begins_with("bloater_"):
		return _person({"skin": Color("a8c060"), "shirt": Color("7a8a3a"), "shirt_d": Color("4e5a24"), "pants": Color("3a3a2a"),
			"eyes": Color("fff0a0"), "torso_w": 12, "torso_h": 8, "head_w": 6, "arm_len": 4, "bloat": true}, int(key.get_slice("_", 1)))
	if key.begins_with("brute_"):
		return _person({"skin": Color("7a9a9a"), "shirt": Color("3a3a58"), "shirt_d": Color("262640"), "pants": Color("2a2a38"),
			"eyes": Color("ff4a4a"), "torso_w": 12, "torso_h": 8, "head_w": 8, "head_h": 6, "leg_h": 5, "arm_w": 3,
			"arm_len": 8, "ragged": true}, int(key.get_slice("_", 1)))
	match key:
		"shadow_s": return _shadow(10, 4)
		"shadow_m": return _shadow(14, 5)
		"shadow_l": return _shadow(20, 7)
		"barricade": return _barricade()
		"turret_mg": return _turret_base(Color("5a6078"), Color("8a90a8"))
		"turret_flame": return _turret_base(Color("8a3a22"), Color("d0683a"))
		"barrel_mg": return _gun_barrel(METAL_D, METAL_L)
		"barrel_flame": return _gun_barrel(Color("a8452a"), Color("ffb060"))
		"mine_0": return _mine(false)
		"mine_1": return _mine(true)
		"core": return _core()
		"barrel": return _barrel()
		"rock": return _rock()
		"tree": return _tree()
		"gun_pistol": return _gun(7, 3, Color("303444"), Color("6a7088"))
		"gun_shotgun": return _gun(11, 3, Color("5a3a22"), Color("8a8fa0"))
		"gun_smg": return _gun(10, 3, Color("303444"), Color("4a5068"))
		"blood_0": return _splat(4, 11)
		"blood_1": return _splat(6, 12)
		"blood_2": return _splat(3, 13)
		"cross": return _crosshair()
		"coin": return _coin()
		"ring": return _ring()
	return _new(4, 4)


# ---------- utilidades ----------

static func _new(w: int, h: int) -> Image:
	var im := Image.create(w, h, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	return im


static func _r(im: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	im.fill_rect(Rect2i(x, y, w, h), c)


static func _px(im: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < im.get_width() and y < im.get_height():
		im.set_pixel(x, y, c)


static func _outline(im: Image, col: Color = OUT) -> void:
	var w := im.get_width()
	var h := im.get_height()
	var src := im.get_data()
	var alpha := func(x: int, y: int) -> int:
		if x < 0 or y < 0 or x >= w or y >= h:
			return 0
		return src[(y * w + x) * 4 + 3]
	for y in h:
		for x in w:
			if alpha.call(x, y) > 0:
				continue
			if alpha.call(x + 1, y) > 0 or alpha.call(x - 1, y) > 0 or alpha.call(x, y + 1) > 0 or alpha.call(x, y - 1) > 0:
				im.set_pixel(x, y, col)


static func _shadow(w: int, h: int) -> Image:
	var im := _new(w, h)
	var c := Vector2(w * 0.5 - 0.5, h * 0.5 - 0.5)
	for y in h:
		for x in w:
			var d := Vector2((x - c.x) / (w * 0.5), (y - c.y) / (h * 0.5)).length()
			if d <= 1.0:
				im.set_pixel(x, y, Color(0, 0, 0, 0.38))
	return im


# ---------- personajes ----------

static func _person(p: Dictionary, frame: int) -> Image:
	var head_w: int = p.get("head_w", 6)
	var head_h: int = p.get("head_h", 5)
	var torso_w: int = p.get("torso_w", 8)
	var torso_h: int = p.get("torso_h", 6)
	var leg_h: int = p.get("leg_h", 3)
	var arm_w: int = p.get("arm_w", 1)
	var arm_len: int = p.get("arm_len", 4)
	var w := torso_w + arm_w * 2 + 6
	var h := head_h + torso_h + leg_h + 3
	var im := _new(w, h)
	var cx := w / 2
	var y_leg := h - 1 - leg_h
	var y_t := y_leg - torso_h
	var y_h := y_t - head_h + 1
	var x_t := cx - torso_w / 2
	var skin: Color = p["skin"]
	var shirt: Color = p["shirt"]
	var shirt_d: Color = p["shirt_d"]
	var pants: Color = p["pants"]
	# piernas (3 fotogramas: quieto, paso izquierdo, paso derecho)
	var lw := maxi(2, torso_w / 3)
	var ll := leg_h - (1 if frame == 1 else 0)
	var rl := leg_h - (1 if frame == 2 else 0)
	_r(im, x_t + 1, y_leg + (leg_h - ll), lw, ll, pants)
	_r(im, x_t + torso_w - 1 - lw, y_leg + (leg_h - rl), lw, rl, pants)
	_r(im, x_t + 1, h - 2, lw, 1, OUT.lightened(0.15))
	_r(im, x_t + torso_w - 1 - lw, h - 2, lw, 1, OUT.lightened(0.15))
	# brazos (detras del torso)
	var arm_dy := 1 if (frame == 1) else 0
	_r(im, x_t - arm_w, y_t + arm_dy, arm_w, arm_len, skin)
	_r(im, x_t + torso_w, y_t + (1 if frame == 2 else 0), arm_w, arm_len, skin)
	# torso
	_r(im, x_t, y_t, torso_w, torso_h, shirt)
	_r(im, x_t + torso_w - 2, y_t, 2, torso_h, shirt_d)
	_r(im, x_t, y_t + torso_h - 1, torso_w, 1, shirt_d)
	if p.get("ragged", false):
		_px(im, x_t + 1, y_t + torso_h - 1, Color(0, 0, 0, 0))
		_px(im, x_t + torso_w - 3, y_t + torso_h - 1, Color(0, 0, 0, 0))
		_px(im, x_t + 2, y_t + 2, BLOOD)
		_px(im, x_t + 3, y_t + 3, BLOOD)
	if p.get("bloat", false):
		for i in 5:
			_px(im, x_t + 2 + (i * 5) % (torso_w - 3), y_t + 1 + (i * 3) % (torso_h - 2), Color("d8e870"))
	# cabeza
	var x_h := cx - head_w / 2
	_r(im, x_h, y_h, head_w, head_h, skin)
	_r(im, x_h + head_w - 1, y_h, 1, head_h, (skin as Color).darkened(0.18))
	if p.has("hair"):
		var hair: Color = p["hair"]
		_r(im, x_h, y_h, head_w, 2, hair)
		_r(im, x_h, y_h + 2, 1, 1, hair)
	var eyes: Color = p["eyes"]
	var ey := y_h + head_h / 2
	_px(im, x_h + 1, ey, eyes)
	_px(im, x_h + head_w - 2, ey, eyes)
	if p.has("hair") == false:
		_px(im, x_h + head_w / 2, y_h + head_h - 1, BLOOD)
	_outline(im)
	return im


static func _barricade() -> Image:
	var im := _new(20, 12)
	for i in 3:
		var y := 1 + i * 3
		_r(im, 1, y, 18, 2, WOOD if i != 1 else WOOD_L)
		_r(im, 1, y + 2, 18, 1, WOOD_D)
	_r(im, 4, 0, 2, 11, WOOD_D)
	_r(im, 14, 0, 2, 11, WOOD_D)
	_r(im, 4, 0, 1, 11, WOOD)
	_r(im, 14, 0, 1, 11, WOOD)
	for x in [4, 15]:
		for y in [2, 5, 8]:
			_px(im, x, y, METAL_L)
	_px(im, 1, 0, METAL_L)
	_px(im, 18, 0, METAL_L)
	_outline(im)
	return im


static func _turret_base(dark: Color, light: Color) -> Image:
	var im := _new(20, 15)
	var sand := Color("a39368")
	var sand_d := Color("6e6046")
	# parapeto de sacos de arena
	_r(im, 0, 8, 20, 6, sand)
	_r(im, 0, 8, 20, 1, sand.lightened(0.18))
	_r(im, 0, 13, 20, 1, sand_d)
	for x in [4, 10, 16]:
		_r(im, x, 10, 1, 3, sand_d)
	_r(im, 0, 11, 20, 1, sand_d)
	# cabeza de la torreta
	_r(im, 5, 2, 10, 7, dark)
	_r(im, 5, 2, 10, 3, light)
	_r(im, 6, 5, 8, 1, dark.lightened(0.2))
	_px(im, 7, 3, Color(1, 1, 1, 0.55))
	_px(im, 13, 7, light)
	_px(im, 6, 7, light)
	_outline(im)
	return im


static func _gun_barrel(dark: Color, light: Color) -> Image:
	var im := _new(11, 5)
	_r(im, 0, 1, 8, 3, dark)
	_r(im, 0, 1, 8, 1, light)
	_r(im, 8, 0, 3, 5, light)
	_r(im, 9, 2, 2, 1, Color("20202c"))
	_outline(im)
	return im


static func _mine(armed_light: bool) -> Image:
	var im := _new(10, 8)
	_r(im, 1, 3, 8, 4, METAL_D)
	_r(im, 2, 2, 6, 1, METAL)
	_r(im, 1, 3, 8, 1, METAL)
	_px(im, 5, 1, Color("ff3a30") if armed_light else Color("6a1a1a"))
	_px(im, 5, 2, Color("ff8a70") if armed_light else Color("401818"))
	_outline(im)
	return im


static func _core() -> Image:
	var im := _new(44, 34)
	_r(im, 3, 9, 38, 22, METAL_D)
	_r(im, 3, 9, 38, 3, METAL)
	_r(im, 1, 6, 42, 4, Color("6a7088"))
	_r(im, 1, 6, 42, 1, METAL_L)
	_r(im, 3, 30, 38, 1, Color("2a2e3c"))
	# puerta con luz verde
	_r(im, 18, 17, 8, 14, Color("141820"))
	_r(im, 19, 18, 6, 12, Color("2a6a46"))
	_r(im, 21, 18, 2, 12, Color("6af0a0"))
	# paneles y respiraderos
	for i in 3:
		_r(im, 6 + i * 3, 15, 2, 6, Color("2a2e3c"))
		_r(im, 31 + i * 3, 15, 2, 6, Color("2a2e3c"))
	_r(im, 6, 24, 9, 4, Color("3a4054"))
	_r(im, 29, 24, 9, 4, Color("3a4054"))
	_px(im, 8, 26, Color("ffb040"))
	_px(im, 33, 26, Color("5af0ff"))
	# antena
	_r(im, 36, 0, 1, 7, METAL_L)
	_px(im, 36, 0, Color("ff4040"))
	_r(im, 6, 2, 1, 5, METAL_L)
	_outline(im)
	return im


static func _barrel() -> Image:
	var im := _new(10, 13)
	_r(im, 1, 1, 8, 11, Color("b02a26"))
	_r(im, 1, 1, 2, 11, Color("d8483a"))
	_r(im, 7, 1, 2, 11, Color("7c1a1e"))
	_r(im, 1, 3, 8, 1, Color("4a1218"))
	_r(im, 1, 9, 8, 1, Color("4a1218"))
	_r(im, 4, 5, 3, 3, Color("ffd24a"))
	_px(im, 5, 6, Color("20202c"))
	_outline(im)
	return im


static func _rock() -> Image:
	var im := _new(14, 9)
	_r(im, 2, 2, 10, 6, Color("6a6e7a"))
	_r(im, 4, 1, 6, 2, Color("8a8e9a"))
	_r(im, 2, 2, 3, 3, Color("9a9eaa"))
	_r(im, 9, 5, 3, 3, Color("4a4e5a"))
	_outline(im)
	return im


static func _tree() -> Image:
	var im := _new(24, 30)
	_r(im, 10, 18, 4, 10, WOOD_D)
	_r(im, 10, 18, 1, 10, WOOD)
	var leaf := [Color("1f3a26"), Color("2c5232"), Color("3c6e3c")]
	var blobs := [Vector3i(12, 9, 9), Vector3i(7, 12, 6), Vector3i(17, 12, 6), Vector3i(12, 5, 6)]
	for b: Vector3i in blobs:
		for y in range(b.y - b.z, b.y + b.z + 1):
			for x in range(b.x - b.z, b.x + b.z + 1):
				if Vector2(x - b.x, y - b.y).length() <= b.z:
					var shade := 0 if (x - b.x) + (y - b.y) > b.z * 0.4 else (2 if (x - b.x) + (y - b.y) < -b.z * 0.5 else 1)
					_px(im, x, y, leaf[shade])
	_outline(im)
	return im


static func _gun(len: int, thick: int, dark: Color, light: Color) -> Image:
	var im := _new(len + 2, thick + 2)
	_r(im, 1, 1, len, thick, dark)
	_r(im, 1, 1, len, 1, light)
	_r(im, 1, 1, 2, thick + 1, dark.darkened(0.2))
	_outline(im)
	return im


static func _splat(radius: int, seed_v: int) -> Image:
	var d := radius * 2 + 3
	var im := _new(d, d)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var c := Vector2(d * 0.5, d * 0.5)
	for i in radius * 6:
		var a := rng.randf() * TAU
		var r := rng.randf() * radius * (0.4 + rng.randf() * 0.7)
		var p := c + Vector2(cos(a), sin(a) * 0.7) * r
		_px(im, int(p.x), int(p.y), Color(0.42, 0.06, 0.08, 0.8) if rng.randf() < 0.7 else Color(0.3, 0.04, 0.06, 0.85))
	return im


static func _crosshair() -> Image:
	var im := _new(9, 9)
	var c := Color(1, 1, 1, 0.95)
	for p in [Vector2i(4, 0), Vector2i(4, 1), Vector2i(4, 7), Vector2i(4, 8), Vector2i(0, 4), Vector2i(1, 4), Vector2i(7, 4), Vector2i(8, 4)]:
		im.set_pixelv(p, c)
	im.set_pixel(4, 4, Color(1, 0.3, 0.3, 1))
	return im


static func _coin() -> Image:
	var im := _new(7, 7)
	_r(im, 1, 0, 5, 7, Color("f0b424"))
	_r(im, 0, 1, 7, 5, Color("f0b424"))
	_r(im, 2, 1, 3, 1, Color("fff0a0"))
	_r(im, 5, 2, 1, 4, Color("a8700c"))
	_r(im, 3, 2, 1, 3, Color("a8700c"))
	_outline(im)
	return im


static func _ring() -> Image:
	var d := 41
	var im := _new(d, d)
	var c := Vector2(d / 2, d / 2)
	for y in d:
		for x in d:
			var r := Vector2(x, y).distance_to(c)
			if r <= 20.5 and r >= 19.0:
				im.set_pixel(x, y, Color.WHITE)
	return im


# ---------- suelo y luces ----------

static func ground() -> Texture2D:
	var w := int(Game.WORLD.size.x)
	var h := int(Game.WORLD.size.y)
	var im := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var n1 := FastNoiseLite.new()
	n1.seed = 7
	n1.frequency = 0.035
	n1.fractal_octaves = 3
	var n2 := FastNoiseLite.new()
	n2.seed = 19
	n2.frequency = 0.16
	var dirt := [Color("3a3226"), Color("423a2c"), Color("342d22")]
	var grass := [Color("2a4228"), Color("30502c"), Color("26381f")]
	var pad := [Color("4a4d58"), Color("52555f"), Color("42454f")]
	var road := Color("2a2622")
	var cx := Game.CORE_POS.x
	var cy := Game.CORE_POS.y
	for y in h:
		for x in w:
			var g := n1.get_noise_2d(x, y)
			var f := n2.get_noise_2d(x, y)
			var idx := 0 if f < -0.2 else (2 if f > 0.35 else 1)
			var col: Color = grass[idx] if g > 0.05 else dirt[idx]
			# caminos de tierra hacia los bordes
			var dx := absf(x - cx)
			var dy := absf(y - cy)
			var on_road := (dx < 11 and absf(dy) > 40) or (dy < 11 and absf(dx) > 40)
			if on_road:
				col = road.lightened(0.05 if f > 0.2 else 0.0)
			# explanada de hormigon alrededor del refugio
			var d := Vector2(x - cx, (y - cy) * 1.25).length()
			if d < 60.0:
				col = pad[idx]
				if x % 16 == 0 or y % 16 == 0:
					col = col.darkened(0.2)
			elif d < 63.0:
				col = (pad[2] as Color).darkened(0.3)
			im.set_pixel(x, y, col)
	return ImageTexture.create_from_image(im)


static func radial_light(size: int = 128) -> Texture2D:
	var gt := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = size
	gt.height = size
	return gt


static func cone_light(size: int = 160) -> Texture2D:
	## Haz de linterna apuntando a +X: la luz nace en el centro de la imagen.
	var im := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size * 0.5, size * 0.5)
	for y in size:
		for x in size:
			var v := Vector2(x, y) - c
			var r := v.length() / (size * 0.5)
			if r > 1.0:
				im.set_pixel(x, y, Color(1, 1, 1, 0))
				continue
			var ang := absf(v.angle())
			var cone := clampf(1.0 - ang / 0.62, 0.0, 1.0)
			var a := cone * (1.0 - r) * 1.2
			var halo := clampf(1.0 - r * 3.0, 0.0, 1.0) * 0.6
			im.set_pixel(x, y, Color(1, 1, 1, clampf(maxf(a, halo), 0.0, 1.0)))
	return ImageTexture.create_from_image(im)
