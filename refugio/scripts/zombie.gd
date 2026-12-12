class_name Zombie
extends CharacterBody2D
## Infectados. Avanzan hacia el generador del refugio, atacan lo que les bloquee el paso
## (barricadas, torretas) y persiguen al jugador si se acerca demasiado.

const STATS := {
	"walker": {"hp": 28.0, "speed": 21.0, "dmg": 9.0, "struct_mult": 1.0, "scrap": 3, "radius": 4.0, "cd": 0.9},
	"runner": {"hp": 16.0, "speed": 43.0, "dmg": 6.0, "struct_mult": 0.7, "scrap": 4, "radius": 3.5, "cd": 0.6},
	"bloater": {"hp": 58.0, "speed": 15.0, "dmg": 7.0, "struct_mult": 1.0, "scrap": 8, "radius": 6.0, "cd": 1.1},
	"brute": {"hp": 250.0, "speed": 17.0, "dmg": 26.0, "struct_mult": 2.2, "scrap": 25, "radius": 7.0, "cd": 1.3},
}

var main: Main
var kind: String = "walker"
var hp: float = 20.0
var max_hp: float = 20.0
var speed: float = 20.0
var dmg: float = 8.0
var struct_mult: float = 1.0
var attack_cd: float = 0.0
var attack_interval: float = 1.0
var knock: Vector2 = Vector2.ZERO
var burn_t: float = 0.0
var scrap_value: int = 3
var dead: bool = false

var _frames: Array[Texture2D]
var _sprite: Sprite2D
var _mat: ShaderMaterial
var _anim_t: float = 0.0
var _flash_t: float = 0.0
var _stuck_t: float = 0.0
var _side: float = 0.0
var _side_t: float = 0.0
var _burn_tick: float = 0.0
var _growl_t: float = 0.0


func setup(k: String, wave: int) -> void:
	kind = k
	var s: Dictionary = STATS[k]
	max_hp = float(s["hp"]) * (1.0 + 0.1 * float(wave - 1))
	hp = max_hp
	speed = float(s["speed"]) * (1.0 + 0.015 * float(wave)) * randf_range(0.9, 1.1)
	dmg = float(s["dmg"]) * (1.0 + 0.04 * float(wave))
	struct_mult = float(s["struct_mult"])
	attack_interval = float(s["cd"])
	scrap_value = int(s["scrap"])


func _ready() -> void:
	add_to_group("zombies")
	collision_layer = Game.L_ZOMBIE
	collision_mask = Game.L_SOLID | Game.L_STRUCT | Game.L_BARREL
	var cs := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = float(STATS[kind]["radius"])
	cs.shape = shape
	add_child(cs)
	_frames = Art.person_frames(kind)
	var sh := Sprite2D.new()
	sh.texture = Art.get_tex("shadow_l" if kind == "brute" else "shadow_m")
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
	_anim_t = randf() * 4.0
	_growl_t = randf_range(2.0, 8.0)


func _physics_process(delta: float) -> void:
	if dead:
		return
	attack_cd = maxf(0.0, attack_cd - delta)
	_flash_t = maxf(0.0, _flash_t - delta)
	_mat.set_shader_parameter("flash", 1.0 if _flash_t > 0.0 else 0.0)
	_mat.set_shader_parameter("tint", Color(1.0, 0.65, 0.4) if burn_t > 0.0 else Color.WHITE)
	if burn_t > 0.0:
		burn_t -= delta
		_burn_tick -= delta
		if _burn_tick <= 0.0:
			_burn_tick = 0.35
			hurt(4.0, Vector2.ZERO, false, false)
			if dead:
				return
	_growl_t -= delta
	if _growl_t <= 0.0:
		_growl_t = randf_range(4.0, 10.0)
		Sfx.play("roar" if kind == "brute" else "growl", -10.0, global_position)

	# objetivo: el jugador si esta cerca, si no el generador
	var target_pos := Game.CORE_POS
	var p := main.player
	var chase := false
	if p.alive and global_position.distance_to(p.global_position) < 58.0:
		target_pos = p.global_position
		chase = true
	var dir := (target_pos - global_position)
	dir = dir.normalized()
	# separacion blanda entre zombis para que no se apelotonen
	var push := Vector2.ZERO
	for o: Node in get_tree().get_nodes_in_group("zombies"):
		var z := o as Zombie
		if z == self or z.dead:
			continue
		var d := global_position - z.global_position
		var l := d.length_squared()
		if l < 64.0 and l > 0.01:
			push += d / sqrt(l) * (1.0 - sqrt(l) / 8.0)
	dir = (dir + push * 0.8).normalized()
	if _side_t > 0.0:
		_side_t -= delta
		dir = dir.rotated(_side * 1.3).normalized()
	var spd := speed * (0.5 if attack_cd > attack_interval * 0.6 else 1.0)
	velocity = dir * spd + knock
	knock = knock.move_toward(Vector2.ZERO, 260.0 * delta)
	move_and_slide()
	_attack_contacts(chase)

	# si lo frena un obstaculo que no es atacable, rodearlo
	if get_real_velocity().length() < spd * 0.25 and knock.length() < 5.0:
		_stuck_t += delta
		if _stuck_t > 0.5 and _side_t <= 0.0:
			_side = 1.0 if randf() < 0.5 else -1.0
			_side_t = 0.8
	else:
		_stuck_t = 0.0

	_anim_t += delta * (7.0 + spd * 0.12)
	var f := int(_anim_t) % 2
	_sprite.texture = _frames[1 + f]
	_sprite.scale.x = -1.0 if velocity.x < -1.0 else (1.0 if velocity.x > 1.0 else _sprite.scale.x)
	_sprite.position.y = -absf(sin(_anim_t * PI)) * 0.7


func _attack_contacts(chase: bool) -> void:
	if attack_cd > 0.0:
		return
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var c := col.get_collider()
		if c is Structure:
			var st := c as Structure
			attack_cd = attack_interval
			st.take_damage(dmg * struct_mult, global_position)
			_lunge(st.global_position)
			return
	if chase:
		var p := main.player
		if p.alive and global_position.distance_to(p.global_position) < 9.0 + float(STATS[kind]["radius"]):
			attack_cd = attack_interval
			p.take_damage(dmg, global_position)
			_lunge(p.global_position)
			if kind == "brute":
				p.velocity += (p.global_position - global_position).normalized() * 160.0


func _lunge(at: Vector2) -> void:
	knock = (global_position - at).normalized() * -8.0 * 1.0
	Sfx.play("thump", -10.0, global_position)


func hurt(amount: float, dir: Vector2, crit: bool, show_fx: bool = true) -> void:
	if dead:
		return
	hp -= amount
	_flash_t = 0.07
	if dir != Vector2.ZERO:
		var resist := 0.3 if kind == "brute" else 1.0
		knock += dir.normalized() * minf(amount * 2.2, 70.0) * resist
	if show_fx:
		main.popup(global_position + Vector2(randf_range(-4, 4), -14), str(int(amount)), Color(1.0, 0.9, 0.4) if crit else Color(1, 1, 1))
	if hp <= 0.0:
		dead = true
		main.zombie_died(self, crit)
		queue_free()


func ignite(seconds: float) -> void:
	burn_t = maxf(burn_t, seconds)
