extends Node
## Todos los sonidos se sintetizan por codigo: el proyecto no necesita archivos de audio.

const RATE := 22050
const HEAR_DIST := 260.0

var listener: Node2D = null
var streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _idx: int = 0
var _rain: AudioStreamPlayer
var _wind: AudioStreamPlayer
var master_db: float = -4.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 16:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_generate()
	_wind = AudioStreamPlayer.new()
	_wind.stream = streams["wind"]
	_wind.volume_db = -22.0
	add_child(_wind)
	_wind.play()
	_rain = AudioStreamPlayer.new()
	_rain.stream = streams["rain"]
	_rain.volume_db = -80.0
	add_child(_rain)
	_rain.play()


## Reproduce un sonido. `at` lo atenua segun la distancia al oyente (la camara).
func play(sound: String, vol_db: float = 0.0, at: Variant = null, pitch: float = 1.0) -> void:
	if not streams.has(sound):
		return
	var v := vol_db + master_db
	if at is Vector2 and listener != null:
		var d: float = listener.global_position.distance_to(at as Vector2)
		if d > HEAR_DIST:
			return
		v -= d * 0.05
	var p := _pool[_idx]
	_idx = (_idx + 1) % _pool.size()
	p.stream = streams[sound]
	p.volume_db = v
	p.pitch_scale = pitch * randf_range(0.93, 1.07)
	p.play()


func set_rain(amount: float) -> void:
	_rain.volume_db = -80.0 if amount <= 0.01 else lerpf(-30.0, -14.0, clampf(amount, 0.0, 1.0))


func _wav(s: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i in s.size():
		data.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = s.size()
	return w


func _burst(dur: float, decay: float, lp: float, thump_hz: float, thump_amt: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var y := 0.0
	for i in n:
		var t := float(i) / RATE
		y += lp * (randf_range(-1.0, 1.0) - y)
		var env := exp(-t * decay)
		s[i] = (y * 1.6 + sin(TAU * thump_hz * t * (1.0 - t * 0.8)) * thump_amt) * env
	return s


func _voice(dur: float, f0: float, f1: float, vib: float, noise: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var y := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var k := t / dur
		var f := lerpf(f0, f1, k) + vib * sin(TAU * 5.0 * t)
		ph += f / RATE
		var saw := fmod(ph, 1.0) * 2.0 - 1.0
		y += 0.3 * (randf_range(-1.0, 1.0) - y)
		var trem := 0.65 + 0.35 * sin(TAU * 13.0 * t)
		s[i] = (saw * 0.45 + y * noise) * trem * sin(PI * k)
	return s


func _tone(dur: float, f0: float, f1: float, decay: float, square: bool = false) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		ph += lerpf(f0, f1, t / dur) / RATE
		var w := sin(TAU * ph)
		if square:
			w = 1.0 if fmod(ph, 1.0) < 0.5 else -1.0
			w *= 0.5
		s[i] = w * exp(-t * decay) * 0.6
	return s


func _generate() -> void:
	streams["shot"] = _wav(_burst(0.2, 24.0, 0.55, 170.0, 0.6))
	streams["rifle"] = _wav(_burst(0.14, 30.0, 0.7, 120.0, 0.5))
	streams["shotgun"] = _wav(_burst(0.42, 11.0, 0.4, 80.0, 0.8))
	streams["turret"] = _wav(_burst(0.1, 40.0, 0.8, 200.0, 0.3))
	streams["flame"] = _wav(_burst(0.35, 6.0, 0.25, 60.0, 0.1))
	streams["explode"] = _wav(_burst(0.8, 5.5, 0.15, 50.0, 0.9))
	streams["mine"] = _wav(_burst(0.5, 8.0, 0.2, 70.0, 0.8))
	streams["hit"] = _wav(_burst(0.06, 55.0, 0.2, 90.0, 0.3))
	streams["thump"] = _wav(_burst(0.1, 38.0, 0.12, 60.0, 0.7))
	streams["crit"] = _wav(_mix(_tone(0.12, 900.0, 1500.0, 20.0, true), _burst(0.1, 40.0, 0.5, 200.0, 0.3)))
	streams["growl"] = _wav(_voice(0.6, 95.0, 70.0, 14.0, 0.7))
	streams["scream"] = _wav(_voice(0.45, 420.0, 230.0, 30.0, 0.5))
	streams["roar"] = _wav(_voice(1.1, 62.0, 45.0, 6.0, 0.9))
	streams["horn"] = _wav(_mix(_tone(1.1, 110.0, 108.0, 2.0, true), _tone(1.1, 165.0, 162.0, 2.0, true)))
	streams["hurt"] = _wav(_tone(0.18, 260.0, 90.0, 12.0))
	streams["pickup"] = _wav(_mix(_tone(0.1, 660.0, 660.0, 12.0), _tone(0.2, 990.0, 990.0, 9.0)))
	streams["coin"] = _wav(_tone(0.12, 1200.0, 1700.0, 14.0, true))
	streams["build"] = _wav(_mix(_burst(0.08, 50.0, 0.3, 140.0, 0.5), _tone(0.12, 300.0, 450.0, 16.0, true)))
	streams["sell"] = _wav(_tone(0.15, 500.0, 220.0, 14.0, true))
	streams["deny"] = _wav(_tone(0.16, 160.0, 120.0, 12.0, true))
	streams["reload"] = _wav(_mix(_burst(0.05, 60.0, 0.9, 700.0, 0.3), _tone(0.07, 400.0, 400.0, 30.0, true)))
	streams["empty"] = _wav(_burst(0.04, 120.0, 0.9, 900.0, 0.2))
	streams["dash"] = _wav(_burst(0.2, 12.0, 0.5, 0.0, 0.0))
	streams["select"] = _wav(_tone(0.05, 700.0, 900.0, 30.0, true))
	streams["card"] = _wav(_mix(_tone(0.14, 523.0, 523.0, 9.0), _tone(0.28, 784.0, 784.0, 6.0)))
	streams["thunder"] = _wav(_burst(1.8, 2.2, 0.06, 40.0, 0.5))
	streams["countdown"] = _wav(_tone(0.12, 440.0, 440.0, 10.0, true))
	streams["go"] = _wav(_tone(0.3, 660.0, 880.0, 5.0, true))
	streams["gameover"] = _wav(_tone(1.0, 220.0, 55.0, 2.5, true))
	streams["wind"] = _wav(_noise_loop(3.0, 0.03, 4.0), true)
	streams["rain"] = _wav(_noise_loop(2.0, 0.4, 0.7), true)


func _mix(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var n := mini(a.size(), b.size())
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = (a[i] + b[i]) * 0.6
	return out


func _noise_loop(dur: float, lp: float, gain: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var y := 0.0
	for i in n:
		var t := float(i) / RATE
		y += lp * (randf_range(-1.0, 1.0) - y)
		s[i] = y * gain * (0.7 + 0.3 * sin(TAU * t / dur))
	return s
