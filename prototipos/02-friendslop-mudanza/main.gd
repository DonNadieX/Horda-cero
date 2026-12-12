extends Node3D
## MUDANZA CAOTICA - prototipo gris de "friendslop" cooperativo (1-4 jugadores, en red).
## Idea: llevad los muebles de la casa hasta el camion cruzando rampa, barra giratoria
## y un puente estrecho. Los muebles pesados necesitan varios jugadores para levantarse.
## El anfitrion simula toda la fisica; los demas envian sus teclas y reciben posiciones.

const DEV_KB_A := -1
const DEV_KB_B := -2
const PORT := 7777
const MAX_CLIENTS := 3
const VOID_Y := -12.0
const PADS := [Vector3(7, 0.06, -10), Vector3(-7, 0.06, -10)]   # trampolines
const ZONE_CENTER := Vector3(0, 3.5, -56)
const ZONE_HALF := Vector3(5.0, 2.5, 4.0)

const ITEM_DEFS := [
	{"name": "SOFÁ", "size": Vector3(3.0, 1.0, 1.2), "mass": 24.0, "points": 40, "color": Color(0.85, 0.45, 0.2)},
	{"name": "NEVERA", "size": Vector3(1.1, 2.0, 1.1), "mass": 28.0, "points": 50, "color": Color(0.8, 0.85, 0.9)},
	{"name": "PIANO", "size": Vector3(3.2, 1.4, 1.2), "mass": 45.0, "points": 90, "color": Color(0.25, 0.25, 0.3)},
	{"name": "CAJA", "size": Vector3(0.9, 0.9, 0.9), "mass": 4.0, "points": 6, "color": Color(0.7, 0.55, 0.3)},
	{"name": "CAJA", "size": Vector3(0.9, 0.9, 0.9), "mass": 4.0, "points": 6, "color": Color(0.7, 0.55, 0.3)},
	{"name": "TELE", "size": Vector3(1.6, 1.0, 0.25), "mass": 5.0, "points": 14, "color": Color(0.15, 0.4, 0.8)},
	{"name": "COLCHÓN", "size": Vector3(2.2, 0.35, 1.6), "mass": 9.0, "points": 20, "color": Color(0.9, 0.9, 0.75)},
	{"name": "SILLA", "size": Vector3(0.8, 1.1, 0.8), "mass": 3.0, "points": 8, "color": Color(0.6, 0.35, 0.2)},
]
const ITEM_POS := [
	Vector3(-6, 1.0, -2), Vector3(5, 1.2, -4), Vector3(0, 1.0, -8), Vector3(-3, 0.8, 1),
	Vector3(3, 0.8, 0), Vector3(8, 0.8, -8), Vector3(-9, 0.6, -9), Vector3(10, 0.8, -1),
]
const PLAYER_COLORS := [Color(0.25, 0.8, 1.0), Color(1.0, 0.45, 0.6), Color(0.6, 1.0, 0.4), Color(1.0, 0.85, 0.3)]

class Body:
	var id: int
	var node: RigidBody3D
	var home: Transform3D
	var is_player: bool = false
	var half: Vector3 = Vector3.ONE * 0.5
	var points: int = 0
	var scored: bool = false
	var nh: int = 0
	var nh_prev: int = 0
	var holders: Dictionary = {}     # hueco del jugador -> ultimo instante en que lo sujeto
	var label: String = ""
	var tag3d: Label3D
	var target: Transform3D
	var has_target: bool = false

class Pl:
	var peer: int
	var slot: int
	var body: Body
	var move: Vector2 = Vector2.ZERO
	var jump: bool = false
	var grab: bool = false
	var shove: bool = false
	var prev_jump: bool = false
	var prev_shove: bool = false
	var face: Vector3 = Vector3(0, 0, -1)
	var held: Body = null
	var shove_cd: float = 0.0
	var beam: MeshInstance3D
	var tag: Label3D
	var local: bool = false      # jugador de este PC (teclado/mando)
	var device: int = -100       # -1 teclado 1, -2 teclado 2, >=0 mando
	var lost: bool = false       # su mando se desconecto
	var is_bot: bool = false
	var stun: float = 0.0        # tumbado por un golpe fuerte
	var prev_v: Vector3 = Vector3.ZERO
	var regrab_cd: float = 0.0
	var bjump: float = 0.0
	var bgrab: float = 0.0

var bodies: Dictionary = {}          # id -> Body
var items: Array[Body] = []
var players: Dictionary = {}         # slot -> Pl
var peer_slot: Dictionary = {}       # peer -> slot (solo anfitrion)
var my_slot: int = -1
var world_built: bool = false
var pending_players: Array = []
var bar: AnimatableBody3D
var stime: float = 0.0
var snap_n: int = 0
var snaps_sent: int = 0
var snaps_got: int = 0

# estado de partida (autoridad: anfitrion)
var scores: PackedInt32Array = PackedInt32Array([0, 0, 0, 0])
var in_zone: int = 0
var scored_mask: int = 0
var grip_lift: float = 380.0     # fuerza vertical maxima de un agarre
var grip_pull: float = 300.0     # fuerza horizontal maxima de un agarre
var dragn: int = 1
var forced_input: Variant = null
var dragtest: bool = false
var scoretest: bool = false
var state: String = "play"   # play | won | lost
var msg: String = ""
var msg_t: float = 0.0
var hud_t: float = 0.0

var cam: Camera3D
var cam_pos: Vector3 = Vector3(0, 14, 14)
var shake: float = 0.0
var rng := RandomNumberGenerator.new()
var _mats: Dictionary = {}

# UI
var ui: CanvasLayer
var menu: Control
var ip_edit: LineEdit
var lbl_info: Label
var lbl_banner: Label
var lbl_net: Label
var lbl_end: Label
var lbl_roster: Label
var lbl_join: Label

# pruebas
var bot: bool = false
var quit_at: float = -1.0
var shot_times: Array[float] = []
var shot_dir: String = ""
var run_t: float = 0.0
var bots_n: int = 0
var devtest: bool = false
var devtest_done: bool = false


func _ready() -> void:
	rng.seed = 99
	_build_ui()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	Input.joy_connection_changed.connect(_on_joy_changed)
	multiplayer.connection_failed.connect(func() -> void: _set_net("No se pudo conectar. Revisa la IP y el puerto."))
	multiplayer.server_disconnected.connect(func() -> void: _set_net("Se perdió la conexión con el anfitrión."))
	var auto_host := false
	var auto_ip := ""
	for a in OS.get_cmdline_user_args():
		if a == "--host":
			auto_host = true
		elif a.begins_with("--join="):
			auto_ip = a.get_slice("=", 1)
		elif a == "--bot":
			bot = true
		elif a.begins_with("--bots="):
			bots_n = int(a.get_slice("=", 1))
		elif a == "--devtest":
			devtest = true
		elif a == "--dragtest":
			dragtest = true
		elif a == "--scoretest":
			scoretest = true
		elif a.begins_with("--grip="):
			grip_lift = float(a.get_slice("=", 1))
		elif a.begins_with("--pull="):
			grip_pull = float(a.get_slice("=", 1))
		elif a.begins_with("--dragn="):
			dragn = int(a.get_slice("=", 1))
		elif a.begins_with("--quit="):
			quit_at = float(a.get_slice("=", 1))
		elif a.begins_with("--shots="):
			for s in a.get_slice("=", 1).split(","):
				shot_times.append(float(s))
		elif a.begins_with("--shotdir="):
			shot_dir = a.get_slice("=", 1)
	if auto_host:
		_host()
	elif auto_ip != "":
		_join(auto_ip)


# ============================================================ red
func _host() -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_CLIENTS)
	if err != OK:
		_set_net("No se pudo crear la partida (¿puerto %d ocupado?)" % PORT)
		return
	multiplayer.multiplayer_peer = peer
	menu.visible = false
	_build_world()
	_set_net("Anfitrión · amigos online: tu IP y puerto %d" % PORT)
	if devtest:
		_run_devtest.call_deferred()
	if dragtest:
		_run_dragtest.call_deferred()
	if scoretest:
		_run_scoretest.call_deferred()
	if bot and bots_n == 0:
		bots_n = 1
	for i in bots_n:
		_add_local(200 + i, true)


func _join(ip: String) -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, PORT)
	if err != OK:
		_set_net("No se pudo iniciar la conexión.")
		return
	multiplayer.multiplayer_peer = peer
	_set_net("Conectando a %s ..." % ip)


func _on_connected() -> void:
	menu.visible = false
	_build_world()
	for p in pending_players:
		_make_player_visual(p[0], p[1])
	pending_players.clear()
	_set_net("Conectado")


func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server():
		return
	# a los que ya estaban les presentamos al nuevo; al nuevo, a todos los demas
	var slot := _add_player(id)
	for s in players:
		var p: Pl = players[s]
		rpc_id(id, "_rpc_add_player", p.peer, p.slot)
	for peer in multiplayer.get_peers():
		if peer != id:
			rpc_id(peer, "_rpc_add_player", id, slot)


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	if peer_slot.has(id):
		var slot: int = peer_slot[id]
		_remove_player(slot)
		rpc("_rpc_remove_player", slot)
		peer_slot.erase(id)


func _set_net(text: String) -> void:
	lbl_net.text = text


func _free_slot() -> int:
	for s in 4:
		if not players.has(s):
			return s
	return -1


func _add_player(peer: int) -> int:
	var slot := _free_slot()
	if slot < 0:
		return -1
	peer_slot[peer] = slot
	_make_player_visual(peer, slot)
	return slot


@rpc("authority", "call_remote", "reliable")
func _rpc_add_player(peer: int, slot: int) -> void:
	if not world_built:
		pending_players.append([peer, slot])
		return
	_make_player_visual(peer, slot)


@rpc("authority", "call_remote", "reliable")
func _rpc_remove_player(slot: int) -> void:
	_remove_player(slot)


func _remove_player(slot: int) -> void:
	if not players.has(slot):
		return
	var p: Pl = players[slot]
	if p.held != null:
		p.held = null
	p.body.node.queue_free()
	p.beam.queue_free()
	p.tag.queue_free()
	bodies.erase(p.body.id)
	players.erase(slot)


func _make_player_visual(peer: int, slot: int) -> void:
	if players.has(slot):
		return
	var b := Body.new()
	b.id = 100 + slot
	b.is_player = true
	b.half = Vector3(0.45, 0.45, 0.45)
	var col: Color = PLAYER_COLORS[slot]
	b.node = _rigid(Vector3(0.9, 0.9, 0.9), 5.0, col, 0.5, 0.35)
	var nose := _box_mesh(Vector3(0.35, 0.2, 0.25), mat(Color(1, 1, 1), true))
	nose.position = Vector3(0, 0.1, -0.5)
	b.node.add_child(nose)
	b.home = Transform3D(Basis.IDENTITY, Vector3(-3.0 + slot * 2.0, 1.0, 5.0))
	b.node.global_transform = Transform3D.IDENTITY
	add_child(b.node)
	b.node.global_transform = b.home
	bodies[b.id] = b
	var p := Pl.new()
	p.peer = peer
	p.slot = slot
	p.body = b
	p.beam = _box_mesh(Vector3(0.08, 0.08, 1.0), mat(Color(1, 1, 0.4), true))
	p.beam.visible = false
	add_child(p.beam)
	p.tag = Label3D.new()
	p.tag.text = "J%d" % (slot + 1)
	p.tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	p.tag.no_depth_test = true
	p.tag.font_size = 48
	p.tag.pixel_size = 0.012
	p.tag.modulate = col
	add_child(p.tag)
	players[slot] = p
	scores[slot] = 0
	if not multiplayer.is_server() and peer == multiplayer.get_unique_id():
		my_slot = slot
	if multiplayer.is_server():
		_toast("¡J%d se une a la mudanza!" % (slot + 1))


# ============================================================ mundo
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


func _box_mesh(size: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	return mi


func _static_box(pos: Vector3, size: Vector3, col: Color, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	sb.add_child(_box_mesh(size, mat(col)))
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	sb.physics_material_override = pm
	sb.position = pos
	sb.rotation_degrees = rot_deg
	add_child(sb)
	return sb


func _rigid(size: Vector3, mass: float, col: Color, friction: float, bounce: float = 0.2) -> RigidBody3D:
	var rb := RigidBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	rb.add_child(cs)
	rb.add_child(_box_mesh(size, mat(col)))
	rb.mass = mass
	rb.continuous_cd = true
	rb.can_sleep = false
	rb.linear_damp = 0.4
	rb.angular_damp = 1.2
	var pm := PhysicsMaterial.new()
	pm.friction = friction
	pm.bounce = bounce
	rb.physics_material_override = pm
	if not multiplayer.is_server():
		rb.freeze = true
		rb.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	return rb


func _build_world() -> void:
	world_built = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.28, 0.45)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.75, 0.85)
	env.ambient_light_energy = 0.45
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)

	# patio de la casa
	_static_box(Vector3(0, -0.5, -4), Vector3(30, 1, 22), Color(0.55, 0.62, 0.5))
	# casa (decoracion) detras del patio
	_static_box(Vector3(0, 2.0, 9.5), Vector3(24, 4, 1), Color(0.8, 0.7, 0.6))
	# rampa hacia la plataforma
	_static_box(Vector3(0, 1.0, -19.1), Vector3(8, 0.5, 10.3), Color(0.7, 0.55, 0.3), Vector3(14.0, 0, 0))
	# plataforma 1 con barra giratoria
	_static_box(Vector3(0, 2.0, -30), Vector3(14, 1, 12), Color(0.38, 0.42, 0.55))
	bar = AnimatableBody3D.new()
	var bcs := CollisionShape3D.new()
	var bsh := BoxShape3D.new()
	bsh.size = Vector3(11, 0.7, 0.6)
	bcs.shape = bsh
	bar.add_child(bcs)
	bar.add_child(_box_mesh(Vector3(11, 0.7, 0.6), mat(Color(0.95, 0.2, 0.2))))
	bar.position = Vector3(0, 3.0, -30)
	add_child(bar)
	_static_box(Vector3(0, 2.7, -30), Vector3(0.8, 0.4, 0.8), Color(0.3, 0.3, 0.3))
	# puente estrecho sobre el vacio
	_static_box(Vector3(0, 2.25, -43), Vector3(2.8, 0.5, 14), Color(0.65, 0.45, 0.25))
	# plataforma del camion
	_static_box(Vector3(0, 2.25, -56), Vector3(16, 0.5, 12), Color(0.38, 0.42, 0.55))
	# camion (marcador de entrega)
	_static_box(Vector3(0, 4.5, -60.6), Vector3(7, 4, 0.6), Color(0.9, 0.3, 0.3))
	_static_box(Vector3(-3.5, 3.5, -57), Vector3(0.4, 2, 7), Color(0.9, 0.3, 0.3))
	_static_box(Vector3(3.5, 3.5, -57), Vector3(0.4, 2, 7), Color(0.9, 0.3, 0.3))
	var zone := _box_mesh(Vector3(7, 0.05, 7), mat(Color(0.3, 1.0, 0.4), true))
	zone.position = Vector3(0, 2.55, -57)
	add_child(zone)

	# muebles
	for i in ITEM_DEFS.size():
		var d: Dictionary = ITEM_DEFS[i]
		var b := Body.new()
		b.id = i + 1
		b.half = (d["size"] as Vector3) * 0.5
		b.points = d["points"]
		b.label = d["name"]
		b.node = _rigid(d["size"], d["mass"], d["color"], 0.8)
		add_child(b.node)
		b.home = Transform3D(Basis.IDENTITY, ITEM_POS[i])
		b.node.global_transform = b.home
		bodies[b.id] = b
		items.append(b)
		b.tag3d = Label3D.new()
		b.tag3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		b.tag3d.no_depth_test = true
		b.tag3d.font_size = 56
		b.tag3d.pixel_size = 0.011
		b.tag3d.outline_size = 14
		add_child(b.tag3d)
	for pc in PADS:
		var pad := _box_mesh(Vector3(3, 0.12, 3), mat(Color(1.0, 0.35, 0.8), true))
		pad.position = pc
		add_child(pad)

	cam = Camera3D.new()
	cam.fov = 60.0
	add_child(cam)
	cam.current = true
	cam.position = cam_pos

	if multiplayer.is_server():
		_toast("¡Llevad los muebles al camión!")


func _build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	lbl_info = _label(Vector2(16, 12), 24)
	lbl_banner = _label(Vector2(0, 110), 30)
	lbl_banner.size = Vector2(1280, 40)
	lbl_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_net = _label(Vector2(16, 680), 18)
	lbl_end = _label(Vector2(0, 240), 48)
	lbl_end.size = Vector2(1280, 300)
	lbl_end.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_roster = _label(Vector2(820, 12), 20)
	lbl_join = _label(Vector2(0, 560), 20)
	lbl_join.size = Vector2(1280, 60)
	lbl_join.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var help := _label(Vector2(16, 622), 16)
	help.text = "Teclado 1: WASD · ESPACIO saltar · E/clic agarrar · F empujón    Teclado 2: flechas · , saltar · . agarrar · / empujón    Mando: stick · A saltar · X/RB agarrar · B empujón\n(empujón con un mueble en las manos = LANZARLO · rosa = trampolín)"
	menu = Control.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(menu)
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.12, 0.18, 0.92)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.add_child(dim)
	var title := _label(Vector2(0, 110), 64, menu)
	title.text = "MUDANZA CAÓTICA"
	title.size = Vector2(1280, 80)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sub := _label(Vector2(0, 200), 24, menu)
	sub.text = "Cargad los muebles hasta el camión. Los pesados necesitan a varios.\nJugadores locales: tras crear la partida, cada uno pulsa una tecla (WASD o flechas) o un botón de su mando.\nEl primer dispositivo que uses es J1, el siguiente que detecte es J2, y así."
	sub.size = Vector2(1280, 80)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var hb := Button.new()
	hb.text = "CREAR PARTIDA\n(local en este PC\ny/o en línea)"
	hb.position = Vector2(340, 300)
	hb.size = Vector2(280, 110)
	hb.add_theme_font_size_override("font_size", 24)
	hb.pressed.connect(_host)
	menu.add_child(hb)
	ip_edit = LineEdit.new()
	ip_edit.text = "127.0.0.1"
	ip_edit.position = Vector2(660, 300)
	ip_edit.size = Vector2(280, 40)
	ip_edit.add_theme_font_size_override("font_size", 22)
	menu.add_child(ip_edit)
	var jb := Button.new()
	jb.text = "UNIRSE"
	jb.position = Vector2(660, 350)
	jb.size = Vector2(280, 60)
	jb.add_theme_font_size_override("font_size", 24)
	jb.pressed.connect(func() -> void: _join(ip_edit.text.strip_edges()))
	menu.add_child(jb)


func _label(pos: Vector2, size: int, parent: Node = null) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(1, 1, 1))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 6)
	(parent if parent else ui).add_child(l)
	return l


func _toast(text: String) -> void:
	msg = text
	msg_t = 3.0


# ============================================================ entrada local
const NO_INPUT := {"move": Vector2.ZERO, "jump": false, "grab": false, "shove": false}


func _input_for(p: Pl) -> Dictionary:
	if forced_input != null:
		return forced_input
	if p.is_bot:
		return _bot_input(p.slot)
	if p.lost:
		return NO_INPUT
	return _read_device(p.device)


func _read_device(dev: int) -> Dictionary:
	var d := Vector2.ZERO
	var jump := false
	var grab := false
	var shove := false
	if dev == DEV_KB_A:
		d.x = float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		d.y = float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
		jump = Input.is_physical_key_pressed(KEY_SPACE)
		grab = Input.is_physical_key_pressed(KEY_E) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		shove = Input.is_physical_key_pressed(KEY_F)
	elif dev == DEV_KB_B:
		d.x = float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT))
		d.y = float(Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_UP))
		jump = Input.is_physical_key_pressed(KEY_COMMA)
		grab = Input.is_physical_key_pressed(KEY_PERIOD)
		shove = Input.is_physical_key_pressed(KEY_SLASH)
	elif dev >= 0:
		d = Vector2(Input.get_joy_axis(dev, JOY_AXIS_LEFT_X), Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y))
		if d.length() < 0.25:
			d = Vector2.ZERO
		var dp := Vector2(
			float(Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_RIGHT)) - float(Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_LEFT)),
			float(Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_DOWN)) - float(Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_UP)))
		if dp != Vector2.ZERO:
			d = dp
		jump = Input.is_joy_button_pressed(dev, JOY_BUTTON_A)
		grab = Input.is_joy_button_pressed(dev, JOY_BUTTON_X) or Input.is_joy_button_pressed(dev, JOY_BUTTON_RIGHT_SHOULDER) or Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT) > 0.5
		shove = Input.is_joy_button_pressed(dev, JOY_BUTTON_B) or Input.is_joy_button_pressed(dev, JOY_BUTTON_LEFT_SHOULDER)
	if d.length() > 1.0:
		d = d.normalized()
	return {"move": d, "jump": jump, "grab": grab, "shove": shove}


## Para un cliente remoto (un solo jugador): mezcla teclado y todos los mandos.
func _read_merged() -> Dictionary:
	var out := {"move": Vector2.ZERO, "jump": false, "grab": false, "shove": false}
	var devs: Array[int] = [DEV_KB_A, DEV_KB_B]
	for j in Input.get_connected_joypads():
		devs.append(j)
	for dev in devs:
		var r := _read_device(dev)
		out["move"] = (out["move"] as Vector2) + (r["move"] as Vector2)
		out["jump"] = out["jump"] or r["jump"]
		out["grab"] = out["grab"] or r["grab"]
		out["shove"] = out["shove"] or r["shove"]
	if (out["move"] as Vector2).length() > 1.0:
		out["move"] = (out["move"] as Vector2).normalized()
	return out


# ---------- asignacion de dispositivos a jugadores locales ----------
func _device_name(dev: int) -> String:
	if dev == DEV_KB_A:
		return "Teclado 1 (WASD)"
	if dev == DEV_KB_B:
		return "Teclado 2 (flechas)"
	if dev >= 200:
		return "Bot"
	return "Mando " + Input.get_joy_name(dev).left(18)


func _slot_of_device(dev: int) -> int:
	for s in players:
		var p: Pl = players[s]
		if p.local and not p.is_bot and p.device == dev:
			return s
	return -1


func _add_local(dev: int, as_bot: bool) -> int:
	var slot := _free_slot()
	if slot < 0:
		return -1
	_make_player_visual(1, slot)
	var p: Pl = players[slot]
	p.local = true
	p.device = dev
	p.is_bot = as_bot
	for peer in multiplayer.get_peers():
		rpc_id(peer, "_rpc_add_player", 1, slot)
	_refresh_tags()
	return slot


## Devuelve "unido", "ya", "reasignado", "llena" o "no_host" (lo usan tambien las pruebas).
func _request_join(dev: int) -> String:
	if not world_built or not multiplayer.is_server():
		return "no_host"
	if _slot_of_device(dev) >= 0:
		return "ya"
	if dev >= 0:
		# un mando que vuelve con otro identificador ocupa el hueco del mando perdido
		for s in players:
			var p: Pl = players[s]
			if p.local and p.lost and p.device >= 0:
				p.device = dev
				p.lost = false
				_toast("J%d recupera su mando" % (s + 1))
				_refresh_tags()
				return "reasignado"
	if _add_local(dev, false) < 0:
		return "llena"
	return "unido"


func _request_leave(dev: int) -> bool:
	var s := _slot_of_device(dev)
	if s < 0:
		return false
	_toast("J%d abandona la mudanza" % (s + 1))
	_remove_player(s)
	rpc("_rpc_remove_player", s)
	_refresh_tags()
	return true


func _on_joy_changed(device: int, connected: bool) -> void:
	var s := _slot_of_device(device)
	if s < 0:
		return
	var p: Pl = players[s]
	p.lost = not connected
	if connected:
		_toast("Mando de J%d reconectado" % (s + 1))
	else:
		_toast("¡Mando de J%d desconectado! Reconéctalo o pulsa A en otro mando" % (s + 1))
	_refresh_tags()


const KEYS_A := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE, KEY_E, KEY_F]
const KEYS_B := [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_COMMA, KEY_PERIOD, KEY_SLASH]
const NO_DEVICE := -100

var last_input_txt: String = "(aún no he recibido ninguna tecla ni botón)"
var full_toast_t: float = -10.0


## Dispositivo "reclamable" que origina un evento, o NO_DEVICE. El PRIMER dispositivo que se
## usa pasa a ser J1, el SIGUIENTE distinto pasa a ser J2, etc. (teclado o mando, da igual).
func _device_from_event(ev: InputEvent) -> int:
	if ev is InputEventKey:
		var k := ev as InputEventKey
		if not k.pressed or k.echo:
			return NO_DEVICE
		if k.physical_keycode in KEYS_A:
			return DEV_KB_A
		if k.physical_keycode in KEYS_B:
			return DEV_KB_B
	elif ev is InputEventJoypadButton:
		var jb := ev as InputEventJoypadButton
		if jb.pressed and jb.button_index != JOY_BUTTON_BACK:
			return jb.device
	elif ev is InputEventJoypadMotion:
		var jm := ev as InputEventJoypadMotion
		if absf(jm.axis_value) > 0.6 and (jm.axis == JOY_AXIS_LEFT_X or jm.axis == JOY_AXIS_LEFT_Y or jm.axis == JOY_AXIS_TRIGGER_RIGHT or jm.axis == JOY_AXIS_TRIGGER_LEFT):
			return jm.device
	return NO_DEVICE


func _input(ev: InputEvent) -> void:
	if ev is InputEventKey and (ev as InputEventKey).pressed and not (ev as InputEventKey).echo:
		last_input_txt = "Teclado: " + OS.get_keycode_string((ev as InputEventKey).physical_keycode)
	elif ev is InputEventJoypadButton and (ev as InputEventJoypadButton).pressed:
		last_input_txt = "Mando %d: botón %d" % [(ev as InputEventJoypadButton).device, (ev as InputEventJoypadButton).button_index]
	if not world_built or not multiplayer.is_server():
		return
	# salir de la partida local (para cambiar de dispositivo)
	if ev is InputEventKey and (ev as InputEventKey).pressed and not (ev as InputEventKey).echo:
		match (ev as InputEventKey).physical_keycode:
			KEY_F1: _request_leave(DEV_KB_A)
			KEY_F2: _request_leave(DEV_KB_B)
	elif ev is InputEventJoypadButton and (ev as InputEventJoypadButton).pressed and (ev as InputEventJoypadButton).button_index == JOY_BUTTON_BACK:
		_request_leave((ev as InputEventJoypadButton).device)
		return
	var dev := _device_from_event(ev)
	if dev != NO_DEVICE:
		var r := _request_join(dev)
		if r == "llena" and run_t - full_toast_t > 2.0:
			full_toast_t = run_t
			_toast("La partida está llena (4 jugadores)")


func _refresh_tags() -> void:
	for s in players:
		var p: Pl = players[s]
		var kind := "ONLINE"
		if p.local:
			kind = "BOT" if p.is_bot else ("TECLADO" if p.device < 0 else "MANDO")
		p.tag.text = "J%d·%s" % [s + 1, kind]
		if p.lost:
			p.tag.text += " (SIN MANDO)"


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_input(move: Vector2, jump: bool, grab: bool, shove: bool) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	if not peer_slot.has(peer):
		return
	var p: Pl = players.get(peer_slot[peer])
	if p == null:
		return
	p.move = move
	p.jump = jump
	p.grab = grab
	p.shove = shove


# ============================================================ simulacion (anfitrion)
func _physics_process(delta: float) -> void:
	if multiplayer.multiplayer_peer == null or not world_built:
		return
	if multiplayer.is_server():
		for slot in players:
			var p: Pl = players[slot]
			if not p.local:
				continue
			var inp := _input_for(p)
			p.move = inp["move"]
			p.jump = inp["jump"]
			p.grab = inp["grab"]
			p.shove = inp["shove"]
		_server_step(delta)
	elif my_slot >= 0:
		var inp := _bot_input(my_slot) if bot else _read_merged()
		rpc_id(1, "_rpc_input", inp["move"], inp["jump"], inp["grab"], inp["shove"])


func _server_step(delta: float) -> void:
	stime += delta
	bar.rotation.y = stime * 1.25
	for b in items:
		b.node.linear_damp = 0.4
		b.nh_prev = b.nh
		b.nh = 0
	for slot in players:
		_step_player(players[slot], delta)
	# trampolines
	for id in bodies:
		var tb: Body = bodies[id]
		var tp := tb.node.global_position
		for pc in PADS:
			if absf(tp.x - pc.x) < 1.6 and absf(tp.z - pc.z) < 1.6 and tp.y < 1.7 and tb.node.linear_velocity.y < 9.0:
				var lv := tb.node.linear_velocity
				tb.node.linear_velocity = Vector3(lv.x, 16.0, lv.z)
	# vacio: reaparecer en su sitio
	for id in bodies:
		var b: Body = bodies[id]
		if b.node.global_position.y < VOID_Y:
			_respawn(b)
			if b.is_player:
				_toast("¡J%d se cayó al vacío!" % (id - 99))
			else:
				_toast("¡Se cayó %s!" % b.label)
	_count_delivery()
	snap_n += 1
	if snap_n % 2 == 0:
		_send_snapshot()
	hud_t -= delta
	if hud_t <= 0.0:
		hud_t = 0.25
		rpc("_rpc_hud", scores, scored_mask, in_zone, state, msg if msg_t > 0.0 else "")
	if Input.is_key_pressed(KEY_R) and state != "play":
		_restart()


func _step_player(p: Pl, delta: float) -> void:
	var rb := p.body.node
	var dir := Vector3(p.move.x, 0, p.move.y)
	if dir.length() > 0.1:
		p.face = dir.normalized()
	var v := rb.linear_velocity
	var hv := Vector3(v.x, 0, v.z)
	var grounded := _on_ground(rb)
	# golpe fuerte (empujon, barra, mueble lanzado) -> el cubo queda tumbado un momento
	p.stun = maxf(0.0, p.stun - delta)
	p.regrab_cd = maxf(0.0, p.regrab_cd - delta)
	var impact := Vector3(v.x - p.prev_v.x, 0, v.z - p.prev_v.z).length()
	if impact > 9.0 and p.stun <= 0.0:
		p.stun = 1.0
		p.held = null
		p.regrab_cd = 1.0
		shake = maxf(shake, 0.35)
	var stunned := p.stun > 0.0
	rb.angular_damp = 0.25 if stunned else 1.2
	var ctrl := 0.2 if stunned else 1.0
	# movimiento por fuerzas: se siente "resbaladizo" y torpe, a proposito
	if dir.length() > 0.1 and hv.length() < 7.0:
		rb.apply_central_force(dir * (95.0 if grounded else 40.0) * ctrl)
	elif grounded and not stunned:
		rb.apply_central_force(-hv * 6.0)
	if p.jump and not p.prev_jump and grounded and not stunned:
		rb.linear_velocity = Vector3(v.x, 8.5, v.z)
	p.prev_jump = p.jump
	if not stunned:
		# mantenerse de pie (casi): par hacia arriba + giro hacia donde miras
		var up := rb.global_transform.basis.y
		rb.apply_torque(up.cross(Vector3.UP) * 55.0 - rb.angular_velocity * 3.5)
		var fwd := -rb.global_transform.basis.z
		var want := atan2(-p.face.x, -p.face.z)
		var cur := atan2(-fwd.x, -fwd.z)
		rb.apply_torque(Vector3.UP * wrapf(want - cur, -PI, PI) * 14.0)
	# empujon (o LANZAR el mueble que llevas)
	p.shove_cd = maxf(0.0, p.shove_cd - delta)
	if p.shove and not p.prev_shove and p.shove_cd <= 0.0 and not stunned:
		if p.held != null:
			var thrown := p.held.node
			var spd := clampf(15.0 - thrown.mass * 0.3, 3.0, 12.0)
			thrown.apply_central_impulse((p.face + Vector3.UP * 0.55).normalized() * thrown.mass * spd)
			p.held = null
			p.regrab_cd = 0.6
			p.shove_cd = 0.6
			shake = maxf(shake, 0.2)
		else:
			p.shove_cd = 1.0
			for id in bodies:
				var o: Body = bodies[id]
				if o == p.body:
					continue
				var dv := o.node.global_position - rb.global_position
				if dv.length() < 2.8:
					var power := 58.0 if o.is_player else 9.0 * o.node.mass
					o.node.apply_central_impulse((dv.normalized() + Vector3.UP * 0.35) * power)
			shake = maxf(shake, 0.25)
	p.prev_shove = p.shove
	# agarrar muebles
	if p.grab and p.regrab_cd <= 0.0 and not stunned:
		if p.held == null:
			p.held = _nearest_item(rb.global_position)
		if p.held != null:
			p.held.holders[p.slot] = stime
			p.held.nh += 1
			var it2 := p.held.node
			var w := it2.mass * 9.8
			var base := rb.global_position + p.face * (1.4 + p.held.half.x * 0.6)
			var ip := it2.global_position
			# tirón horizontal (muelle hacia delante del jugador) con tope por agarre
			var raw := Vector3(base.x - ip.x, 0, base.z - ip.z) * 90.0 - Vector3(it2.linear_velocity.x, 0, it2.linear_velocity.z) * 6.0
			var fh := raw.limit_length(grip_pull)
			# sostén vertical: aguanta casi todo el peso hasta el tope del agarre (los pesados se arrastran)
			var share := float(maxi(1, p.held.nh_prev))
			var fy := clampf((w * 0.9 + (rb.global_position.y + 0.35 - ip.y) * 60.0 - it2.linear_velocity.y * 8.0) / share, 0.0, grip_lift)
			it2.apply_central_force(fh + Vector3.UP * fy)
			it2.apply_torque(-it2.angular_velocity * it2.mass * 0.6)
			it2.linear_damp = 0.4 + clampf(it2.mass / 45.0, 0.0, 1.0) * 1.2
			# correa: el mueble frena al jugador (mas cuanto mas se aleja)
			rb.apply_central_force(-raw.limit_length(400.0) * 0.35)
	else:
		p.held = null
	p.prev_v = rb.linear_velocity


func _on_ground(rb: RigidBody3D) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(rb.global_position, rb.global_position + Vector3.DOWN * 0.62)
	q.exclude = [rb.get_rid()]
	return not space.intersect_ray(q).is_empty()


func _nearest_item(pos: Vector3) -> Body:
	var best: Body = null
	var bd := 1e9
	for b in items:
		var d := b.node.global_position.distance_to(pos)
		var reach := 1.9 + b.half.length() * 0.6
		if d < reach and d < bd:
			bd = d
			best = b
	return best


func _respawn(b: Body) -> void:
	var rid := b.node.get_rid()
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, b.home)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	for slot in players:
		var p: Pl = players[slot]
		if p.held == b:
			p.held = null
		if p.body == b:
			p.prev_v = Vector3.ZERO
			p.stun = 0.0


func _count_delivery() -> void:
	var aabb := AABB(ZONE_CENTER - ZONE_HALF, ZONE_HALF * 2.0)
	var inz := 0
	scored_mask = 0
	for i in items.size():
		var b := items[i]
		if aabb.has_point(b.node.global_position):
			inz += 1
			if not b.scored:
				_award(b)
		if b.scored:
			scored_mask |= 1 << i
	in_zone = inz
	if state == "play" and not items.is_empty() and inz == items.size():
		state = "won"
		_toast("¡Último mueble en el camión!")


## Reparte los puntos del mueble entre quienes lo han estado sujetando (si cooperan, se reparten).
func _award(b: Body) -> void:
	b.scored = true
	var crew: Array[int] = []
	for slot in b.holders:
		if players.has(slot) and stime - float(b.holders[slot]) < 4.0:
			crew.append(slot)
	if crew.is_empty():
		# entro de otra forma (lanzado, empujado...): para el jugador mas cercano
		var bd := 5.0
		for slot in players:
			var d := (players[slot] as Pl).body.node.global_position.distance_to(b.node.global_position)
			if d < bd:
				bd = d
				crew = [slot]
	if crew.is_empty():
		_toast("%s entró solo (sin puntos)" % b.label)
		return
	crew.sort_custom(func(x: int, y: int) -> bool: return float(b.holders.get(x, 0.0)) > float(b.holders.get(y, 0.0)))
	var share := b.points / crew.size()
	var rest := b.points - share * crew.size()
	for i in crew.size():
		scores[crew[i]] += share + (rest if i == 0 else 0)
	if crew.size() == 1:
		_toast("¡J%d entrega %s! +%d" % [crew[0] + 1, b.label, b.points])
	else:
		var names: Array[String] = []
		for x in crew:
			names.append("J%d" % (x + 1))
		_toast("¡%s entregan %s! +%d (a repartir)" % [", ".join(names), b.label, b.points])


func _restart() -> void:
	for id in bodies:
		_respawn(bodies[id])
	for b in items:
		b.scored = false
		b.holders.clear()
	scores = PackedInt32Array([0, 0, 0, 0])
	scored_mask = 0
	in_zone = 0
	state = "play"
	_toast("¡Otra mudanza!")


func _ranking_text() -> String:
	var best := -1
	var names: Array[String] = []
	var lines: Array[String] = []
	for slot in 4:
		if not players.has(slot):
			continue
		lines.append("J%d  %d pts" % [slot + 1, scores[slot]])
		if scores[slot] > best:
			best = scores[slot]
			names = ["J%d" % (slot + 1)]
		elif scores[slot] == best:
			names.append("J%d" % (slot + 1))
	if lines.size() <= 1:
		return "Has terminado con %d puntos" % maxi(best, 0)
	var head := "GANA %s con %d puntos" % [names[0], best]
	if names.size() > 1:
		head = "EMPATE entre %s (%d puntos)" % [" y ".join(names), best]
	return head + "\n" + "   ·   ".join(lines)


# ============================================================ sincronizacion
func _send_snapshot() -> void:
	var arr := PackedFloat32Array()
	arr.append(stime)
	arr.append(float(bodies.size()))
	for id in bodies:
		var b: Body = bodies[id]
		var t := b.node.global_transform
		var q := t.basis.get_rotation_quaternion()
		arr.append_array([float(id), t.origin.x, t.origin.y, t.origin.z, q.x, q.y, q.z, q.w])
	var held_pairs: Array[float] = []
	for slot in players:
		var p: Pl = players[slot]
		if p.held != null:
			held_pairs.append(float(p.body.id))
			held_pairs.append(float(p.held.id))
	arr.append(float(held_pairs.size() / 2))
	arr.append_array(held_pairs)
	snaps_sent += 1
	rpc("_rpc_snap", arr)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_snap(arr: PackedFloat32Array) -> void:
	if not world_built:
		return
	snaps_got += 1
	stime = arr[0]
	var n := int(arr[1])
	var i := 2
	for k in n:
		var id := int(arr[i])
		if bodies.has(id):
			var b: Body = bodies[id]
			b.target = Transform3D(Basis(Quaternion(arr[i + 4], arr[i + 5], arr[i + 6], arr[i + 7])), Vector3(arr[i + 1], arr[i + 2], arr[i + 3]))
			if not b.has_target:
				b.node.global_transform = b.target
			b.has_target = true
		i += 8
	var np := int(arr[i])
	i += 1
	for p in players.values():
		(p as Pl).held = null
	for k in np:
		var pid := int(arr[i]) - 100
		var iid := int(arr[i + 1])
		if players.has(pid) and bodies.has(iid):
			(players[pid] as Pl).held = bodies[iid]
		i += 2


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_hud(sc: PackedInt32Array, mask: int, inz: int, st: String, m: String) -> void:
	scores = sc
	scored_mask = mask
	in_zone = inz
	for i in items.size():
		items[i].scored = (mask & (1 << i)) != 0
	state = st
	if m != "" and m != msg:
		msg = m
		msg_t = 3.0


# ============================================================ vista
func _process(delta: float) -> void:
	run_t += delta
	_screenshots()
	if quit_at > 0.0 and run_t > quit_at:
		_finish_test()
		return
	if not world_built:
		return
	if not multiplayer.is_server():
		for id in bodies:
			var b: Body = bodies[id]
			if b.has_target:
				var k := minf(1.0, 18.0 * delta)
				b.node.global_transform = Transform3D(
					b.node.global_transform.basis.slerp(b.target.basis, k),
					b.node.global_position.lerp(b.target.origin, k))
		bar.rotation.y = stime * 1.25
	for b in items:
		b.tag3d.global_position = b.node.global_position + Vector3(0, b.half.y + 0.9, 0)
		b.tag3d.text = "%d pts" % b.points if not b.scored else "OK %d" % b.points
		b.tag3d.modulate = Color(1, 1, 0.5) if not b.scored else Color(0.5, 1, 0.5)
	for slot in players:
		var p: Pl = players[slot]
		p.tag.global_position = p.body.node.global_position + Vector3(0, 1.3, 0)
		if p.held != null:
			var a := p.body.node.global_position
			var c := p.held.node.global_position
			var len := a.distance_to(c)
			p.beam.visible = len > 0.1
			p.beam.scale = Vector3(1, 1, maxf(len, 0.01))
			p.beam.global_position = (a + c) * 0.5
			if len > 0.05:
				p.beam.look_at(c, Vector3.UP)
		else:
			p.beam.visible = false
	_update_cam(delta)
	_update_ui(delta)


func _update_cam(delta: float) -> void:
	# una sola camara compartida: encuadra a todos los jugadores locales (sin pantalla dividida)
	var pts: Array[Vector3] = []
	var any_local := false
	for s in players:
		if (players[s] as Pl).local:
			any_local = true
	for s in players:
		var p: Pl = players[s]
		if multiplayer.is_server():
			if p.local or not any_local:
				pts.append(p.body.node.global_position)
		elif s == my_slot:
			pts.append(p.body.node.global_position)
	var focus := Vector3(0, 0, 4)
	var spread := 0.0
	if not pts.is_empty():
		focus = Vector3.ZERO
		for q in pts:
			focus += q
		focus /= float(pts.size())
		for q in pts:
			spread = maxf(spread, q.distance_to(focus))
	spread = minf(spread, 26.0)
	var target := focus + Vector3(0, 13.0 + spread * 1.0, 11.0 + spread * 0.8)
	cam_pos = cam_pos.lerp(target, minf(1.0, 4.0 * delta))
	shake = maxf(0.0, shake - delta * 2.0)
	var off := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), 0) * shake * 0.4
	cam.position = cam_pos + off
	cam.look_at(focus + Vector3(0, 0, -1.5), Vector3.UP)


func _update_ui(delta: float) -> void:
	lbl_info.text = "MUEBLES EN EL CAMIÓN: %d / %d" % [in_zone, items.size()]
	_update_roster()
	msg_t -= delta
	lbl_banner.text = msg
	lbl_banner.visible = msg_t > 0.0
	if state == "won":
		lbl_end.text = "¡MUDANZA COMPLETADA!\n" + _ranking_text() + "\n\nEl anfitrión pulsa R para repetir"
	else:
		lbl_end.text = ""


# ============================================================ bot y pruebas
func _bot_input(slot: int) -> Dictionary:
	var out := {"move": Vector2.ZERO, "jump": false, "grab": false, "shove": false}
	if not players.has(slot):
		return out
	var bp: Pl = players[slot]
	var me: Vector3 = bp.body.node.global_position
	var zone := AABB(ZONE_CENTER - ZONE_HALF, ZONE_HALF * 2.0)
	var best: Body = null
	var bd := 1e9
	for b in items:
		var pos := b.node.global_position
		if zone.has_point(pos) or b.points > 25 or b.scored:
			continue
		var d := pos.distance_to(me)
		if d < bd:
			bd = d
			best = b
	if best == null:
		return out
	var goal := Vector3.ZERO
	if bd > 2.3 and bp.bgrab <= 0.0:
		goal = best.node.global_position
	else:
		bp.bgrab = 3.0 if bd <= 2.6 else maxf(0.0, bp.bgrab - get_physics_process_delta_time())
		out["grab"] = true
		goal = Vector3(0, 0, me.z - 8.0)
		if me.z < -46.0:
			goal = ZONE_CENTER
		elif absf(me.x) > 1.2:
			goal = Vector3(0, 0, me.z - 1.0)
	var dv := goal - me
	dv.y = 0
	if dv.length() > 0.3:
		var d2 := dv.normalized()
		out["move"] = Vector2(d2.x, d2.z)
	bp.bjump -= get_physics_process_delta_time()
	if bp.bjump <= 0.0:
		bp.bjump = 1.6 + float(slot) * 0.3
		out["jump"] = true
	return out


func _screenshots() -> void:
	if shot_times.is_empty() or shot_dir == "":
		return
	if run_t >= shot_times[0]:
		var tt: float = shot_times.pop_front()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/shot_%03d.png" % [shot_dir, int(tt)])


func _finish_test() -> void:
	var role := "ANFITRION" if multiplayer.is_server() else "CLIENTE"
	var line := "AUTOTEST %s jugadores=%d en_camion=%d/%d puntos=%s snaps_enviados=%d snaps_recibidos=%d estado=%s" % [role, players.size(), in_zone, items.size(), scores, snaps_sent, snaps_got, state]
	var pos := ""
	for b in items:
		pos += " %s(%.1f,%.1f,%.1f)" % [b.label.left(3), b.node.global_position.x, b.node.global_position.y, b.node.global_position.z]
	print(line)
	print("AUTOTEST ", role, " items:", pos)
	get_tree().quit()


func _update_roster() -> void:
	var lines: Array[String] = []
	for slot in 4:
		if not players.has(slot):
			continue
		var p: Pl = players[slot]
		var who := "Online" if not p.local else _device_name(p.device)
		if p.lost:
			who += "  ¡SIN CONEXIÓN!"
		lines.append("J%d  %d pts   %s" % [slot + 1, scores[slot], who])
	lbl_roster.text = "\n".join(lines)
	lbl_join.visible = multiplayer.is_server() and players.size() < 4 and not bot
	var free := 4 - players.size()
	lbl_join.text = "¿Quieres jugar? Usa cualquier tecla (WASD / flechas) o botón de mando: el primer dispositivo es J1, el siguiente J2...   [hay %d hueco(s)]\nÚltima entrada detectada: %s      Mandos conectados: %d      (salir: F1 / F2 / botón Atrás)" % [free, last_input_txt, Input.get_connected_joypads().size()]


## Prueba de la asignacion de dispositivos (sin mandos reales): --devtest
func _run_devtest() -> void:
	var fails: Array[String] = []
	var check := func(name: String, got: Variant, want: Variant) -> void:
		if got != want:
			fails.append("%s: obtenido %s, esperado %s" % [name, got, want])
	check.call("kbA", _request_join(DEV_KB_A), "unido")
	check.call("kbA otra vez", _request_join(DEV_KB_A), "ya")
	check.call("mando0", _request_join(0), "unido")
	check.call("mando0 otra vez", _request_join(0), "ya")
	check.call("flechas antes de pulsar", _slot_of_device(DEV_KB_B), -1)
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_UP
	ev.keycode = KEY_UP
	ev.pressed = true
	Input.parse_input_event(ev)
	var jb := InputEventJoypadMotion.new()
	jb.device = 3
	jb.axis = JOY_AXIS_LEFT_X
	jb.axis_value = 0.9
	Input.parse_input_event(jb)
	await get_tree().process_frame
	await get_tree().process_frame
	check.call("evento flecha -> teclado 2", _slot_of_device(DEV_KB_B) >= 0, true)
	check.call("evento stick mando 3", _slot_of_device(3) >= 0, true)
	check.call("teclado 2 ya unido", _request_join(DEV_KB_B), "ya")
	check.call("5to mando", _request_join(9), "llena")
	var s3 := _slot_of_device(3)
	_on_joy_changed(3, false)
	check.call("mando 3 perdido", (players[s3] as Pl).lost, true)
	check.call("entrada de jugador sin mando", _input_for(players[s3])["move"], Vector2.ZERO)
	_on_joy_changed(3, true)
	check.call("mando 3 vuelve", (players[s3] as Pl).lost, false)
	_on_joy_changed(3, false)
	check.call("otro mando ocupa el hueco", _request_join(7), "reasignado")
	check.call("mando 7 es de J%d" % (s3 + 1), _slot_of_device(7), s3)
	check.call("mando 3 ya no esta", _slot_of_device(3), -1)
	check.call("salir mando 0", _request_leave(0), true)
	check.call("salir mando 0 otra vez", _request_leave(0), false)
	check.call("hueco liberado", _request_join(11), "unido")
	check.call("jugadores totales", players.size(), 4)
	var ids: Dictionary = {}
	for s in players:
		var p: Pl = players[s]
		ids[p.device] = true
	check.call("dispositivos sin duplicar", ids.size(), 4)
	# --- escenarios del orden J1/J2 (se reinicia la sala)
	for s in players.keys():
		_remove_player(s)
	var order: Array = []
	_request_join(5)
	_request_join(DEV_KB_A)
	_request_join(DEV_KB_B)
	for s in 4:
		if players.has(s):
			order.append((players[s] as Pl).device)
	check.call("orden mando-primero: J1=mando 5, J2=teclado 1, J3=teclado 2", order, [5, DEV_KB_A, DEV_KB_B])
	for s in players.keys():
		_remove_player(s)
	order.clear()
	_request_join(DEV_KB_B)
	_request_join(4)
	for s in 4:
		if players.has(s):
			order.append((players[s] as Pl).device)
	check.call("orden flechas-primero: J1=teclado 2, J2=mando 4", order, [DEV_KB_B, 4])
	# --- movimiento simultaneo e independiente de dos teclados (eventos reales de tecla mantenida)
	for s in players.keys():
		_remove_player(s)
	await get_tree().physics_frame
	var kd := InputEventKey.new()
	kd.physical_keycode = KEY_D
	kd.keycode = KEY_D
	kd.pressed = true
	Input.parse_input_event(kd)
	var kl := InputEventKey.new()
	kl.physical_keycode = KEY_LEFT
	kl.keycode = KEY_LEFT
	kl.pressed = true
	Input.parse_input_event(kl)
	for i in 90:
		await get_tree().physics_frame
	var sa := _slot_of_device(DEV_KB_A)
	var sb := _slot_of_device(DEV_KB_B)
	check.call("D unio al teclado 1", sa >= 0, true)
	check.call("flecha izquierda unio al teclado 2", sb >= 0, true)
	if sa >= 0 and sb >= 0:
		var xa: float = (players[sa] as Pl).body.node.global_position.x
		var xb: float = (players[sb] as Pl).body.node.global_position.x
		var ha: float = (players[sa] as Pl).body.home.origin.x
		var hb: float = (players[sb] as Pl).body.home.origin.x
		check.call("J1 (D) avanza a la derecha", xa > ha + 0.8, true)
		check.call("J2 (flecha izq.) avanza a la izquierda", xb < hb - 0.8, true)
		print("DEVTEST movimiento: J1 dx=%.2f  J2 dx=%.2f" % [xa - ha, xb - hb])
	kd.pressed = false
	kl.pressed = false
	Input.parse_input_event(kd)
	Input.parse_input_event(kl)
	# --- escenario pedido: primero un mando (J1), luego el teclado (J2), moviendose a la vez
	for s in players.keys():
		_remove_player(s)
	await get_tree().physics_frame
	var pm := InputEventJoypadMotion.new()
	pm.device = 3
	pm.axis = JOY_AXIS_LEFT_Y
	pm.axis_value = 1.0
	Input.parse_input_event(pm)
	await get_tree().physics_frame
	await get_tree().physics_frame
	kd.pressed = true
	Input.parse_input_event(kd)
	for i in 90:
		await get_tree().physics_frame
	check.call("mando primero = J1 (hueco 0)", _slot_of_device(3), 0)
	check.call("teclado despues = J2 (hueco 1)", _slot_of_device(DEV_KB_A), 1)
	if players.has(0) and players.has(1):
		var p1: Vector3 = (players[0] as Pl).body.node.global_position
		var p2: Vector3 = (players[1] as Pl).body.node.global_position
		var h1: Vector3 = (players[0] as Pl).body.home.origin
		var h2: Vector3 = (players[1] as Pl).body.home.origin
		check.call("J1 (stick abajo) se mueve en Z", p1.z > h1.z + 0.8 or p1.z >= 11.0, true)
		check.call("J2 (tecla D) se mueve en X", p2.x > h2.x + 0.8, true)
		print("DEVTEST mando+teclado: J1 dz=%.2f  J2 dx=%.2f" % [p1.z - h1.z, p2.x - h2.x])
	pm.axis_value = 0.0
	Input.parse_input_event(pm)
	kd.pressed = false
	Input.parse_input_event(kd)
	if fails.is_empty():
		print("DEVTEST OK: asignación de teclado/mandos correcta")
	else:
		for f in fails:
			print("DEVTEST FALLO ", f)
	get_tree().quit()


## Prueba: cuanto consigue mover cada mueble UN solo jugador manteniendo agarrado y empujando 6 s.
func _run_dragtest() -> void:
	for n in dragn:
		_add_local(200 + n, true)
	await get_tree().create_timer(0.5).timeout
	var p: Pl = players[0]
	for i in items.size():
		var it := items[i]
		p.held = null
		forced_input = NO_INPUT
		for j in items.size():
			_place(items[j], Vector3(-12.0 + float(j % 4) * 8.0, 1.2, -13.0 + float(j / 4) * 3.0))
		_place(p.body, Vector3(0, 0.6, 2))
		if dragn > 1:
			_place((players[1] as Pl).body, Vector3(1.4, 0.6, 2))
		_place(it, Vector3(0, it.half.y + 0.05, 0.0))
		await get_tree().create_timer(0.8).timeout
		var z0 := it.node.global_position.z
		forced_input = {"move": Vector2(0, -1), "jump": false, "grab": true, "shove": false}
		var ymax := 0.0
		for k in 360:
			await get_tree().physics_frame
			ymax = maxf(ymax, it.node.global_position.y - it.half.y)
		var dz := z0 - it.node.global_position.z
		print("DRAG %-8s masa=%4.0f  recorrido=%5.1f m en 6 s  (%.2f m/s)  altura max=%.2f" % [it.label, it.node.mass, dz, dz / 6.0, ymax])
	get_tree().quit()


func _place(b: Body, pos: Vector3) -> void:
	var rid := b.node.get_rid()
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis.IDENTITY, pos))
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)


## Prueba de puntuacion: J1 entrega 3 muebles, J2 entrega 2, J1+J2 cooperan en el piano, otro entra "solo".
func _run_scoretest() -> void:
	_add_local(200, true)
	_add_local(201, true)
	forced_input = NO_INPUT
	await get_tree().create_timer(0.5).timeout
	var plan := {0: [0], 1: [1], 2: [0, 1]}   # indice de mueble -> jugadores que lo sujetaron
	var who := [[0], [1], [0, 1], [0], [1], [0], [], [1]]
	for i in items.size():
		for sl in who[i]:
			items[i].holders[sl] = stime
		_place(items[i], ZONE_CENTER + Vector3(-3.0 + float(i % 4) * 2.0, -0.3 + float(i / 4) * 1.6, -1.0 + float(i / 4)))
		await get_tree().create_timer(0.35).timeout
	await get_tree().create_timer(1.0).timeout
	print("SCORE puntos=", scores, " en_camion=", in_zone, "/", items.size(), " estado=", state)
	print("SCORE ranking: ", _ranking_text().replace("\n", " | "))
	var total := 0
	for it in items:
		total += it.points
	var expected := 0
	for v in scores:
		expected += v
	print("SCORE total repartido=", expected, " de ", total, " (el mueble sin sujetar queda para el jugador mas cercano o nadie)")
	get_tree().quit()
