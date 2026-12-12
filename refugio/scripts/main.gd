class_name Main
extends Node2D
## Director del juego: construye el mapa, gestiona las fases (dia de construccion, cuenta atras,
## noche de oleada, mejoras), las hordas, la construccion, la camara, las luces y los efectos.

enum Phase { TITLE, BUILD, COUNTDOWN, WAVE, UPGRADE, GAMEOVER }

const BUILD_TIME := 30.0
const MAX_ZOMBIES := 46
const SPAWN_POINTS: Array[Vector2] = [
	Vector2(320, 16), Vector2(320, 384), Vector2(16, 200), Vector2(624, 200),
	Vector2(34, 34), Vector2(606, 34), Vector2(34, 366), Vector2(606, 366),
]
const BARREL_SPOTS: Array[Vector2] = [
	Vector2(220, 130), Vector2(430, 120), Vector2(180, 260), Vector2(470, 280),
	Vector2(260, 330), Vector2(400, 60), Vector2(120, 170),
]
const UPGRADES: Array[Dictionary] = [
	{"id": "dmg", "name": "MAS DANO", "desc": "+20% DANO\nDE TUS ARMAS"},
	{"id": "rate", "name": "CADENCIA", "desc": "+15% VELOCIDAD\nDE DISPARO"},
	{"id": "mag", "name": "CARGADORES", "desc": "+40% MUNICION\nRECARGA MAS RAPIDA"},
	{"id": "hp", "name": "VITALIDAD", "desc": "+30 VIDA MAXIMA\nY CURA TOTAL"},
	{"id": "boots", "name": "BOTAS", "desc": "+12% VELOCIDAD\nDE MOVIMIENTO"},
	{"id": "crit", "name": "PUNTERIA", "desc": "+10% PROBABILIDAD\nDE CRITICO"},
	{"id": "tdmg", "name": "TORRETAS+", "desc": "+30% DANO DE\nTORRETAS Y LLAMAS"},
	{"id": "bhp", "name": "REFUERZOS", "desc": "BARRICADAS CON\n+50% DE VIDA"},
	{"id": "core", "name": "BLINDAJE", "desc": "REFUGIO +200 VIDA\nY REPARACION TOTAL"},
	{"id": "shotgun", "name": "ESCOPETA", "desc": "NUEVA ARMA\nTECLA 2"},
	{"id": "smg", "name": "SUBFUSIL", "desc": "NUEVA ARMA\nTECLA 3"},
	{"id": "scrap", "name": "CHATARRA", "desc": "+60 AHORA Y\n+20% POR BAJA"},
	{"id": "medic", "name": "BOTIQUIN", "desc": "CURA TODO Y\nRECARGA ARMAS"},
]

var phase: Phase = Phase.TITLE
var wave: int = 0
var scrap: int = 0
var kills: int = 0
var timer: float = 0.0
var darkness: float = 0.0
var build_mode: bool = false
var build_idx: int = 0
var ghost_valid: bool = false
var st: Dictionary = {}
var cards: Array[Dictionary] = []
var banner_text: String = ""
var banner_t: float = 0.0
var banner_color: Color = Color.WHITE
var wave_total: int = 0
var test_cursor: Vector2 = Vector2.INF  ## solo para pruebas automaticas
var new_record: bool = false

var player: Player
var core: Structure
var hud: Hud
var cam: Camera2D
var world: Node2D
var entities: Node2D

var _mod: CanvasModulate
var _decals: Node2D
var _ground_fx: Node2D
var _fx_front: Node2D
var _ui_layer: CanvasLayer
var _weather_layer: CanvasLayer
var _rain: AnimatedSprite2D
var _storm: AnimatedSprite2D
var _ring: Node2D
var _ghost: Node2D
var _ghost_sprite: Sprite2D
var _ghost_barrel: Sprite2D
var _pending: Array[Dictionary] = []
var _queue: Array[String] = []
var _spawn_cd: float = 0.0
var _pickups: Array[Dictionary] = []
var _decal_list: Array[Sprite2D] = []
var _shake: float = 0.0
var _hs_id: int = 0
var _lights: int = 0
var _countdown_i: int = 4
var _place_cd: float = 0.0
var _repair_acc: float = 0.0
var _weather_wave: int = -1
var _thunder_t: float = 8.0
var _bolt_flash: float = 0.0
var _respawn_t: float = 0.0
var _auto_t: float = 0.0
var _frames_run: int = 0
var _rain_target: float = 0.0
var _storm_target: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_reset_stats()
	_build_world()
	Sfx.listener = cam
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	if Game.autotest and Game.show_mode != "title":
		start_game()
		_show_setup()
	if Game.interact_test:
		var t := SelfTest.new()
		t.main = self
		add_child(t)


func _show_setup() -> void:
	match Game.show_mode:
		"build":
			build_mode = true
			scrap = 200
			build_idx = 1
		"upgrade":
			wave = 2
			player.weapons_owned[1] = true
			_end_wave()
		"gameover":
			wave = 4
			kills = 57
			core_destroyed()


func _reset_stats() -> void:
	st = {"dmg_mult": 1.0, "rate_mult": 1.0, "mag_mult": 1.0, "reload_mult": 1.0, "crit": 0.06,
		"tdmg_mult": 1.0, "bhp_mult": 1.0, "core_hp": 600.0, "scrap_mult": 1.0}


# ---------------------------------------------------------------- mundo

func _build_world() -> void:
	world = Node2D.new()
	world.name = "World"
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)

	var ground := Sprite2D.new()
	ground.texture = Art.ground()
	ground.centered = false
	ground.z_index = -100
	world.add_child(ground)
	_decals = Node2D.new()
	_decals.z_index = -90
	world.add_child(_decals)
	_ring = Node2D.new()
	_ring.z_index = -80
	_ring.draw.connect(_draw_ring)
	world.add_child(_ring)
	_ground_fx = Node2D.new()
	_ground_fx.z_index = -70
	world.add_child(_ground_fx)
	entities = Node2D.new()
	entities.y_sort_enabled = true
	world.add_child(entities)
	_fx_front = Node2D.new()
	_fx_front.z_index = 40
	world.add_child(_fx_front)
	Fx.back = _ground_fx
	Fx.front = _fx_front

	_make_borders()
	_make_decor()

	core = _spawn_structure("core", Game.CORE_POS)
	for sx in [-32, 32]:
		var fire := Fx.play("campfire", Game.CORE_POS + Vector2(sx, 6), {"loop": true, "parent": entities, "scale": 0.5})
		if fire != null:
			fire.speed_scale = randf_range(0.9, 1.1)
		var l := PointLight2D.new()
		l.texture = Art.radial_light(128)
		l.texture_scale = 1.3
		l.energy = 0.9
		l.color = Color(1.0, 0.62, 0.28)
		l.position = Game.CORE_POS + Vector2(sx, -2)
		world.add_child(l)
	for p in BARREL_SPOTS:
		var b := Barrel.new()
		b.main = self
		b.position = p
		b.add_to_group("barrels")
		entities.add_child(b)

	player = Player.new()
	player.main = self
	player.position = Game.CORE_POS + Vector2(0, 30)
	player.died.connect(_on_player_died)
	entities.add_child(player)
	cam = Camera2D.new()
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 7.0
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = int(Game.WORLD.end.x)
	cam.limit_bottom = int(Game.WORLD.end.y)
	player.add_child(cam)
	cam.position = Vector2(0, -6)
	cam.make_current()

	_mod = CanvasModulate.new()
	_mod.color = Color(1, 1, 1)
	add_child(_mod)

	_weather_layer = CanvasLayer.new()
	_weather_layer.layer = 5
	add_child(_weather_layer)
	_rain = Fx.play_full("rain", _weather_layer)
	_storm = Fx.play_full("storm", _weather_layer)
	for s: AnimatedSprite2D in [_rain, _storm]:
		if s != null:
			s.modulate.a = 0.0

	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 10
	add_child(_ui_layer)
	hud = Hud.new()
	hud.main = self
	_ui_layer.add_child(hud)

	_ghost = Node2D.new()
	_ghost.z_index = 30
	_ghost_sprite = Sprite2D.new()
	_ghost_barrel = Sprite2D.new()
	_ghost_barrel.offset = Vector2(4, 0)
	_ghost_barrel.position = Vector2(0, -9)
	_ghost.add_child(_ghost_sprite)
	_ghost.add_child(_ghost_barrel)
	_ghost.visible = false
	world.add_child(_ghost)


func _make_borders() -> void:
	var body := StaticBody2D.new()
	body.collision_layer = Game.L_SOLID
	var r := Game.WORLD
	for rect in [Rect2(r.position.x - 20, r.position.y - 20, r.size.x + 40, 20), Rect2(r.position.x - 20, r.end.y, r.size.x + 40, 20),
			Rect2(r.position.x - 20, r.position.y, 20, r.size.y), Rect2(r.end.x, r.position.y, 20, r.size.y)]:
		var cs := CollisionShape2D.new()
		var rs := RectangleShape2D.new()
		rs.size = (rect as Rect2).size
		cs.shape = rs
		cs.position = (rect as Rect2).get_center()
		body.add_child(cs)
	world.add_child(body)


func _make_decor() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var placed: Array[Vector2] = []
	var tries := 0
	while placed.size() < 46 and tries < 600:
		tries += 1
		var p := Vector2(rng.randf_range(14, 626), rng.randf_range(20, 392))
		if p.distance_to(Game.CORE_POS) < 82.0:
			continue
		if absf(p.x - Game.CORE_POS.x) < 20.0 or absf(p.y - Game.CORE_POS.y) < 20.0:
			continue
		var clash := false
		for q in placed:
			if q.distance_to(p) < 20.0:
				clash = true
				break
		for b in BARREL_SPOTS:
			if b.distance_to(p) < 18.0:
				clash = true
		if clash:
			continue
		placed.append(p)
		var is_tree := rng.randf() < 0.6
		var body := StaticBody2D.new()
		body.collision_layer = Game.L_SOLID
		var cs := CollisionShape2D.new()
		var rs := RectangleShape2D.new()
		rs.size = Vector2(5, 4) if is_tree else Vector2(11, 5)
		cs.shape = rs
		cs.position = Vector2(0, -2)
		body.add_child(cs)
		var sp := Sprite2D.new()
		sp.texture = Art.get_tex("tree" if is_tree else "rock")
		sp.offset = Vector2(0, -float(sp.texture.get_height()) * 0.5 + 1.0)
		body.add_child(sp)
		body.position = p
		entities.add_child(body)


func _spawn_structure(kind: String, pos: Vector2) -> Structure:
	var s := Structure.new()
	s.position = pos
	s.setup(kind, self)
	entities.add_child(s)
	return s


func _draw_ring() -> void:
	if not build_mode:
		return
	var segs := 120
	for i in segs:
		if i % 2 == 0:
			var a0 := TAU * i / segs
			var a1 := TAU * (i + 1) / segs
			_ring.draw_line(Game.CORE_POS + Vector2.from_angle(a0) * Game.BUILD_RADIUS * Vector2(1, 0.8),
				Game.CORE_POS + Vector2.from_angle(a1) * Game.BUILD_RADIUS * Vector2(1, 0.8), Color(0.5, 1.0, 0.7, 0.35), 1.0)


# ---------------------------------------------------------------- flujo de partida

func start_game() -> void:
	for n in get_tree().get_nodes_in_group("zombies"):
		n.queue_free()
	for n in get_tree().get_nodes_in_group("structures"):
		if n != core:
			n.queue_free()
	for pk in _pickups:
		(pk["node"] as Node).queue_free()
	_pickups.clear()
	_pending.clear()
	_queue.clear()
	_reset_stats()
	if core == null or not is_instance_valid(core) or core.hp <= 0.0 or core.max_hp != float(st["core_hp"]):
		if core != null and is_instance_valid(core):
			core.queue_free()
		core = _spawn_structure("core", Game.CORE_POS)
	core.max_hp = float(st["core_hp"])
	core.hp = core.max_hp
	wave = Game.start_wave - 1
	kills = 0
	scrap = 90 + (Game.start_wave - 1) * 60
	new_record = false
	player.max_hp = 100.0
	player.speed_mult = 1.0
	player.reset_loadout()
	player.respawn(Game.CORE_POS + Vector2(0, 30))
	Engine.time_scale = 1.0
	build_mode = false
	_begin_build()


func _begin_build() -> void:
	wave += 1
	phase = Phase.BUILD
	timer = BUILD_TIME
	var bonus := 25 + wave * 6
	scrap += bonus
	banner("DIA %d - PREPARA LA DEFENSA" % wave, 3.0, Color(1.0, 0.9, 0.5))
	popup(player.global_position + Vector2(0, -22), "+%d CHATARRA" % bonus, Color(1.0, 0.85, 0.3))
	for i in 3:
		player.ammo[i] = int(ceil(float(Game.WEAPONS[i]["mag"]) * float(st["mag_mult"])))
	player.reloading = false
	_set_weather()


func _begin_countdown() -> void:
	phase = Phase.COUNTDOWN
	build_mode = false
	_ghost.visible = false
	_ring.queue_redraw()
	timer = 3.0
	_countdown_i = 4
	Fx.play("countdown", Vector2(160, 70), {"parent": _ui_layer, "max_frames": 75})
	banner_t = 0.0


func _begin_wave() -> void:
	phase = Phase.WAVE
	_queue = _compose_wave(wave)
	wave_total = _queue.size()
	_spawn_cd = 0.5
	Sfx.play("horn", -2.0)
	banner("OLEADA %d" % wave, 2.5, Color(1.0, 0.45, 0.35))


func _compose_wave(w: int) -> Array[String]:
	var q: Array[String] = []
	for i in 6 + w * 3:
		q.append("walker")
	if w >= 2:
		for i in 2 + w:
			q.append("runner")
	if w >= 3:
		for i in 1 + floori(w / 2.0):
			q.append("bloater")
	if w >= 5:
		for i in 1 + floori((w - 5) / 2.0):
			q.append("brute")
	q.shuffle()
	return q


func _end_wave() -> void:
	Sfx.play("card")
	Fx.play("wave_clear", Vector2(160, 26), {"parent": _ui_layer, "max_frames": 52})
	if Game.save_best(wave, kills):
		new_record = true
	_roll_cards()
	phase = Phase.UPGRADE


func _roll_cards() -> void:
	var pool: Array[Dictionary] = []
	for u in UPGRADES:
		if u["id"] == "shotgun" and player.weapons_owned[1]:
			continue
		if u["id"] == "smg" and player.weapons_owned[2]:
			continue
		pool.append(u)
	pool.shuffle()
	cards.clear()
	# garantiza que las armas nuevas se ofrezcan pronto
	var want := ""
	if wave >= 1 and not player.weapons_owned[1]:
		want = "shotgun"
	elif wave >= 2 and not player.weapons_owned[2]:
		want = "smg"
	if want != "" and randf() < 0.7:
		for u in pool:
			if u["id"] == want:
				cards.append(u)
				pool.erase(u)
				break
	while cards.size() < 3 and not pool.is_empty():
		cards.append(pool.pop_back())
	cards.shuffle()


func pick_card(i: int) -> void:
	if phase != Phase.UPGRADE or i < 0 or i >= cards.size():
		return
	var id: String = cards[i]["id"]
	match id:
		"dmg": st["dmg_mult"] = float(st["dmg_mult"]) * 1.2
		"rate": st["rate_mult"] = float(st["rate_mult"]) * 1.15
		"mag":
			st["mag_mult"] = float(st["mag_mult"]) * 1.4
			st["reload_mult"] = float(st["reload_mult"]) * 0.8
		"hp":
			player.max_hp += 30.0
			player.hp = player.max_hp
		"boots": player.speed_mult *= 1.12
		"crit": st["crit"] = float(st["crit"]) + 0.1
		"tdmg": st["tdmg_mult"] = float(st["tdmg_mult"]) * 1.3
		"bhp":
			st["bhp_mult"] = float(st["bhp_mult"]) * 1.5
			for s: Node in get_tree().get_nodes_in_group("structures"):
				var sc := s as Structure
				if sc.kind == "barricade":
					sc.max_hp *= 1.5
					sc.hp *= 1.5
		"core":
			st["core_hp"] = float(st["core_hp"]) + 200.0
			core.max_hp += 200.0
			core.hp = core.max_hp
		"shotgun": player.weapons_owned[1] = true
		"smg": player.weapons_owned[2] = true
		"scrap":
			scrap += 60
			st["scrap_mult"] = float(st["scrap_mult"]) + 0.2
		"medic":
			player.hp = player.max_hp
	Sfx.play("pickup")
	Fx.play("level_up", player.global_position, {"max_frames": 50, "fade": true})
	_begin_build()


func _on_player_died() -> void:
	_respawn_t = 5.0
	scrap = int(scrap * 0.8)
	banner("HAS CAIDO: -20% CHATARRA", 2.5, Color(1.0, 0.4, 0.4))


func core_destroyed() -> void:
	if phase == Phase.GAMEOVER:
		return
	phase = Phase.GAMEOVER
	build_mode = false
	_ghost.visible = false
	Sfx.play("gameover", 2.0)
	explode(core.global_position + Vector2(0, -6), 70.0, 200.0, 0.0, 0.0, "barrel", "explode")
	core.visible = false
	core.process_mode = Node.PROCESS_MODE_DISABLED
	core.collision_layer = 0
	if Game.save_best(wave, kills):
		new_record = true
	Engine.time_scale = 0.35
	get_tree().create_timer(1.6, true, false, true).timeout.connect(func() -> void: Engine.time_scale = 1.0)


# ---------------------------------------------------------------- bucle principal

func _process(delta: float) -> void:
	_frames_run += 1
	if Input.is_action_just_pressed("pause") and phase != Phase.TITLE and phase != Phase.GAMEOVER:
		get_tree().paused = not get_tree().paused
		Sfx.play("select")
	if get_tree().paused:
		if Input.is_action_just_pressed("skip"):
			get_tree().paused = false
			Engine.time_scale = 1.0
			phase = Phase.TITLE
		hud.queue_redraw()
		return
	if Game.autotest:
		_autotest(delta)
	if Game.shot_dir != "" and _frames_run in Game.shot_frames:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/shot_%05d.png" % [Game.shot_dir, _frames_run])
	_update_daylight(delta)
	_update_camera(delta)
	banner_t = maxf(0.0, banner_t - delta)
	match phase:
		Phase.TITLE:
			if Input.is_action_just_pressed("skip") or Input.is_action_just_pressed("fire"):
				Sfx.play("card")
				start_game()
		Phase.BUILD:
			timer -= delta
			if timer <= 0.0 or Input.is_action_just_pressed("skip"):
				_begin_countdown()
			_update_build(delta)
		Phase.COUNTDOWN:
			var before := int(ceil(timer))
			timer -= delta
			var now := int(ceil(timer))
			if now != before and now >= 1:
				Sfx.play("countdown", -4.0)
			if timer <= 0.0:
				Sfx.play("go", -2.0)
				_begin_wave()
			_update_build(delta)
		Phase.WAVE:
			_update_spawns(delta)
			_update_build(delta)
			if _queue.is_empty() and _pending.is_empty() and get_tree().get_nodes_in_group("zombies").is_empty():
				_end_wave()
		Phase.UPGRADE:
			for i in 3:
				if Input.is_action_just_pressed("slot_%d" % (i + 1)):
					pick_card(i)
					break
		Phase.GAMEOVER:
			if Input.is_action_just_pressed("skip"):
				start_game()
	if phase != Phase.TITLE and phase != Phase.GAMEOVER:
		_update_player_extras(delta)
	_update_pickups(delta)
	_update_weather(delta)
	hud.queue_redraw()


func _update_player_extras(delta: float) -> void:
	if not player.alive:
		_respawn_t -= delta
		if _respawn_t <= 0.0:
			player.respawn(Game.CORE_POS + Vector2(0, 30))
			Fx.play("collect", player.global_position, {"max_frames": 24})
	# reparacion manteniendo E cerca de una estructura danada
	if player.alive and player.repairing:
		var best: Structure = null
		var bd := 34.0
		for s: Node in get_tree().get_nodes_in_group("structures"):
			var sc := s as Structure
			if sc.kind == "mine" or sc.hp >= sc.max_hp:
				continue
			var d := sc.global_position.distance_to(player.global_position)
			if d < bd:
				bd = d
				best = sc
		if best != null and scrap > 0:
			_repair_acc += delta * 28.0
			var amt := floorf(_repair_acc)
			if amt >= 1.0:
				_repair_acc -= amt
				var need := minf(amt, best.max_hp - best.hp)
				var cost := int(ceil(need / 6.0))
				if cost > scrap:
					need = float(scrap) * 6.0
					cost = scrap
				best.repair(need)
				scrap -= cost
				if int(Time.get_ticks_msec() / 120) % 3 == 0:
					Fx.play("collect", best.global_position + Vector2(randf_range(-6, 6), -6), {"scale": 0.4, "max_frames": 12, "fade": true})
					Sfx.play("coin", -16.0, best.global_position, 0.8)


func _update_daylight(delta: float) -> void:
	var target := 0.0
	match phase:
		Phase.WAVE: target = 1.0
		Phase.COUNTDOWN: target = 0.5
		Phase.GAMEOVER: target = 0.85
	darkness = move_toward(darkness, target, delta * 0.4)
	var day := Color(1.0, 0.97, 0.9)
	var night := Color(0.25, 0.29, 0.47)
	var c := day.lerp(night, darkness)
	if _bolt_flash > 0.0:
		_bolt_flash = maxf(0.0, _bolt_flash - delta * 3.0)
		c = c.lerp(Color(1.4, 1.4, 1.6), _bolt_flash * 0.8)
	_mod.color = c


func _update_camera(delta: float) -> void:
	_shake = move_toward(_shake, 0.0, delta * 16.0)
	cam.offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).round() * _shake


func _set_weather() -> void:
	if wave >= 6:
		_rain_target = 0.8
		_storm_target = 0.8
	elif wave >= 3:
		_rain_target = 0.7
		_storm_target = 0.0
	else:
		_rain_target = 0.0
		_storm_target = 0.0


func _update_weather(delta: float) -> void:
	# la lluvia solo cae de noche (durante la cuenta atras y la oleada)
	var on := phase == Phase.WAVE or phase == Phase.COUNTDOWN or phase == Phase.GAMEOVER
	var r := _rain_target if on else 0.0
	var s := _storm_target if on else 0.0
	if _rain != null:
		_rain.modulate.a = move_toward(_rain.modulate.a, r * (1.0 - s), delta * 0.6)
	if _storm != null:
		_storm.modulate.a = move_toward(_storm.modulate.a, s, delta * 0.6)
	Sfx.set_rain(maxf(_rain.modulate.a if _rain != null else 0.0, _storm.modulate.a if _storm != null else 0.0))
	if s > 0.5 and phase == Phase.WAVE:
		_thunder_t -= delta
		if _thunder_t <= 0.0:
			_thunder_t = randf_range(6.0, 14.0)
			_bolt_flash = 1.0
			shake(1.5)
			get_tree().create_timer(randf_range(0.2, 0.9), false).timeout.connect(func() -> void: Sfx.play("thunder", -2.0))


# ---------------------------------------------------------------- hordas

func _update_spawns(delta: float) -> void:
	for i in range(_pending.size() - 1, -1, -1):
		var p := _pending[i]
		p["t"] = float(p["t"]) - delta
		if float(p["t"]) <= 0.0:
			_spawn_zombie(String(p["kind"]), p["pos"] as Vector2)
			_pending.remove_at(i)
	if _queue.is_empty():
		return
	_spawn_cd -= delta
	var alive := get_tree().get_nodes_in_group("zombies").size() + _pending.size()
	if _spawn_cd <= 0.0 and alive < MAX_ZOMBIES:
		var interval := clampf(22.0 / float(maxi(wave_total, 1)), 0.22, 1.4)
		_spawn_cd = interval * randf_range(0.6, 1.4)
		var kind: String = _queue.pop_back()
		var at := SPAWN_POINTS[randi() % SPAWN_POINTS.size()] + Vector2(randf_range(-8, 8), randf_range(-6, 6))
		Fx.play("spawn_rift", at, {"behind": true, "max_frames": 40, "fade": true, "speed": 1.4})
		_pending.append({"t": 0.55, "kind": kind, "pos": at})


func _spawn_zombie(kind: String, at: Vector2) -> void:
	var z := Zombie.new()
	z.main = self
	z.position = at
	z.setup(kind, wave)
	entities.add_child(z)
	if kind == "brute":
		Sfx.play("roar", -2.0, at)


func zombie_died(z: Zombie, crit: bool) -> void:
	kills += 1
	var gain := int(round(float(z.scrap_value) * float(st["scrap_mult"])))
	scrap += gain
	popup(z.global_position + Vector2(0, -16), "+%d" % gain, Color(1.0, 0.85, 0.3))
	var heavy := z.kind == "brute" or z.kind == "bloater"
	if heavy:
		Fx.play("coin_drop", z.global_position, {"max_frames": 40, "fade": true})
	else:
		Fx.play("poof", z.global_position, {"max_frames": 18, "fade": true, "scale": 0.8})
	Sfx.play("scream" if z.kind == "runner" else "hit", -4.0, z.global_position)
	Sfx.play("coin", -14.0, z.global_position)
	add_decal(z.global_position)
	if crit:
		hitstop(0.035)
	if z.kind == "bloater":
		explode(z.global_position, 34.0, 38.0, 22.0, 16.0, "explosion", "explode")
	if z.kind == "brute":
		shake(4.0)
		hitstop(0.07)
		_drop_medkit(z.global_position)
	elif randf() < 0.07:
		_drop_medkit(z.global_position)


func _drop_medkit(pos: Vector2) -> void:
	var s := Fx.play("medkit", pos, {"loop": true, "parent": entities, "scale": 0.6})
	if s != null:
		_pickups.append({"node": s, "t": 25.0})


func _update_pickups(delta: float) -> void:
	for i in range(_pickups.size() - 1, -1, -1):
		var pk := _pickups[i]
		var n := pk["node"] as Node2D
		if not is_instance_valid(n):
			_pickups.remove_at(i)
			continue
		pk["t"] = float(pk["t"]) - delta
		if float(pk["t"]) < 4.0:
			n.visible = int(Time.get_ticks_msec() / 120) % 2 == 0
		if player.alive and n.global_position.distance_to(player.global_position) < 11.0:
			player.heal(35.0)
			Sfx.play("pickup", -2.0)
			Fx.play("collect", n.global_position + Vector2(0, -6), {"max_frames": 24})
			popup(n.global_position + Vector2(0, -14), "+35 VIDA", Color(0.5, 1.0, 0.6))
			n.queue_free()
			_pickups.remove_at(i)
		elif float(pk["t"]) <= 0.0:
			n.queue_free()
			_pickups.remove_at(i)


# ---------------------------------------------------------------- combate

## Disparo instantaneo en el plano del suelo. `height` solo eleva los efectos visuales.
func hitscan(from: Vector2, dir: Vector2, reach: float, dmg: float, crit: bool, col: Color, _shooter: Node, height: float = 6.0) -> void:
	var space := get_world_2d().direct_space_state
	var end := from + dir * reach
	var q := PhysicsRayQueryParameters2D.create(from, end, Game.L_SOLID | Game.L_ZOMBIE | Game.L_BARREL)
	var hit := space.intersect_ray(q)
	var lift := Vector2(0, -height)
	if not hit.is_empty():
		end = hit["position"]
		var c: Object = hit["collider"]
		if c is Zombie or c is Barrel:
			c.call("hurt", dmg, dir, crit)
			var flip := dir.x < 0.0
			Fx.play("crit" if crit else "hit_blood", end + lift, {"flip": flip, "max_frames": 14 if crit else 0})
			if crit:
				Sfx.play("crit", -6.0, end)
				shake(1.2)
		else:
			Fx.play("hit_spark", end + lift, {"flip": dir.x < 0.0})
	_tracer(from + lift, end + lift, col)


func _tracer(a: Vector2, b: Vector2, col: Color) -> void:
	if a.distance_to(b) < 4.0:
		return
	var l := Line2D.new()
	l.width = 1.0
	l.default_color = col
	l.add_point(a + (b - a).normalized() * 3.0)
	l.add_point(b)
	_fx_front.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "modulate:a", 0.0, 0.07)
	tw.tween_callback(l.queue_free)


func explode(pos: Vector2, radius: float, dmg_z: float, dmg_s: float, dmg_p: float, sheet: String, snd: String) -> void:
	var frames := 56 if sheet == "explosion" else 50
	Fx.play(sheet, pos, {"max_frames": frames, "fade": true})
	flash_light(pos + Vector2(0, -8), Color(1.0, 0.65, 0.3), 2.2, 2.4, 0.5)
	Sfx.play(snd, 2.0, pos)
	shake(5.0 if sheet == "barrel" else 3.5)
	hitstop(0.06)
	for n: Node in get_tree().get_nodes_in_group("zombies"):
		var z := n as Zombie
		if z.dead:
			continue
		var d := z.global_position.distance_to(pos)
		if d < radius:
			z.hurt(dmg_z * (1.0 - 0.5 * d / radius), (z.global_position - pos), false)
	for n: Node in get_tree().get_nodes_in_group("structures"):
		var s := n as Structure
		var d := s.global_position.distance_to(pos)
		if d < radius and dmg_s > 0.0 and s.kind != "mine":
			s.take_damage(dmg_s * (1.0 - d / radius), pos)
	for n: Node in get_tree().get_nodes_in_group("barrels"):
		var b := n as Barrel
		if b.global_position.distance_to(pos) < radius and b.global_position.distance_to(pos) > 1.0:
			var id := b.get_instance_id()
			get_tree().create_timer(0.12, false).timeout.connect(func() -> void:
				var other := instance_from_id(id) as Barrel
				if other != null:
					other.detonate())
	if player.alive and dmg_p > 0.0 and player.global_position.distance_to(pos) < radius:
		player.take_damage(dmg_p, pos)
		player.velocity += (player.global_position - pos).normalized() * 140.0


func flash_light(pos: Vector2, col: Color, energy: float, size: float, time: float) -> void:
	if _lights >= 20:
		return
	_lights += 1
	var l := PointLight2D.new()
	l.texture = Art.radial_light(128)
	l.color = col
	l.energy = energy
	l.texture_scale = size
	l.position = pos
	_fx_front.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "energy", 0.0, time)
	tw.tween_callback(func() -> void:
		_lights -= 1
		l.queue_free())


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func hitstop(t: float) -> void:
	_hs_id += 1
	var id := _hs_id
	Engine.time_scale = 0.05
	await get_tree().create_timer(t, true, false, true).timeout
	if id == _hs_id and phase != Phase.GAMEOVER:
		Engine.time_scale = 1.0


func add_decal(pos: Vector2) -> void:
	var s := Sprite2D.new()
	s.texture = Art.get_tex("blood_%d" % (randi() % 3))
	s.position = pos + Vector2(randf_range(-3, 3), randf_range(-2, 2))
	s.modulate.a = 0.85
	_decals.add_child(s)
	_decal_list.append(s)
	if _decal_list.size() > 110:
		_decal_list.pop_front().queue_free()


func popup(pos: Vector2, text: String, col: Color) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Game.mini_font)
	l.add_theme_font_size_override("font_size", 5)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 1)
	l.position = (pos - Vector2(text.length() * 2, 4)).round()
	l.z_index = 60
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_front.add_child(l)
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 12.0, 0.7)
	tw.tween_property(l, "modulate:a", 0.0, 0.7).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)


func banner(text: String, time: float, col: Color) -> void:
	banner_text = text
	banner_t = time
	banner_color = col


# ---------------------------------------------------------------- construccion

func _update_build(delta: float) -> void:
	_place_cd = maxf(0.0, _place_cd - delta)
	if Input.is_action_just_pressed("build") and player.alive:
		build_mode = not build_mode
		Sfx.play("select", -4.0)
		_ring.queue_redraw()
	if not build_mode:
		_ghost.visible = false
		return
	for i in Game.BUILDABLES.size():
		if Input.is_action_just_pressed("slot_%d" % (i + 1)):
			build_idx = i
			Sfx.play("select", -6.0)
	if Input.is_action_just_pressed("next_item"):
		build_idx = (build_idx + 1) % Game.BUILDABLES.size()
	if Input.is_action_just_pressed("prev_item"):
		build_idx = (build_idx + Game.BUILDABLES.size() - 1) % Game.BUILDABLES.size()
	var item: Dictionary = Game.BUILDABLES[build_idx]
	var id: String = item["id"]
	var aim_pos := _aim_point()
	var snapped_pos := Vector2(roundf(aim_pos.x / Game.GRID) * Game.GRID, roundf(aim_pos.y / Game.GRID) * Game.GRID)
	_ghost.position = snapped_pos
	_ghost.visible = true
	_ghost_sprite.texture = Art.get_tex("mine_0" if id == "mine" else id)
	_ghost_sprite.offset = Vector2(0, -float(_ghost_sprite.texture.get_height()) * 0.5 + 1.0)
	_ghost_barrel.visible = id.begins_with("turret")
	if _ghost_barrel.visible:
		_ghost_barrel.texture = Art.get_tex("barrel_mg" if id == "turret_mg" else "barrel_flame")
	ghost_valid = _can_place(id, snapped_pos) and scrap >= int(item["cost"])
	_ghost.modulate = Color(0.6, 1.0, 0.7, 0.7) if ghost_valid else Color(1.0, 0.4, 0.4, 0.6)
	if Input.is_action_pressed("fire") and _place_cd <= 0.0:
		_place_cd = 0.14
		if ghost_valid:
			scrap -= int(item["cost"])
			var s := _spawn_structure(id, snapped_pos)
			s.name = id
			Sfx.play("build", -2.0, snapped_pos)
			Fx.play("poof", snapped_pos + Vector2(0, 2), {"scale": 0.6, "max_frames": 14, "fade": true, "behind": true})
		else:
			Sfx.play("deny", -6.0)
	if Input.is_action_just_pressed("sell"):
		_try_sell(aim_pos)


func _aim_point() -> Vector2:
	if test_cursor != Vector2.INF:
		return test_cursor
	if player.using_pad:
		return player.global_position + player.aim * 24.0
	return get_global_mouse_position()


func _can_place(id: String, pos: Vector2) -> bool:
	if pos.distance_to(Game.CORE_POS) > Game.BUILD_RADIUS:
		return false
	if not Game.WORLD.grow(-10.0).has_point(pos):
		return false
	var size: Vector2 = Structure.DEFS[id]["size"]
	if size == Vector2.ZERO:
		size = Vector2(6, 6)
	var rs := RectangleShape2D.new()
	rs.size = size
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = rs
	q.transform = Transform2D(0.0, pos + Vector2(0, -size.y * 0.5))
	q.collision_mask = Game.L_SOLID | Game.L_STRUCT | Game.L_BARREL | Game.L_PLAYER | Game.L_ZOMBIE
	var hits := get_world_2d().direct_space_state.intersect_shape(q, 4)
	if not hits.is_empty():
		return false
	# no se apilan minas ni estructuras sin colision
	for n: Node in get_tree().get_nodes_in_group("structures"):
		if (n as Structure).kind == "mine" and (n as Node2D).global_position.distance_to(pos) < 8.0:
			return false
	return true


func _try_sell(at: Vector2) -> void:
	var best: Structure = null
	var bd := 14.0
	for n: Node in get_tree().get_nodes_in_group("structures"):
		var s := n as Structure
		if s.kind == "core":
			continue
		var d := (s.global_position + Vector2(0, -5)).distance_to(at)
		if d < bd:
			bd = d
			best = s
	if best == null:
		return
	var back := best.refund()
	scrap += back
	popup(best.global_position + Vector2(0, -14), "+%d" % back, Color(1.0, 0.85, 0.3))
	Fx.play("poof", best.global_position + Vector2(0, -2), {"scale": 0.6, "max_frames": 14, "fade": true})
	Sfx.play("sell", -2.0, best.global_position)
	best.queue_free()


func world_to_screen(p: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform() * p


# ---------------------------------------------------------------- prueba automatica

func _autotest(delta: float) -> void:
	_auto_t += delta
	if Game.autotest_frames > 0 and _frames_run >= Game.autotest_frames:
		print("AUTOTEST wave=%d kills=%d scrap=%d core=%.0f player=%.0f zombies=%d fps=%d" % [wave, kills, scrap, core.hp,
			player.hp, get_tree().get_nodes_in_group("zombies").size(), Engine.get_frames_per_second()])
		get_tree().quit(0)
		return
	if Game.show_mode != "" or Game.interact_test:
		return
	if phase == Phase.BUILD:
		if not get_meta("auto_built", false) or int(get_meta("auto_wave", 0)) != wave:
			set_meta("auto_built", true)
			set_meta("auto_wave", wave)
			var spots: Array[Vector2] = [Vector2(-40, -40), Vector2(40, -40), Vector2(-40, 40), Vector2(40, 40), Vector2(0, -56), Vector2(0, 56)]
			var ids := ["turret_mg", "barricade", "turret_flame", "mine", "barricade", "turret_mg"]
			for i in spots.size():
				var cost := 0
				for b in Game.BUILDABLES:
					if b["id"] == ids[i]:
						cost = int(b["cost"])
				var p := Game.CORE_POS + spots[i]
				if scrap >= cost and _can_place(ids[i], p):
					scrap -= cost
					_spawn_structure(ids[i], p)
		timer = minf(timer, 1.0)
	if phase == Phase.UPGRADE:
		pick_card(0)
	if phase == Phase.WAVE and player.alive:
		var best: Zombie = null
		var bd := 1e9
		for n: Node in get_tree().get_nodes_in_group("zombies"):
			var z := n as Zombie
			var d := z.global_position.distance_to(player.global_position)
			if d < bd and not z.dead:
				bd = d
				best = z
		if best != null and Game.passive:
			player.forced_aim = (best.global_position - player.global_position).normalized()
			Input.action_release("fire")
		elif best != null:
			player.forced_aim = (best.global_position - player.global_position).normalized()
			Input.action_press("fire")
		else:
			Input.action_release("fire")
