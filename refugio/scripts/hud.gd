class_name Hud
extends Control
## Interfaz dibujada a 320x180 con las fuentes bitmap de pixelfx: barras, municion,
## menu de construccion, tarjetas de mejora, pantalla de titulo y fin de partida.

const C_TEXT := Color(0.92, 0.92, 0.96)
const C_DIM := Color(0.62, 0.64, 0.74)
const C_GOLD := Color(1.0, 0.82, 0.28)
const C_RED := Color(0.95, 0.32, 0.3)
const C_GREEN := Color(0.4, 0.9, 0.5)
const C_PANEL := Color(0.07, 0.07, 0.11, 0.82)

var main: Main
var _cross: Texture2D
var _coin: Texture2D


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cross = Art.get_tex("cross")
	_coin = Art.get_tex("coin")


func card_rect(i: int) -> Rect2:
	return Rect2(14 + i * 100, 56, 92, 92)


func _process(_delta: float) -> void:
	if main.phase == Main.Phase.UPGRADE and Input.is_action_just_pressed("fire"):
		var m := get_local_mouse_position()
		for i in main.cards.size():
			if card_rect(i).has_point(m):
				main.pick_card(i)
				return


# ---------------------------------------------------------------- texto

func _size(font: Font) -> int:
	return Game.big_size if font == Game.big_font else Game.mini_size


func _text(font: Font, s: String, pos: Vector2, col: Color = C_TEXT, align: int = HORIZONTAL_ALIGNMENT_LEFT,
		scale: float = 1.0, shadow: bool = true) -> void:
	var fs := _size(font)
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * scale
	var x := pos.x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= w * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= w
	x = roundf(x)
	var y := roundf(pos.y)
	draw_set_transform(Vector2(x, y), 0.0, Vector2(scale, scale))
	var base := font.get_ascent(fs)
	if shadow:
		draw_string(font, Vector2(1, base + 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.85 * col.a))
	draw_string(font, Vector2(0, base), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _bar(pos: Vector2, w: float, ratio: float, col: Color, back: Color = Color(0.12, 0.1, 0.14, 0.9)) -> void:
	draw_rect(Rect2(pos - Vector2(1, 1), Vector2(w + 2, 7)), Color(0, 0, 0, 0.85))
	draw_rect(Rect2(pos, Vector2(w, 5)), back)
	draw_rect(Rect2(pos, Vector2(w * clampf(ratio, 0.0, 1.0), 5)), col)
	draw_rect(Rect2(pos, Vector2(w * clampf(ratio, 0.0, 1.0), 1)), col.lightened(0.35))


# ---------------------------------------------------------------- dibujo

func _draw() -> void:
	var b := Game.big_font
	var m := Game.mini_font
	if main == null or b == null:
		return
	var ph := main.phase
	if ph == Main.Phase.TITLE:
		_draw_title()
	else:
		_draw_hud()
		match ph:
			Main.Phase.UPGRADE: _draw_cards()
			Main.Phase.GAMEOVER: _draw_gameover()
	if get_tree().paused:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6))
		_text(b, "PAUSA", Vector2(160, 54), C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, 3.0)
		_text(m, "ESC  CONTINUAR", Vector2(160, 100), C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
		_text(m, "ENTER  SALIR AL MENU", Vector2(160, 110), C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
		_text(m, "F11  PANTALLA COMPLETA", Vector2(160, 120), C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_draw_cursor()


func _draw_cursor() -> void:
	var pos := get_local_mouse_position()
	if main.phase in [Main.Phase.BUILD, Main.Phase.WAVE, Main.Phase.COUNTDOWN] and main.player.using_pad and not get_tree().paused:
		pos = main.world_to_screen(main.player.global_position + Vector2(0, -6) + main.player.aim * 40.0)
	if main.player.using_pad and main.phase in [Main.Phase.UPGRADE, Main.Phase.TITLE]:
		return
	draw_texture(_cross, (pos - Vector2(4, 4)).round())


func _draw_hud() -> void:
	var b := Game.big_font
	var m := Game.mini_font
	var p := main.player
	# --- vida y refugio
	_text(m, "VIDA", Vector2(4, 3), C_DIM)
	_bar(Vector2(32, 3), 56, p.hp / p.max_hp, C_GREEN if p.hp > p.max_hp * 0.35 else C_RED)
	_text(m, "REFUGIO", Vector2(4, 13), C_DIM)
	var core_r := main.core.hp / main.core.max_hp
	_bar(Vector2(32, 13), 56, core_r, Color(0.35, 0.8, 0.95) if core_r > 0.35 else C_RED)
	# --- oleada
	_text(b, "OLEADA %d" % main.wave, Vector2(160, 3), C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	var sub := ""
	match main.phase:
		Main.Phase.BUILD: sub = "AMANECE... ATACAN EN %d" % int(ceil(main.timer))
		Main.Phase.COUNTDOWN: sub = "PREPARATE"
		Main.Phase.WAVE:
			var left := get_tree().get_nodes_in_group("zombies").size() + main._queue.size() + main._pending.size()
			sub = "ZOMBIS: %d" % left
		Main.Phase.UPGRADE: sub = "OLEADA SUPERADA"
	_text(m, sub, Vector2(160, 14), C_GOLD if main.phase == Main.Phase.BUILD else C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	if main.phase == Main.Phase.BUILD:
		_text(m, "ENTER ADELANTA LA NOCHE", Vector2(160, 21), Color(1, 1, 1, 0.45), HORIZONTAL_ALIGNMENT_CENTER)
	# --- chatarra
	draw_texture(_coin, Vector2(316 - 7, 3))
	_text(b, str(main.scrap), Vector2(306, 3), C_GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(m, "BAJAS %d" % main.kills, Vector2(316, 13), C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	# --- arma
	var w := p.weapon()
	_text(m, String(w["name"]), Vector2(4, 156), C_DIM)
	var ammo_col := C_TEXT if p.ammo[p.cur] > 3 else C_RED
	_text(b, "%d/%d" % [p.ammo[p.cur], p.mag_size()], Vector2(4, 164), ammo_col)
	if p.reloading:
		var total := float(w["reload"]) * float(main.st["reload_mult"])
		_bar(Vector2(4, 175), 40, 1.0 - p.reload_t / total, C_GOLD)
	var wx := 52.0
	for i in 3:
		if p.weapons_owned[i]:
			_text(m, str(i + 1), Vector2(wx + i * 8, 164), C_TEXT if i == p.cur else Color(1, 1, 1, 0.3))
	# esquiva
	var dash_ready := 1.0 - p.dash_cd / Player.DASH_COOLDOWN
	_bar(Vector2(52, 172), 20, dash_ready, Color(0.7, 0.85, 1.0) if dash_ready >= 1.0 else Color(0.4, 0.45, 0.6))
	# --- ayudas
	if main.phase == Main.Phase.BUILD or main.phase == Main.Phase.WAVE:
		_text(m, "B CONSTRUIR   E REPARAR   ESPACIO ESQUIVAR", Vector2(316, 173), Color(1, 1, 1, 0.35), HORIZONTAL_ALIGNMENT_RIGHT)
	# --- construccion
	if main.build_mode:
		_draw_build_bar()
	# --- aviso central
	if main.banner_t > 0.0 and main.phase != Main.Phase.UPGRADE:
		var a := clampf(main.banner_t / 0.5, 0.0, 1.0)
		var col := main.banner_color
		col.a = a
		_text(b, main.banner_text, Vector2(160, 58), col, HORIZONTAL_ALIGNMENT_CENTER, 2.0)
	if not p.alive:
		_text(b, "REAPARECES EN %d" % int(ceil(main._respawn_t)), Vector2(160, 80), C_RED, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_build_bar() -> void:
	var m := Game.mini_font
	var n := Game.BUILDABLES.size()
	var bw := 66.0
	var x0 := 160.0 - (n * (bw + 3.0) - 3.0) * 0.5
	var y := 140.0
	_text(m, "CLIC: COLOCAR   CLIC DER: VENDER   1-%d / RUEDA: ELEGIR   B: SALIR" % n, Vector2(160, 131), C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	for i in n:
		var it: Dictionary = Game.BUILDABLES[i]
		var r := Rect2(x0 + i * (bw + 3.0), y, bw, 22)
		var sel := i == main.build_idx
		draw_rect(r, C_PANEL)
		draw_rect(r, Color(0.5, 1.0, 0.7) if sel else Color(1, 1, 1, 0.18), false, 1.0)
		var afford: bool = main.scrap >= int(it["cost"])
		_text(m, "%d %s" % [i + 1, it["name"]], r.position + Vector2(4, 4), C_TEXT if sel else C_DIM)
		_text(m, "%d" % int(it["cost"]), r.position + Vector2(4, 13), C_GOLD if afford else C_RED)
		draw_texture(_coin, r.position + Vector2(r.size.x - 11, 12))


func _draw_cards() -> void:
	var b := Game.big_font
	var m := Game.mini_font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.62))
	_text(m, "ELIGE UNA MEJORA  (1-3 O CLIC)", Vector2(160, 44), C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	var mouse := get_local_mouse_position()
	for i in main.cards.size():
		var r := card_rect(i)
		var hot := r.has_point(mouse)
		var c: Dictionary = main.cards[i]
		draw_rect(r, Color(0.1, 0.11, 0.17, 0.95))
		draw_rect(r, C_GOLD if hot else Color(1, 1, 1, 0.25), false, 1.0)
		draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(r.size.x - 2, 14)), Color(0.2, 0.18, 0.3) if not hot else Color(0.4, 0.32, 0.12))
		_text(m, str(i + 1), r.position + Vector2(5, 5), C_GOLD)
		_text(b, String(c["name"]), r.position + Vector2(r.size.x * 0.5, 4), C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, 0.75 if String(c["name"]).length() > 9 else 1.0)
		var lines := String(c["desc"]).split("\n")
		for j in lines.size():
			_text(m, lines[j], r.position + Vector2(r.size.x * 0.5, 30 + j * 9), C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		_draw_card_icon(String(c["id"]), r.position + Vector2(r.size.x * 0.5, 68))
	if main.new_record:
		_text(m, "NUEVO RECORD", Vector2(160, 154), C_GOLD, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_card_icon(id: String, c: Vector2) -> void:
	var col := C_GOLD
	match id:
		"dmg", "tdmg", "crit":
			draw_rect(Rect2(c + Vector2(-8, -2), Vector2(16, 4)), col)
			draw_rect(Rect2(c + Vector2(4, -6), Vector2(4, 12)), col)
		"rate", "mag", "reload":
			for i in 4:
				draw_rect(Rect2(c + Vector2(-10 + i * 6, -6 + (i % 2) * 2), Vector2(3, 10)), col)
		"hp", "medic":
			draw_rect(Rect2(c + Vector2(-2, -8), Vector2(4, 16)), C_RED)
			draw_rect(Rect2(c + Vector2(-8, -2), Vector2(16, 4)), C_RED)
		"boots":
			draw_rect(Rect2(c + Vector2(-8, -6), Vector2(6, 10)), col)
			draw_rect(Rect2(c + Vector2(-8, 2), Vector2(14, 4)), col)
		"bhp", "core":
			draw_rect(Rect2(c + Vector2(-9, -6), Vector2(18, 12)), Color(0.55, 0.38, 0.22))
			draw_rect(Rect2(c + Vector2(-9, -1), Vector2(18, 2)), Color(0.35, 0.22, 0.12))
		"scrap":
			draw_texture(_coin, c - Vector2(3, 3))
			draw_texture(_coin, c + Vector2(2, 2))
		"shotgun", "smg":
			var tex := Art.get_tex("gun_shotgun" if id == "shotgun" else "gun_smg")
			draw_set_transform(c - Vector2(tex.get_width(), tex.get_height()), 0.0, Vector2(2, 2))
			draw_texture(tex, Vector2.ZERO)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_title() -> void:
	var b := Game.big_font
	var m := Game.mini_font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
	var t := Time.get_ticks_msec() / 1000.0
	_text(b, "HORDA CERO", Vector2(160, 22 + sin(t * 2.0) * 1.5), Color(0.95, 0.3, 0.28), HORIZONTAL_ALIGNMENT_CENTER, 4.0)
	_text(b, "REFUGIO", Vector2(160, 58), C_GOLD, HORIZONTAL_ALIGNMENT_CENTER, 2.0)
	_text(m, "DEFIENDE EL GENERADOR DURANTE LA NOCHE", Vector2(160, 82), C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_text(m, "CONSTRUYE POR EL DIA. SOBREVIVE POR LA NOCHE.", Vector2(160, 91), C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	var blink := int(t * 2.0) % 2 == 0
	if blink:
		_text(b, "ENTER O CLIC PARA JUGAR", Vector2(160, 112), C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_text(m, "WASD MOVER  RATON APUNTAR  CLIC DISPARAR  R RECARGAR  ESPACIO ESQUIVAR", Vector2(160, 136), C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_text(m, "B CONSTRUIR  E REPARAR  1-3 ARMAS  ESC PAUSA  F11 PANTALLA COMPLETA", Vector2(160, 145), C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_text(m, "MANDO: STICKS MOVER Y APUNTAR  RT DISPARAR  A ESQUIVAR  Y CONSTRUIR", Vector2(160, 154), C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	if Game.best_wave > 0:
		_text(m, "MEJOR: OLEADA %d  -  %d BAJAS" % [Game.best_wave, Game.best_kills], Vector2(160, 168), C_GOLD, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_gameover() -> void:
	var b := Game.big_font
	var m := Game.mini_font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0, 0, 0.55))
	_text(b, "EL REFUGIO HA CAIDO", Vector2(160, 38), C_RED, HORIZONTAL_ALIGNMENT_CENTER, 2.0)
	_text(b, "SOBREVIVISTE %d NOCHES" % maxi(main.wave - 1, 0), Vector2(160, 70), C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_text(m, "BAJAS: %d" % main.kills, Vector2(160, 88), C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_text(m, "MEJOR: OLEADA %d  -  %d BAJAS" % [Game.best_wave, Game.best_kills], Vector2(160, 98), C_GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	if main.new_record:
		_text(b, "NUEVO RECORD", Vector2(160, 112), C_GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	if int(Time.get_ticks_msec() / 500.0) % 2 == 0:
		_text(b, "ENTER PARA REINTENTAR", Vector2(160, 138), C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
