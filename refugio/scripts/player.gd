class_name Player
extends CharacterBody2D
## El superviviente: se mueve con WASD o stick, apunta con raton o stick derecho,
## dispara con impacto instantaneo (hitscan), recarga, esquiva y repara.

signal died

const BASE_SPEED := 62.0
const DASH_SPEED := 190.0
const DASH_TIME := 0.16
const DASH_COOLDOWN := 0.9

var main: Main
var max_hp: float = 100.0
var hp: float = 100.0
var speed_mult: float = 1.0
var weapons_owned: Array[bool] = [true, false, false]
var cur: int = 0
var ammo: Array[int] = [12, 6, 30]
var fire_cd: float = 0.0
var reload_t: float = 0.0
var reloading: bool = false
var dash_t: float = 0.0
var dash_cd: float = 0.0
var dash_dir: Vector2 = Vector2.ZERO
var invuln: float = 0.0
var aim: Vector2 = Vector2.RIGHT
var alive: bool = true
var respawn_t: float = 0.0
var repairing: bool = false
var using_pad: bool = false
var forced_aim: Vector2 = Vector2.ZERO

var _frames: Array[Texture2D]
var _sprite: Sprite2D
var _gun: Sprite2D
var _anim_t: float = 0.0
var _light: PointLight2D
var _flash_t: float = 0.0
var _mat: ShaderMaterial
var _step_t: float = 0.0


func _ready() -> void:
	collision_layer = Game.L_PLAYER
	collision_mask = Game.L_SOLID | Game.L_STRUCT | Game.L_BARREL
	var cs := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 3.5
	cs.shape = shape
	add_child(cs)
	_frames = Art.person_frames("player")
	var sh := Sprite2D.new()
	sh.texture = Art.get_tex("shadow_m")
	sh.position = Vector2(0, -1)
	sh.z_index = -1
	add_child(sh)
	_sprite = Sprite2D.new()
	_sprite.texture = _frames[0]
	_sprite.offset = Vector2(0, -float(_frames[0].get_height()) * 0.5 + 1.0)
	_mat = ShaderMaterial.new()
	_mat.shader = Hit.shader()
	_sprite.material = _mat
	add_child(_sprite)
	_gun = Sprite2D.new()
	_gun.position = Vector2(0, -6)
	add_child(_gun)
	_light = PointLight2D.new()
	_light.texture = Art.cone_light(160)
	_light.texture_scale = 1.2
	_light.energy = 1.2
	_light.color = Color(1.0, 0.95, 0.8)
	_light.position = Vector2(0, -6)
	add_child(_light)
	_set_weapon_sprite()


func weapon() -> Dictionary:
	return Game.WEAPONS[cur]


func mag_size() -> int:
	return int(ceil(float(weapon()["mag"]) * float(main.st["mag_mult"])))


func reset_loadout() -> void:
	weapons_owned = [true, false, false]
	cur = 0
	for i in 3:
		ammo[i] = int(ceil(float(Game.WEAPONS[i]["mag"]) * float(main.st["mag_mult"])))
	reloading = false


func respawn(at: Vector2) -> void:
	alive = true
	hp = max_hp
	global_position = at
	invuln = 2.0
	visible = true
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if not alive:
		return
	fire_cd = maxf(0.0, fire_cd - delta)
	dash_cd = maxf(0.0, dash_cd - delta)
	invuln = maxf(0.0, invuln - delta)
	_flash_t = maxf(0.0, _flash_t - delta)
	_mat.set_shader_parameter("flash", 1.0 if _flash_t > 0.0 else 0.0)
	_update_aim()
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var spd := BASE_SPEED * speed_mult
	if dash_t > 0.0:
		dash_t -= delta
		velocity = dash_dir * DASH_SPEED
	else:
		velocity = velocity.move_toward(input * spd, 900.0 * delta)
		if Input.is_action_just_pressed("dash") and dash_cd <= 0.0 and main.phase != Main.Phase.UPGRADE:
			dash_dir = input if input.length() > 0.1 else aim
			dash_dir = dash_dir.normalized()
			dash_t = DASH_TIME
			dash_cd = DASH_COOLDOWN
			invuln = maxf(invuln, DASH_TIME + 0.08)
			Sfx.play("dash", -6.0)
			Fx.play("poof", global_position + Vector2(0, 2), {"scale": 0.5, "behind": true, "max_frames": 10, "fade": true})
	move_and_slide()
	global_position = global_position.clamp(Game.WORLD.position + Vector2(6, 8), Game.WORLD.end - Vector2(6, 4))
	# animacion
	var moving := velocity.length() > 8.0
	if moving:
		_anim_t += delta * (9.0 if dash_t <= 0.0 else 18.0)
		var f := int(_anim_t) % 2
		_sprite.texture = _frames[1 + f]
		_step_t -= delta
	else:
		_sprite.texture = _frames[0]
	_sprite.scale.x = -1.0 if aim.x < 0.0 else 1.0
	_sprite.modulate.a = 0.55 if (dash_t > 0.0 or (invuln > 0.0 and int(invuln * 14.0) % 2 == 0)) else 1.0
	# arma
	_gun.rotation = aim.angle()
	_gun.scale.y = -1.0 if aim.x < 0.0 else 1.0
	_gun.position = Vector2(0, -6) + aim * 3.0
	_light.rotation = aim.angle()
	var night_boost: float = main.darkness
	_light.energy = lerpf(0.25, 1.3, night_boost)
	# recarga y disparo
	if reloading:
		reload_t -= delta
		if reload_t <= 0.0:
			reloading = false
			ammo[cur] = mag_size()
			Sfx.play("reload", -6.0, global_position, 1.3)
	var can_act: bool = main.phase in [Main.Phase.BUILD, Main.Phase.WAVE, Main.Phase.COUNTDOWN] and not main.build_mode
	if can_act:
		if Input.is_action_just_pressed("reload"):
			start_reload()
		if Input.is_action_pressed("fire"):
			_try_fire()
		for i in 3:
			if Input.is_action_just_pressed("slot_%d" % (i + 1)):
				select_weapon(i)
		if Input.is_action_just_pressed("next_item"):
			_cycle_weapon(1)
		if Input.is_action_just_pressed("prev_item"):
			_cycle_weapon(-1)
	repairing = can_act and Input.is_action_pressed("repair")


func _update_aim() -> void:
	if forced_aim != Vector2.ZERO:
		aim = forced_aim
		return
	var stick := Vector2(Input.get_axis("aim_left", "aim_right"), Input.get_axis("aim_up", "aim_down"))
	if stick.length() > 0.35:
		aim = stick.normalized()
		using_pad = true
	else:
		var mouse_delta := Input.get_last_mouse_velocity()
		if mouse_delta.length() > 1.0:
			using_pad = false
		if not using_pad:
			var d := get_global_mouse_position() - (global_position + Vector2(0, -6))
			if d.length() > 2.0:
				aim = d.normalized()


func select_weapon(i: int) -> void:
	if i == cur or not weapons_owned[i]:
		return
	cur = i
	reloading = false
	_set_weapon_sprite()
	Sfx.play("select", -8.0)


func _cycle_weapon(dir: int) -> void:
	for step in range(1, 4):
		var i := (cur + dir * step + 30) % 3
		if weapons_owned[i]:
			select_weapon(i)
			return


func _set_weapon_sprite() -> void:
	var keys := ["gun_pistol", "gun_shotgun", "gun_smg"]
	_gun.texture = Art.get_tex(keys[cur])
	_gun.offset = Vector2(float(_gun.texture.get_width()) * 0.5 - 1.0, 0)


func start_reload() -> void:
	if reloading or ammo[cur] >= mag_size():
		return
	reloading = true
	reload_t = float(weapon()["reload"]) * float(main.st["reload_mult"])
	Sfx.play("reload", -4.0, global_position)


func _try_fire() -> void:
	if fire_cd > 0.0 or reloading or dash_t > 0.0:
		return
	if ammo[cur] <= 0:
		start_reload()
		Sfx.play("empty", -4.0)
		fire_cd = 0.25
		return
	var w := weapon()
	fire_cd = 1.0 / (float(w["rate"]) * float(main.st["rate_mult"]))
	ammo[cur] -= 1
	# el disparo se simula en el plano del suelo; solo los efectos se elevan a la altura del arma
	var reach_start := global_position + aim * (float(_gun.texture.get_width()) + 1.0)
	var muzzle := reach_start + Vector2(0, -6)
	var crit_chance: float = main.st["crit"]
	for i in int(w["pellets"]):
		var ang := aim.angle() + deg_to_rad(randf_range(-1.0, 1.0) * float(w["spread"]))
		var dir := Vector2.from_angle(ang)
		var dmg := float(w["dmg"]) * float(main.st["dmg_mult"])
		var crit := randf() < crit_chance
		if crit:
			dmg *= 2.0
		main.hitscan(reach_start, dir, float(w["range"]), dmg, crit, w["tracer"], self, 6.0)
	Sfx.play(String(w["sfx"]), -2.0, global_position)
	Fx.play(String(w["muzzle"]), muzzle, {"rot": aim.angle(), "max_frames": 7, "fade": true})
	main.flash_light(muzzle, Color(1.0, 0.8, 0.45), 1.3, 0.7, 0.06)
	main.shake(float(w["shake"]))
	velocity -= aim * float(w["shake"]) * 8.0
	if ammo[cur] <= 0:
		start_reload()


func take_damage(amount: float, from: Vector2 = Vector2.ZERO) -> void:
	if not alive or invuln > 0.0:
		return
	hp -= amount
	invuln = 0.45
	_flash_t = 0.1
	Sfx.play("hurt", -2.0)
	main.shake(2.5)
	main.hitstop(0.04)
	Fx.play("hit_blood", global_position + Vector2(0, -6), {"flip": from.x > global_position.x})
	if from != Vector2.ZERO:
		velocity += (global_position - from).normalized() * 90.0
	if hp <= 0.0:
		alive = false
		visible = false
		Fx.play("poof", global_position, {})
		set_physics_process(false)
		died.emit()


func heal(amount: float) -> void:
	hp = minf(max_hp, hp + amount)
