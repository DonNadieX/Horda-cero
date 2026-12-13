extends Node3D
## ARENA DE CUBOS - prototipo gris.
## Idea: partidas de 3 minutos. Te mueves, saltas (al aterrizar lanzas una onda),
## esquivas, y tus disparos son automaticos. Matas cubos -> gemas -> mejoras.
## Todo son cubos y planos: lo unico que importa es si el bucle engancha.

const ARENA := 38.0
const MAX_ENEMIES := 380
const RUN_TIME := 180.0
const GROUND_Y := 0.5

enum State { PLAY, LEVELUP, DEAD, WON }

const KINDS := {
	"grunt": {"color": Color(0.9, 0.25, 0.25), "size": 1.0, "hp": 22.0, "speed": 3.3, "dmg": 6.0, "xp": 1},
	"fast": {"color": Color(1.0, 0.6, 0.1), "size": 0.7, "hp": 11.0, "speed": 6.2, "dmg": 4.0, "xp": 1},
	"tank": {"color": Color(0.55, 0.25, 0.85), "size": 1.9, "hp": 120.0, "speed": 1.9, "dmg": 14.0, "xp": 6},
	"boss": {"color": Color(0.95, 0.1, 0.55), "size": 5.0, "hp": 2200.0, "speed": 2.3, "dmg": 25.0, "xp": 40},
}

const UPGRADES := [
	{"id": "dmg", "name": "+25% DAÑO", "desc": "Todo pega más fuerte"},
	{"id": "rate", "name": "+20% CADENCIA", "desc": "Disparas más rápido"},
	{"id": "multi", "name": "+1 PROYECTIL", "desc": "Abanico de disparos"},
	{"id": "pierce", "name": "+1 PERFORACIÓN", "desc": "Las balas atraviesan cubos"},
	{"id": "orbit", "name": "+1 CUBO ORBITAL", "desc": "Un cubo gira y golpea a tu alrededor"},
	{"id": "speed", "name": "+12% VELOCIDAD", "desc": "Te mueves más rápido"},
	{"id": "slam", "name": "ONDA MAYOR", "desc": "Al aterrizar: +30% radio y daño"},
	{"id": "magnet", "name": "IMÁN", "desc": "+50% alcance para recoger gemas"},
	{"id": "dash", "name": "ESQUIVA RÁPIDA", "desc": "-25% de enfriamiento"},
	{"id": "heal", "name": "REPARAR", "desc": "Curas 40 PV y +20 PV máx"},
]

class Enemy:
	var node: Node3D
	var mesh: MeshInstance3D
	var kind: String
	var hp: float
	var speed: float
	var radius: float
	var half: float
	var dmg: float
	var xp: int
	var flash: float = 0.0
	var kv: Vector3 = Vector3.ZERO
	var orb_cd: float = 0.0
	var mat: Material
	var phase_t: float = 0.0
	var dash_dir: Vector3 = Vector3.ZERO
	var alive: bool = true
	var id: int = 0

class Proj:
	var node: Node3D
	var vel: Vector3
	var dmg: float
	var pierce: int
	var life: float = 1.3
	var hit: Dictionary = {}

class Gem:
	var node: Node3D
	var value: int
	var fly: bool = false
	var speed: float = 6.0

class Fx:
	var node: Node3D
	var kind: String
	var life: float
	var max_life: float
	var vel: Vector3 = Vector3.ZERO
	var spin: Vector3 = Vector3.ZERO
	var size: float = 1.0

var state: State = State.PLAY
var t: float = 0.0
var kills: int = 0
var level: int = 1
var xp: int = 0
var xp_need: int = 5
var hp: float = 100.0
var max_hp: float = 100.0

# --- jugador
var player: Node3D
var pmesh: MeshInstance3D
var vel_h: Vector3 = Vector3.ZERO
var vy: float = 0.0
var on_ground: bool = true
var fall_peak: float = 0.0
var face: Vector3 = Vector3(0, 0, -1)
var dash_t: float = 0.0
var dash_cd: float = 0.0
var dash_dir: Vector3 = Vector3.ZERO
var inv: float = 0.0
var trail_t: float = 0.0
var squash: float = 0.0
var prev_jump: bool = false
var prev_dash: bool = false

# --- estadisticas mejorables
var dmg_mult: float = 1.0
var fire_cd: float = 0.32
var proj_count: int = 1
var pierce: int = 1
var orbitals: int = 0
var move_speed: float = 9.0
var slam_mult: float = 1.0
var magnet: float = 4.0
var dash_cd_max: float = 0.9

var fire_t: float = 0.0
var orb_nodes: Array[Node3D] = []
var enemies: Array[Enemy] = []
var projs: Array[Proj] = []
var gems: Array[Gem] = []
var fxs: Array[Fx] = []
var next_id: int = 1
var spawn_acc: float = 0.0
var swarm_t: float = 20.0
var boss_spawned: bool = false
var boss_ref: Enemy = null

var hitstop: float = 0.0
var shake: float = 0.0
var cam: Camera3D
var cam_pos: Vector3

var _mats: Dictionary = {}
var _meshes: Dictionary = {}
var rng := RandomNumberGenerator.new()

# --- UI
var ui: CanvasLayer
var lbl_top: Label
var lbl_time: Label
var lbl_dash: Label
var lbl_banner: Label
var banner_t: float = 0.0
var bar_hp: ColorRect
var bar_xp: ColorRect
var red_flash: ColorRect
var panel_up: Control
var cards: Array[Button] = []
var choices: Array[Dictionary] = []
var panel_end: Label

# --- pruebas
var bot: bool = false
var bot_speed: float = 1.0
var bot_limit: float = 0.0
var shot_times: Array[float] = []
var shot_dir: String = ""
var bot_jump_t: float = 0.0


func _ready() -> void:
	rng.randomize()
	_parse_args()
	_build_world()
	_build_ui()
	_banner("WASD mover · ESPACIO saltar (al aterrizar lanzas una onda) · SHIFT esquivar", 7.0)


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autotest"):
			bot = true
			bot_limit = float(a.get_slice("=", 1)) if "=" in a else 200.0
		elif a.begins_with("--start="):
			t = float(a.get_slice("=", 1))
		elif a.begins_with("--speed="):
			bot_speed = float(a.get_slice("=", 1))
		elif a.begins_with("--shots="):
			for s in a.get_slice("=", 1).split(","):
				shot_times.append(float(s))
		elif a.begins_with("--shotdir="):
			shot_dir = a.get_slice("=", 1)
	if bot:
		Engine.time_scale = bot_speed
		rng.seed = 1234


# ============================================================ construccion
func mat(c: Color, emit: bool = false) -> StandardMaterial3D:
	var key := "%s%s" % [c, emit]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	if emit:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 0.9
	_mats[key] = m
	return m


func box_mesh(size: Vector3) -> BoxMesh:
	var key := str(size)
	if _meshes.has(key):
		return _meshes[key]
	var bm := BoxMesh.new()
	bm.size = size
	_meshes[key] = bm
	return bm


func make_box(size: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = box_mesh(size)
	mi.material_override = m
	return mi


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.09, 0.1, 0.13)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.7)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, 32, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)

	# suelo con cuadricula para sentir el movimiento
	var plane := PlaneMesh.new()
	plane.size = Vector2(ARENA * 2.0, ARENA * 2.0)
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
void fragment() {
	vec2 p = UV * 76.0;
	vec2 g = abs(fract(p - 0.5) - 0.5) / fwidth(p);
	float l = clamp(min(g.x, g.y), 0.0, 1.0);
	vec2 q = UV * 76.0 / 4.0;
	vec2 g2 = abs(fract(q - 0.5) - 0.5) / fwidth(q);
	float l2 = clamp(min(g2.x, g2.y), 0.0, 1.0);
	vec3 base = mix(vec3(0.30, 0.31, 0.34), vec3(0.20, 0.21, 0.24), 1.0 - l);
	base = mix(vec3(0.12, 0.13, 0.16), base, l2 * 0.6 + 0.4);
	ALBEDO = base;
	ROUGHNESS = 1.0;
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	var floor_mi := MeshInstance3D.new()
	floor_mi.mesh = plane
	floor_mi.material_override = sm
	add_child(floor_mi)

	# muros bajos
	var wm := mat(Color(0.16, 0.17, 0.2))
	var wall_defs := [
		[Vector3(0, 0.3, -ARENA - 0.5), Vector3(ARENA * 2 + 2, 0.6, 1)],
		[Vector3(0, 0.3, ARENA + 0.5), Vector3(ARENA * 2 + 2, 0.6, 1)],
		[Vector3(-ARENA - 0.5, 0.3, 0), Vector3(1, 0.6, ARENA * 2 + 2)],
		[Vector3(ARENA + 0.5, 0.3, 0), Vector3(1, 0.6, ARENA * 2 + 2)],
	]
	for w in wall_defs:
		var wall := make_box(w[1], wm)
		wall.position = w[0]
		add_child(wall)

	# jugador
	player = Node3D.new()
	player.position = Vector3(0, GROUND_Y, 0)
	add_child(player)
	pmesh = make_box(Vector3(1, 1, 1), mat(Color(0.25, 0.8, 1.0)))
	player.add_child(pmesh)
	var nose := make_box(Vector3(0.4, 0.25, 0.3), mat(Color(1, 1, 1), true))
	nose.position = Vector3(0, 0.1, -0.55)
	pmesh.add_child(nose)

	cam = Camera3D.new()
	cam.fov = 55.0
	add_child(cam)
	cam_pos = player.position + Vector3(0, 17, 9)
	cam.position = cam_pos
	cam.look_at(player.position, Vector3.UP)
	cam.current = true


func _build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	red_flash = ColorRect.new()
	red_flash.color = Color(1, 0.1, 0.1, 0.0)
	red_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	red_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(red_flash)

	lbl_top = _label(Vector2(16, 14), 22)
	lbl_time = _label(Vector2(0, 10), 40)
	lbl_time.set_anchors_preset(Control.PRESET_CENTER_TOP)
	lbl_time.size = Vector2(300, 50)
	lbl_time.position = Vector2(490, 10)
	lbl_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_dash = _label(Vector2(16, 650), 20)
	lbl_banner = _label(Vector2(0, 90), 28)
	lbl_banner.size = Vector2(1280, 40)
	lbl_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var hp_bg := ColorRect.new()
	hp_bg.color = Color(0, 0, 0, 0.6)
	hp_bg.position = Vector2(16, 680)
	hp_bg.size = Vector2(320, 22)
	ui.add_child(hp_bg)
	bar_hp = ColorRect.new()
	bar_hp.color = Color(0.9, 0.25, 0.3)
	bar_hp.position = Vector2(16, 680)
	bar_hp.size = Vector2(320, 22)
	ui.add_child(bar_hp)

	var xp_bg := ColorRect.new()
	xp_bg.color = Color(0, 0, 0, 0.6)
	xp_bg.position = Vector2(0, 0)
	xp_bg.size = Vector2(1280, 8)
	ui.add_child(xp_bg)
	bar_xp = ColorRect.new()
	bar_xp.color = Color(0.6, 1.0, 0.3)
	bar_xp.size = Vector2(0, 8)
	ui.add_child(bar_xp)

	panel_up = Control.new()
	panel_up.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_up.visible = false
	ui.add_child(panel_up)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_up.add_child(dim)
	var title := _label(Vector2(0, 150), 36, panel_up)
	title.text = "¡SUBES DE NIVEL! Elige una mejora (1 / 2 / 3)"
	title.size = Vector2(1280, 50)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i in 3:
		var b := Button.new()
		b.position = Vector2(150 + i * 350, 260)
		b.size = Vector2(320, 200)
		b.add_theme_font_size_override("font_size", 22)
		b.pressed.connect(_choose.bind(i))
		panel_up.add_child(b)
		cards.append(b)

	panel_end = _label(Vector2(0, 250), 44)
	panel_end.size = Vector2(1280, 300)
	panel_end.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel_end.visible = false


func _label(pos: Vector2, size: int, parent: Node = null) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(1, 1, 1))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 6)
	(parent if parent else ui).add_child(l)
	return l


func _banner(text: String, secs: float) -> void:
	lbl_banner.text = text
	banner_t = secs


# ============================================================ bucle
func _process(delta: float) -> void:
	_screenshots()
	if bot and state == State.PLAY and t > bot_limit:
		_finish_test()
		return
	if state == State.DEAD or state == State.WON:
		if Input.is_key_pressed(KEY_R) or (bot and false):
			get_tree().reload_current_scene()
		if bot:
			_finish_test()
			return
		_update_fx(delta)
		_update_cam(delta)
		return
	if state == State.LEVELUP:
		if bot:
			_choose(rng.randi_range(0, 2))
		_update_cam(delta)
		return
	if hitstop > 0.0:
		hitstop -= delta / maxf(Engine.time_scale, 0.001)
		_update_cam(delta)
		return

	t += delta
	_player_step(delta)
	_weapons(delta)
	_spawner(delta)
	_enemies_step(delta)
	_projs_step(delta)
	_gems_step(delta)
	_update_fx(delta)
	_update_cam(delta)
	_update_ui(delta)

	if hp <= 0.0:
		_end(false)
	elif boss_spawned and boss_ref != null and not boss_ref.alive:
		_end(true)


func _unhandled_input(ev: InputEvent) -> void:
	if state == State.LEVELUP and ev is InputEventKey and ev.pressed and not ev.echo:
		var k := (ev as InputEventKey).keycode
		if k == KEY_1:
			_choose(0)
		elif k == KEY_2:
			_choose(1)
		elif k == KEY_3:
			_choose(2)


# ============================================================ jugador
func _read_move() -> Vector3:
	var d := Vector2.ZERO
	if bot:
		return _bot_move()
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		d.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		d.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		d.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		d.y += 1.0
	var jx := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	var jy := Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)
	if absf(jx) > 0.2 or absf(jy) > 0.2:
		d = Vector2(jx, jy)
	if d.length() > 1.0:
		d = d.normalized()
	return Vector3(d.x, 0, d.y)


func _player_step(delta: float) -> void:
	var dirv := _read_move()
	var want_jump := Input.is_key_pressed(KEY_SPACE) or Input.is_joy_button_pressed(0, JOY_BUTTON_A)
	var want_dash := Input.is_key_pressed(KEY_SHIFT) or Input.is_joy_button_pressed(0, JOY_BUTTON_X) or Input.is_joy_button_pressed(0, JOY_BUTTON_RIGHT_SHOULDER)
	if bot:
		want_jump = _bot_jump
		want_dash = _bot_dash
	var jump_edge := want_jump and not prev_jump
	var dash_edge := want_dash and not prev_dash
	prev_jump = want_jump
	prev_dash = want_dash

	if dirv.length() > 0.1:
		face = dirv.normalized()
	dash_cd = maxf(0.0, dash_cd - delta)
	inv = maxf(0.0, inv - delta)

	if dash_edge and dash_cd <= 0.0:
		dash_t = 0.17
		dash_cd = dash_cd_max
		dash_dir = face
		inv = maxf(inv, 0.22)
		shake = maxf(shake, 0.15)
	if dash_t > 0.0:
		dash_t -= delta
		vel_h = dash_dir * 26.0
		trail_t -= delta
		if trail_t <= 0.0:
			trail_t = 0.025
			_fx_trail(player.position)
	else:
		var target := dirv * move_speed
		var acc := 70.0 if dirv.length() > 0.1 else 50.0
		vel_h = vel_h.move_toward(target, acc * delta)

	if jump_edge and on_ground:
		vy = 11.0
		on_ground = false
		fall_peak = 0.0
		squash = -0.35  # estiramiento al despegar
	vy -= 32.0 * delta
	fall_peak = maxf(fall_peak, -vy)
	player.position += vel_h * delta
	player.position.y += vy * delta
	if player.position.y <= GROUND_Y:
		player.position.y = GROUND_Y
		if not on_ground and fall_peak > 7.0:
			_slam(player.position)
		if not on_ground:
			squash = 0.4
		on_ground = true
		vy = 0.0
		fall_peak = 0.0
	player.position.x = clampf(player.position.x, -ARENA + 0.6, ARENA - 0.6)
	player.position.z = clampf(player.position.z, -ARENA + 0.6, ARENA - 0.6)

	# orientacion y deformacion elastica del cubo
	var yaw := atan2(-face.x, -face.z)
	pmesh.rotation.y = lerp_angle(pmesh.rotation.y, yaw, minf(1.0, 18.0 * delta))
	squash = lerpf(squash, 0.0, minf(1.0, 12.0 * delta))
	pmesh.scale = Vector3(1.0 + squash * 0.6, 1.0 - squash, 1.0 + squash * 0.6)
	pmesh.position.y = (1.0 - pmesh.scale.y) * -0.5 * 0.0
	var flick := inv > 0.0 and int(t * 30.0) % 2 == 0 and dash_t <= 0.0
	pmesh.visible = not flick


func _slam(pos: Vector3) -> void:
	var radius := 3.6 * slam_mult
	var dmg := 26.0 * dmg_mult * slam_mult
	var n := 0
	for e in enemies:
		if not e.alive:
			continue
		var dv := e.node.position - pos
		dv.y = 0
		var d := dv.length()
		if d < radius + e.radius:
			var dir := dv / maxf(d, 0.01)
			_hit_enemy(e, dmg, dir * 11.0)
			n += 1
	_fx_ring(Vector3(pos.x, 0.08, pos.z), radius, Color(0.5, 0.9, 1.0))
	shake = maxf(shake, 0.35 + minf(n, 8) * 0.03)
	if n >= 3:
		hitstop = maxf(hitstop, 0.04)


# ============================================================ armas
func _weapons(delta: float) -> void:
	fire_t -= delta
	if fire_t <= 0.0 and not enemies.is_empty():
		var target := _nearest_enemy(player.position, 26.0)
		if target != null:
			fire_t = fire_cd
			var base := target.node.position - player.position
			base.y = 0
			base = base.normalized()
			var spread := 0.16
			for i in proj_count:
				var off := (float(i) - (proj_count - 1) * 0.5) * spread
				_spawn_proj(base.rotated(Vector3.UP, off))
	# orbitales
	if orb_nodes.size() != orbitals:
		for o in orb_nodes:
			o.queue_free()
		orb_nodes.clear()
		for i in orbitals:
			var o := make_box(Vector3(0.7, 0.7, 0.7), mat(Color(1.0, 0.95, 0.4), true))
			add_child(o)
			orb_nodes.append(o)
	for i in orb_nodes.size():
		var ang := t * 3.4 + TAU * float(i) / float(orb_nodes.size())
		var o := orb_nodes[i]
		o.position = player.position + Vector3(cos(ang) * 2.7, 0.2, sin(ang) * 2.7)
		o.rotation = Vector3(t * 4.0, t * 5.0, 0)
		for e in enemies:
			if e.orb_cd > 0.0 or not e.alive:
				continue
			var dv := e.node.position - o.position
			dv.y = 0
			if dv.length() < e.radius + 0.5:
				e.orb_cd = 0.25
				_hit_enemy(e, 9.0 * dmg_mult, dv.normalized() * 5.0)


func _nearest_enemy(from: Vector3, max_d: float) -> Enemy:
	var best: Enemy = null
	var bd := max_d * max_d
	for e in enemies:
		if not e.alive:
			continue
		var dv := e.node.position - from
		dv.y = 0
		var d2 := dv.length_squared()
		if d2 < bd:
			bd = d2
			best = e
	return best


func _spawn_proj(dir: Vector3) -> void:
	var p := Proj.new()
	p.node = make_box(Vector3(0.28, 0.28, 0.8), mat(Color(1.0, 0.9, 0.3), true))
	p.node.position = player.position + dir * 0.9
	p.node.rotation.y = atan2(-dir.x, -dir.z)
	add_child(p.node)
	p.vel = dir * 30.0
	p.dmg = 14.0 * dmg_mult
	p.pierce = pierce
	projs.append(p)
	shake = maxf(shake, 0.04)


func _projs_step(delta: float) -> void:
	var keep: Array[Proj] = []
	for p in projs:
		p.life -= delta
		p.node.position += p.vel * delta
		var dead := p.life <= 0.0 or absf(p.node.position.x) > ARENA or absf(p.node.position.z) > ARENA
		if not dead:
			for e in enemies:
				if p.hit.has(e.id) or not e.alive:
					continue
				var dv := e.node.position - p.node.position
				dv.y = 0
				var r := e.radius + 0.25
				if dv.length_squared() < r * r:
					p.hit[e.id] = true
					_hit_enemy(e, p.dmg, p.vel.normalized() * 3.0)
					if p.pierce <= 0:
						dead = true
						break
					p.pierce -= 1
		if dead:
			p.node.queue_free()
		else:
			keep.append(p)
	projs = keep


# ============================================================ enemigos
func _spawner(delta: float) -> void:
	if boss_spawned:
		return
	if t >= RUN_TIME:
		boss_spawned = true
		var pos := player.position + Vector3(0, 0, -18)
		pos.z = clampf(pos.z, -ARENA + 4, ARENA - 4)
		boss_ref = _spawn_enemy("boss", pos)
		_banner("¡EL CUBO JEFE HA LLEGADO!", 4.0)
		shake = 0.8
		return
	var rate := 1.2 + t * 0.05
	spawn_acc += rate * delta
	while spawn_acc >= 1.0:
		spawn_acc -= 1.0
		if enemies.size() >= MAX_ENEMIES:
			break
		var kind := "grunt"
		var r := rng.randf()
		if t > 35.0 and r < minf(0.1, (t - 35.0) / 900.0 + 0.03):
			kind = "tank"
		elif r < minf(0.32, t / 380.0):
			kind = "fast"
		_spawn_enemy(kind, _edge_pos(23.0, 27.0))
	swarm_t -= delta
	if swarm_t <= 0.0:
		swarm_t = 28.0
		_banner("¡OLEADA EN ANILLO!", 2.2)
		var n := 22
		for i in n:
			var a := TAU * float(i) / float(n)
			var p := player.position + Vector3(cos(a), 0, sin(a)) * 16.0
			p.x = clampf(p.x, -ARENA + 1, ARENA - 1)
			p.z = clampf(p.z, -ARENA + 1, ARENA - 1)
			_spawn_enemy("grunt", p)


func _edge_pos(rmin: float, rmax: float) -> Vector3:
	var a := rng.randf() * TAU
	var r := rng.randf_range(rmin, rmax)
	var p := player.position + Vector3(cos(a), 0, sin(a)) * r
	p.x = clampf(p.x, -ARENA + 1.0, ARENA - 1.0)
	p.z = clampf(p.z, -ARENA + 1.0, ARENA - 1.0)
	return p


func _spawn_enemy(kind: String, pos: Vector3) -> Enemy:
	var k: Dictionary = KINDS[kind]
	var e := Enemy.new()
	e.kind = kind
	e.id = next_id
	next_id += 1
	var size: float = k["size"]
	var scale_hp := 1.0 + t / 110.0
	e.hp = float(k["hp"]) * (1.0 if kind == "boss" else scale_hp)
	e.speed = float(k["speed"]) * (1.0 + minf(t / 400.0, 0.35))
	e.dmg = k["dmg"]
	e.xp = k["xp"]
	e.radius = size * 0.5
	e.half = size * 0.5
	e.mat = mat(k["color"])
	e.node = Node3D.new()
	e.node.position = Vector3(pos.x, 0, pos.z)
	e.mesh = make_box(Vector3(size, size, size), e.mat)
	e.mesh.position.y = e.half
	e.node.add_child(e.mesh)
	add_child(e.node)
	enemies.append(e)
	return e


func _enemies_step(delta: float) -> void:
	var ppos := player.position
	var any_dead := false
	for e in enemies:
		if not e.alive:
			any_dead = true
			e.node.queue_free()
			continue
		e.orb_cd = maxf(0.0, e.orb_cd - delta)
		if e.flash > 0.0:
			e.flash -= delta
			if e.flash <= 0.0:
				e.mesh.material_override = e.mat
		var to := ppos - e.node.position
		to.y = 0
		var d := to.length()
		var dirv := to / maxf(d, 0.001)
		var vel := dirv * e.speed
		if e.kind == "boss":
			vel = _boss_motion(e, dirv, delta)
		e.node.position += (vel + e.kv) * delta
		e.kv = e.kv.move_toward(Vector3.ZERO, 34.0 * delta)
		e.node.position.x = clampf(e.node.position.x, -ARENA + e.radius, ARENA - e.radius)
		e.node.position.z = clampf(e.node.position.z, -ARENA + e.radius, ARENA - e.radius)
		e.node.rotation.y = lerp_angle(e.node.rotation.y, atan2(-dirv.x, -dirv.z), minf(1.0, 8.0 * delta))
		if e.kind != "boss" and e.flash <= 0.0:
			e.mesh.position.y = e.half + absf(sin(t * 7.0 + float(e.id))) * 0.18 * e.half
		if d < e.radius + 0.55 and inv <= 0.0 and player.position.y < 1.6:
			_hurt_player(e, dirv)
	if any_dead:
		enemies = enemies.filter(func(x: Enemy) -> bool: return x.alive)
	_separate()


func _boss_motion(e: Enemy, dirv: Vector3, delta: float) -> Vector3:
	e.phase_t += delta
	# 2.2 s persigue, 0.7 s avisa (parpadea), 0.55 s embiste
	if e.phase_t < 2.2:
		return dirv * e.speed
	if e.phase_t < 2.9:
		e.dash_dir = dirv
		e.mesh.material_override = mat(Color(1, 1, 0.3), true) if int(e.phase_t * 14.0) % 2 == 0 else e.mat
		return Vector3.ZERO
	if e.phase_t < 3.45:
		e.mesh.material_override = e.mat
		return e.dash_dir * 21.0
	e.phase_t = 0.0
	shake = maxf(shake, 0.4)
	return Vector3.ZERO


func _separate() -> void:
	var grid: Dictionary = {}
	for e in enemies:
		if not e.alive:
			continue
		var k := Vector2i(floori(e.node.position.x / 2.5), floori(e.node.position.z / 2.5))
		if not grid.has(k):
			grid[k] = []
		grid[k].append(e)
	for e in enemies:
		if not e.alive or e.kind == "boss":
			continue
		var p := e.node.position
		var c := Vector2i(floori(p.x / 2.5), floori(p.z / 2.5))
		for ox in range(-1, 2):
			for oz in range(-1, 2):
				var arr: Array = grid.get(Vector2i(c.x + ox, c.y + oz), [])
				for o: Enemy in arr:
					if o.id <= e.id:
						continue
					var dv := p - o.node.position
					dv.y = 0
					var md := e.radius + o.radius
					var d2 := dv.length_squared()
					if d2 < md * md and d2 > 0.0001:
						var d := sqrt(d2)
						var push := dv / d * (md - d) * 0.5
						e.node.position += push
						if o.kind != "boss":
							o.node.position -= push


func _hit_enemy(e: Enemy, dmg: float, knock: Vector3) -> void:
	if not e.alive:
		return
	e.hp -= dmg
	e.flash = 0.06
	e.mesh.material_override = mat(Color(1, 1, 1), true)
	var kmul := 1.0 if e.kind != "boss" else 0.0
	e.kv += knock * kmul / maxf(e.radius * 1.4, 0.7)
	_fx_debris(e.node.position + Vector3(0, e.half, 0), e.mat, 2, e.radius * 0.35)
	if e.hp <= 0.0:
		_kill(e)


func _kill(e: Enemy) -> void:
	e.alive = false
	kills += 1
	var pos := e.node.position + Vector3(0, e.half, 0)
	_fx_debris(pos, e.mat, 7 if e.kind != "boss" else 40, e.radius * 0.45)
	var gems_n := 1 if e.kind != "tank" else 3
	if e.kind == "boss":
		gems_n = 30
	for i in gems_n:
		_spawn_gem(e.node.position + Vector3(rng.randf_range(-0.6, 0.6), 0.3, rng.randf_range(-0.6, 0.6)), maxi(1, e.xp / gems_n))
	if e.kind == "tank" or e.kind == "boss":
		hitstop = maxf(hitstop, 0.06 if e.kind == "tank" else 0.2)
		shake = maxf(shake, 0.5 if e.kind == "tank" else 1.0)
	e.node.visible = false


func _hurt_player(e: Enemy, dirv: Vector3) -> void:
	hp -= e.dmg
	inv = 0.7
	vel_h = -dirv * 12.0
	shake = maxf(shake, 0.55)
	red_flash.color.a = 0.35
	hitstop = maxf(hitstop, 0.05)
	squash = 0.3


# ============================================================ gemas
func _spawn_gem(pos: Vector3, value: int) -> void:
	var g := Gem.new()
	g.value = value
	g.node = make_box(Vector3(0.32, 0.32, 0.32), mat(Color(0.5, 1.0, 0.35), true))
	g.node.position = Vector3(pos.x, 0.35, pos.z)
	add_child(g.node)
	gems.append(g)


func _gems_step(delta: float) -> void:
	var keep: Array[Gem] = []
	for g in gems:
		g.node.rotation.y += delta * 3.0
		var to := player.position - g.node.position
		to.y = 0
		var d := to.length()
		if not g.fly and d < magnet:
			g.fly = true
		if g.fly:
			g.speed += 40.0 * delta
			g.node.position += to.normalized() * minf(g.speed * delta, d)
		if d < 0.9:
			xp += g.value
			g.node.queue_free()
			continue
		keep.append(g)
	gems = keep
	if xp >= xp_need and state == State.PLAY:
		_level_up()


func _level_up() -> void:
	xp -= xp_need
	level += 1
	xp_need = 4 + level * 3
	state = State.LEVELUP
	var pool := UPGRADES.duplicate()
	pool.shuffle()
	choices.clear()
	for i in 3:
		choices.append(pool[i])
		cards[i].text = "%d)  %s\n\n%s" % [i + 1, pool[i]["name"], pool[i]["desc"]]
	panel_up.visible = true


func _choose(i: int) -> void:
	if state != State.LEVELUP or i >= choices.size():
		return
	match choices[i]["id"]:
		"dmg": dmg_mult *= 1.25
		"rate": fire_cd *= 0.8
		"multi": proj_count += 1
		"pierce": pierce += 1
		"orbit": orbitals += 1
		"speed": move_speed *= 1.12
		"slam": slam_mult *= 1.3
		"magnet": magnet *= 1.5
		"dash": dash_cd_max *= 0.75
		"heal":
			max_hp += 20.0
			hp = minf(max_hp, hp + 40.0)
	panel_up.visible = false
	state = State.PLAY
	if xp >= xp_need:
		_level_up()


# ============================================================ efectos
func _fx_debris(pos: Vector3, m: Material, n: int, sz: float) -> void:
	if fxs.size() > 700:
		return
	for i in n:
		var f := Fx.new()
		f.kind = "debris"
		f.size = maxf(0.12, sz * rng.randf_range(0.5, 1.0))
		f.node = make_box(Vector3(f.size, f.size, f.size), m)
		f.node.position = pos
		add_child(f.node)
		f.vel = Vector3(rng.randf_range(-1, 1), rng.randf_range(0.5, 1.6), rng.randf_range(-1, 1)) * rng.randf_range(3.0, 8.0)
		f.spin = Vector3(rng.randf_range(-8, 8), rng.randf_range(-8, 8), rng.randf_range(-8, 8))
		f.max_life = rng.randf_range(0.5, 0.9)
		f.life = f.max_life
		fxs.append(f)


func _fx_trail(pos: Vector3) -> void:
	var f := Fx.new()
	f.kind = "trail"
	f.node = make_box(Vector3(1, 1, 1), mat(Color(0.4, 0.9, 1.0), true))
	f.node.position = pos
	f.node.rotation.y = pmesh.rotation.y
	add_child(f.node)
	f.max_life = 0.22
	f.life = f.max_life
	fxs.append(f)


func _fx_ring(pos: Vector3, radius: float, col: Color) -> void:
	var f := Fx.new()
	f.kind = "ring"
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 0.12
	cm.radial_segments = 24
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(col.r, col.g, col.b, 0.6)
	mi.material_override = m
	mi.position = pos
	mi.scale = Vector3(0.3, 1, 0.3)
	add_child(mi)
	f.node = mi
	f.size = radius
	f.max_life = 0.3
	f.life = f.max_life
	fxs.append(f)


func _update_fx(delta: float) -> void:
	var keep: Array[Fx] = []
	for f in fxs:
		f.life -= delta
		if f.life <= 0.0:
			f.node.queue_free()
			continue
		var k := f.life / f.max_life
		match f.kind:
			"debris":
				f.vel.y -= 28.0 * delta
				f.node.position += f.vel * delta
				if f.node.position.y < f.size * 0.5:
					f.node.position.y = f.size * 0.5
					f.vel = Vector3(f.vel.x * 0.5, 0, f.vel.z * 0.5)
				f.node.rotation += f.spin * delta
				f.node.scale = Vector3.ONE * clampf(k * 2.0, 0.0, 1.0)
			"trail":
				f.node.scale = Vector3.ONE * (0.4 + k * 0.6)
			"ring":
				var s := f.size * (1.0 - k) + 0.3
				f.node.scale = Vector3(s, 1, s)
				((f.node as MeshInstance3D).material_override as StandardMaterial3D).albedo_color.a = 0.6 * k
		keep.append(f)
	fxs = keep


func _update_cam(delta: float) -> void:
	var target := player.position * Vector3(1, 0, 1) + Vector3(0, 17, 9)
	cam_pos = cam_pos.lerp(target, minf(1.0, 7.0 * delta))
	shake = maxf(0.0, shake - delta * 2.2)
	var off := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), 0) * shake * 0.55
	cam.position = cam_pos + off
	var look := player.position * Vector3(1, 0, 1)
	cam.look_at(look + off * 0.3, Vector3.UP)


func _update_ui(delta: float) -> void:
	var left := maxf(0.0, RUN_TIME - t)
	lbl_time.text = "%d:%02d" % [int(left) / 60, int(left) % 60] if not boss_spawned else "¡JEFE!"
	lbl_top.text = "NV %d     Cubos destruidos: %d" % [level, kills]
	bar_hp.size.x = 320.0 * clampf(hp / max_hp, 0.0, 1.0)
	bar_xp.size.x = 1280.0 * clampf(float(xp) / float(xp_need), 0.0, 1.0)
	lbl_dash.text = "ESQUIVA: " + ("LISTA" if dash_cd <= 0.0 else "%.1fs" % dash_cd)
	red_flash.color.a = maxf(0.0, red_flash.color.a - delta * 1.6)
	banner_t -= delta
	lbl_banner.visible = banner_t > 0.0


func _end(won: bool) -> void:
	state = State.WON if won else State.DEAD
	panel_end.visible = true
	var s := "¡VICTORIA!" if won else "DERROTA"
	panel_end.text = "%s\nTiempo %d:%02d · Nivel %d · Cubos %d\n\nPulsa R para reintentar" % [s, int(t) / 60, int(t) % 60, level, kills]


# ============================================================ bot y pruebas
var _bot_jump: bool = false
var _bot_dash: bool = false


func _bot_move() -> Vector3:
	var flee := Vector3.ZERO
	var near := 0
	var closest := 99.0
	for e in enemies:
		if not e.alive:
			continue
		var dv := player.position - e.node.position
		dv.y = 0
		var d := dv.length()
		closest = minf(closest, d)
		if d < 9.0:
			flee += dv / maxf(d * d, 0.5)
			near += 1
	var dir := Vector3.ZERO
	if near > 0:
		dir = flee.normalized()
		# no quedarse pegado a un muro
		var p := player.position
		dir += Vector3(-p.x, 0, -p.z) * 0.02
	else:
		var best: Gem = null
		var bd := 1e9
		for g in gems:
			var d2 := player.position.distance_squared_to(g.node.position)
			if d2 < bd:
				bd = d2
				best = g
		if best != null:
			dir = (best.node.position - player.position) * Vector3(1, 0, 1)
	bot_jump_t -= get_process_delta_time()
	_bot_jump = closest < 3.2 and bot_jump_t <= 0.0
	if _bot_jump:
		bot_jump_t = 0.9
	_bot_dash = closest < 1.6
	return dir.normalized() if dir.length() > 0.01 else Vector3.ZERO


func _screenshots() -> void:
	if shot_times.is_empty() or shot_dir == "":
		return
	if t >= shot_times[0]:
		var tt: float = shot_times.pop_front()
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/shot_%03d.png" % [shot_dir, int(tt)])


func _finish_test() -> void:
	print("AUTOTEST estado=%s t=%.1f kills=%d nivel=%d hp=%.0f enemigos=%d fps=%d" % [State.keys()[state], t, kills, level, hp, enemies.size(), Engine.get_frames_per_second()])
	get_tree().quit()
