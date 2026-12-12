extends Node
## Reproduce los efectos de pixelfx exportados como sprite sheets (PNG + JSON estilo Aseprite).
## Cada efecto se carga una vez y se comparte entre todas las instancias.

const DIR := "res://assets/fx/"
const MAX_ACTIVE := 70

var back: Node2D   ## efectos que van por debajo de los personajes (suelo)
var front: Node2D  ## efectos que van por encima
var active: int = 0
var _cache: Dictionary = {}


func _load(sheet: String) -> Dictionary:
	if _cache.has(sheet):
		return _cache[sheet]
	var tex := load(DIR + sheet + ".png") as Texture2D
	var file := FileAccess.open(DIR + sheet + ".json", FileAccess.READ)
	if tex == null or file == null:
		push_warning("Efecto no encontrado: " + sheet)
		_cache[sheet] = {}
		return {}
	var data: Dictionary = JSON.parse_string(file.get_as_text())
	var meta: Dictionary = data["meta"]["pixelfx"]
	var frame_size := Vector2(meta["frameSize"][0], meta["frameSize"][1])
	var pivot := Vector2(meta["pivot"][0], meta["pivot"][1])
	var sf := SpriteFrames.new()
	sf.remove_animation(&"default")
	sf.add_animation(&"play")
	sf.set_animation_speed(&"play", float(meta["fps"]))
	sf.set_animation_loop(&"play", bool(meta["loop"]))
	var frames: Array = data["frames"]
	for fr: Dictionary in frames:
		var r: Dictionary = fr["frame"]
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(r["x"], r["y"], r["w"], r["h"])
		sf.add_frame(&"play", at)
	var entry := {
		"frames": sf,
		"offset": frame_size * 0.5 - pivot,
		"fps": float(meta["fps"]),
		"loop": bool(meta["loop"]),
		"count": frames.size(),
		"pivot": pivot,
	}
	_cache[sheet] = entry
	return entry


## Duracion en segundos de un efecto (o de sus primeros `max_frames`).
func duration(sheet: String, max_frames: int = 0) -> float:
	var d := _load(sheet)
	if d.is_empty():
		return 0.0
	var n: int = d["count"] if max_frames <= 0 else mini(max_frames, int(d["count"]))
	return float(n) / float(d["fps"])


## Crea y reproduce un efecto. Opciones: rot, scale, flip, speed, max_frames, loop, behind, modulate, fade, parent.
## Devuelve el sprite (solo es necesario guardarlo para efectos en bucle).
func play(sheet: String, pos: Vector2, o: Dictionary = {}) -> AnimatedSprite2D:
	var d := _load(sheet)
	if d.is_empty():
		return null
	var loop: bool = o.get("loop", false)
	if not loop and active >= MAX_ACTIVE:
		return null
	var s := AnimatedSprite2D.new()
	s.sprite_frames = d["frames"]
	s.animation = &"play"
	s.centered = true
	s.offset = d["offset"]
	s.position = pos
	s.rotation = o.get("rot", 0.0)
	var sc: float = o.get("scale", 1.0)
	s.scale = Vector2(-sc if o.get("flip", false) else sc, sc)
	s.speed_scale = o.get("speed", 1.0)
	s.modulate = o.get("modulate", Color.WHITE)
	var parent: Node = o.get("parent", null)
	if parent == null:
		parent = back if o.get("behind", false) else front
	if parent == null:
		s.queue_free()
		return null
	parent.add_child(s)
	if loop:
		s.sprite_frames.set_animation_loop(&"play", true)
		s.play(&"play")
		return s
	active += 1
	s.tree_exited.connect(func() -> void: active -= 1)
	var max_frames: int = o.get("max_frames", 0)
	var fade: bool = o.get("fade", false)
	if max_frames > 0:
		s.frame_changed.connect(func() -> void:
			if s.frame >= max_frames - 1:
				if fade:
					var tw := s.create_tween()
					tw.tween_property(s, "modulate:a", 0.0, 0.2)
					tw.tween_callback(s.queue_free)
					s.pause()
				else:
					s.queue_free())
	s.animation_finished.connect(s.queue_free)
	s.play(&"play")
	return s


## Efecto de pantalla completa en bucle (lluvia, tormenta) anclado a la esquina superior izquierda.
func play_full(sheet: String, parent: Node) -> AnimatedSprite2D:
	var d := _load(sheet)
	if d.is_empty():
		return null
	var s := AnimatedSprite2D.new()
	s.sprite_frames = d["frames"]
	s.animation = &"play"
	s.centered = true
	s.offset = d["offset"]
	s.position = d["pivot"]
	parent.add_child(s)
	s.play(&"play")
	return s
