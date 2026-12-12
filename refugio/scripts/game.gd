extends Node
## Estado global: constantes, tabla de armas, mapa de entradas (teclado, raton y mando),
## fuentes bitmap y el mejor resultado guardado.

const WORLD := Rect2(0, 0, 640, 400)
const CORE_POS := Vector2(320, 200)
const BUILD_RADIUS := 104.0
const GRID := 8

# Capas de fisica (bits).
const L_SOLID := 1
const L_PLAYER := 2
const L_ZOMBIE := 4
const L_BARREL := 8
const L_STRUCT := 16

const SAVE_PATH := "user://refugio.cfg"

const WEAPONS: Array[Dictionary] = [
	{"name": "PISTOLA", "dmg": 14.0, "rate": 4.5, "mag": 12, "reload": 0.9, "spread": 2.0, "pellets": 1,
		"range": 230.0, "sfx": "shot", "muzzle": "muzzle_pistol", "shake": 0.6, "tracer": Color(1.0, 0.92, 0.55)},
	{"name": "ESCOPETA", "dmg": 8.0, "rate": 1.3, "mag": 6, "reload": 1.7, "spread": 15.0, "pellets": 7,
		"range": 120.0, "sfx": "shotgun", "muzzle": "muzzle_shotgun", "shake": 2.4, "tracer": Color(1.0, 0.8, 0.45)},
	{"name": "SUBFUSIL", "dmg": 8.0, "rate": 11.0, "mag": 30, "reload": 1.5, "spread": 6.0, "pellets": 1,
		"range": 200.0, "sfx": "rifle", "muzzle": "muzzle_smg", "shake": 0.5, "tracer": Color(1.0, 0.7, 0.4)},
]

const BUILDABLES: Array[Dictionary] = [
	{"id": "barricade", "name": "BARRICADA", "cost": 15},
	{"id": "turret_mg", "name": "TORRETA", "cost": 60},
	{"id": "turret_flame", "name": "LLAMAS", "cost": 90},
	{"id": "mine", "name": "MINA", "cost": 35},
]

var big_font: Font
var mini_font: Font
var big_size: int = 7
var mini_size: int = 5
var best_wave: int = 0
var best_kills: int = 0
var autotest: bool = false
var autotest_frames: int = 0
var show_mode: String = ""
var passive: bool = false
var interact_test: bool = false
var start_wave: int = 1
var shot_dir: String = ""
var shot_frames: PackedInt32Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	big_font = load("res://assets/font/big.fnt") as Font
	mini_font = load("res://assets/font/mini.fnt") as Font
	var bf := big_font as FontFile
	var mf := mini_font as FontFile
	if bf != null and bf.fixed_size > 0:
		big_size = bf.fixed_size
	if mf != null and mf.fixed_size > 0:
		mini_size = mf.fixed_size
	_register_inputs()
	_load_best()
	for a in OS.get_cmdline_user_args():
		if a == "--autotest":
			autotest = true
		elif a.begins_with("--show="):
			show_mode = a.get_slice("=", 1)
			autotest = true
		elif a.begins_with("--wave="):
			start_wave = maxi(1, int(a.get_slice("=", 1)))
		elif a == "--interact":
			interact_test = true
			autotest = true
		elif a == "--passive":
			passive = true
		elif a.begins_with("--shots="):
			shot_dir = a.get_slice("=", 1)
		elif a.begins_with("--shot-frames="):
			for f in a.get_slice("=", 1).split(","):
				shot_frames.append(int(f))
		elif a.begins_with("--frames="):
			autotest_frames = int(a.get_slice("=", 1))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("fullscreen"):
		var w := get_window()
		w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN


func save_best(wave: int, kills: int) -> bool:
	var record := false
	if wave > best_wave or (wave == best_wave and kills > best_kills):
		best_wave = wave
		best_kills = kills
		record = true
		var cfg := ConfigFile.new()
		cfg.set_value("best", "wave", best_wave)
		cfg.set_value("best", "kills", best_kills)
		cfg.save(SAVE_PATH)
	return record


func _load_best() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best_wave = int(cfg.get_value("best", "wave", 0))
		best_kills = int(cfg.get_value("best", "kills", 0))


func _register_inputs() -> void:
	_key("move_left", KEY_A)
	_key("move_left", KEY_LEFT)
	_key("move_right", KEY_D)
	_key("move_right", KEY_RIGHT)
	_key("move_up", KEY_W)
	_key("move_up", KEY_UP)
	_key("move_down", KEY_S)
	_key("move_down", KEY_DOWN)
	_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_axis("move_up", JOY_AXIS_LEFT_Y, -1.0)
	_axis("move_down", JOY_AXIS_LEFT_Y, 1.0)
	_axis("aim_left", JOY_AXIS_RIGHT_X, -1.0)
	_axis("aim_right", JOY_AXIS_RIGHT_X, 1.0)
	_axis("aim_up", JOY_AXIS_RIGHT_Y, -1.0)
	_axis("aim_down", JOY_AXIS_RIGHT_Y, 1.0)
	_mouse("fire", MOUSE_BUTTON_LEFT)
	_axis("fire", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_key("reload", KEY_R)
	_button("reload", JOY_BUTTON_X)
	_key("dash", KEY_SPACE)
	_key("dash", KEY_SHIFT)
	_button("dash", JOY_BUTTON_A)
	_key("build", KEY_B)
	_button("build", JOY_BUTTON_Y)
	_key("repair", KEY_E)
	_button("repair", JOY_BUTTON_B)
	_mouse("sell", MOUSE_BUTTON_RIGHT)
	_key("skip", KEY_ENTER)
	_key("skip", KEY_KP_ENTER)
	_button("skip", JOY_BUTTON_START)
	_key("pause", KEY_ESCAPE)
	_key("pause", KEY_P)
	_button("pause", JOY_BUTTON_BACK)
	_key("fullscreen", KEY_F11)
	_mouse("next_item", MOUSE_BUTTON_WHEEL_DOWN)
	_mouse("prev_item", MOUSE_BUTTON_WHEEL_UP)
	_button("next_item", JOY_BUTTON_RIGHT_SHOULDER)
	_button("prev_item", JOY_BUTTON_LEFT_SHOULDER)
	var keys: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]
	for i in keys.size():
		_key("slot_%d" % (i + 1), keys[i])
	_button("slot_1", JOY_BUTTON_DPAD_LEFT)
	_button("slot_2", JOY_BUTTON_DPAD_UP)
	_button("slot_3", JOY_BUTTON_DPAD_RIGHT)
	_button("slot_4", JOY_BUTTON_DPAD_DOWN)


func _ensure(action: String, deadzone: float = 0.25) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, deadzone)


func _key(action: String, code: Key) -> void:
	_ensure(action)
	var e := InputEventKey.new()
	e.physical_keycode = code
	InputMap.action_add_event(action, e)


func _mouse(action: String, button: MouseButton) -> void:
	_ensure(action)
	var e := InputEventMouseButton.new()
	e.button_index = button
	InputMap.action_add_event(action, e)


func _button(action: String, button: JoyButton) -> void:
	_ensure(action)
	var e := InputEventJoypadButton.new()
	e.button_index = button
	InputMap.action_add_event(action, e)


func _axis(action: String, axis: JoyAxis, value: float) -> void:
	_ensure(action)
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	InputMap.action_add_event(action, e)
