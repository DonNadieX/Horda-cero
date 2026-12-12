class_name SelfTest
extends Node
## Prueba de interaccion automatica (--interact): simula entradas reales (construir, vender, reparar,
## esquivar, cambiar de arma, pausa, morir y reaparecer) y comprueba el resultado.

var main: Main
var _f: int = 0
var _fails: int = 0
var _scrap_before: int = 0
var _structs_before: int = 0
var _core_hp_before: float = 0.0
var _placed: Structure


func _ok(cond: bool, what: String) -> void:
	if cond:
		print("PASS ", what)
	else:
		print("FAIL ", what)
		_fails += 1


func _count() -> int:
	return get_tree().get_nodes_in_group("structures").size()


func _press(a: String) -> void:
	Input.action_press(a)
	get_tree().create_timer(0.05, true, true).timeout.connect(func() -> void: Input.action_release(a))


func _physics_process(_d: float) -> void:
	_f += 1
	var m := main
	match _f:
		5:
			m.scrap = 500
			m.timer = 999.0
			_ok(m.phase == Main.Phase.BUILD, "fase de construccion al empezar")
		10:
			_press("build")
		14:
			_ok(m.build_mode, "B activa el modo construccion")
			m.build_idx = 1
			m.test_cursor = Game.CORE_POS + Vector2(48, 0)
			_scrap_before = m.scrap
			_structs_before = _count()
		18:
			_press("fire")
		24:
			_ok(_count() == _structs_before + 1, "clic coloca la torreta")
			_ok(m.scrap == _scrap_before - 60, "la torreta cuesta 60 de chatarra")
		26:
			_press("slot_4")
		30:
			_ok(m.build_idx == 3, "tecla 4 elige la mina")
			m.build_idx = 1
			_structs_before = _count()
		32:
			_press("fire")
		38:
			_ok(_count() == _structs_before, "no se puede construir encima de otra estructura")
			_scrap_before = m.scrap
		40:
			_press("sell")
		46:
			_ok(_count() == _structs_before - 1, "clic derecho vende la estructura")
			_ok(m.scrap > _scrap_before, "vender devuelve chatarra")
			_press("build")
		52:
			_ok(not m.build_mode, "B desactiva el modo construccion")
			m.test_cursor = Vector2.INF
			_core_hp_before = m.core.hp
			m.core.take_damage(120.0)
			_scrap_before = m.scrap
			m.player.global_position = Game.CORE_POS + Vector2(0, 22)
			Input.action_press("repair")
		120:
			Input.action_release("repair")
			_ok(m.core.hp > _core_hp_before - 120.0 + 20.0, "mantener E repara el refugio")
			_ok(m.scrap < _scrap_before, "reparar consume chatarra")
		124:
			_press("dash")
		128:
			_ok(m.player.dash_cd > 0.0, "espacio inicia la esquiva")
			m.player.weapons_owned = [true, true, true]
		132:
			_press("slot_2")
		136:
			_ok(m.player.cur == 1, "tecla 2 cambia a la escopeta")
			_press("slot_3")
		140:
			_ok(m.player.cur == 2, "tecla 3 cambia al subfusil")
			m.player.ammo[2] = 30
			Input.action_press("fire")
		170:
			Input.action_release("fire")
			_ok(m.player.ammo[2] < 30 or m.player.reloading, "mantener clic dispara")
		175:
			get_tree().paused = false
			_press("pause")
		180:
			_ok(get_tree().paused, "ESC pausa el juego")
			_press("pause")
		186:
			_ok(not get_tree().paused, "ESC reanuda el juego")
			m.timer = 0.5
		225:
			_ok(m.phase == Main.Phase.COUNTDOWN or m.phase == Main.Phase.WAVE, "al acabar el dia empieza la cuenta atras")
			m.player.take_damage(9999.0)
		230:
			_ok(not m.player.alive, "el jugador puede morir")
		580:
			_ok(m.player.alive, "el jugador reaparece tras 5 segundos")
			_ok(m.phase == Main.Phase.WAVE, "la oleada ha empezado")
			print("SELFTEST fallos=%d" % _fails)
			get_tree().quit(1 if _fails > 0 else 0)
