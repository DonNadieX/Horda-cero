class_name Structure
extends StaticBody2D
## Todo lo construible: barricada, torreta de ametralladora, torreta de llamas, mina y el
## generador del refugio (el nucleo: si cae, se acaba la partida).

const DEFS := {
	"barricade": {"hp": 130.0, "size": Vector2(16, 6)},
	"turret_mg": {"hp": 90.0, "size": Vector2(14, 7), "range": 96.0, "rate": 5.0, "dmg": 7.0},
	"turret_flame": {"hp": 100.0, "size": Vector2(14, 7), "range": 54.0, "dps": 16.0},
	"mine": {"hp": 1.0, "size": Vector2.ZERO},
	"core": {"hp": 600.0, "size": Vector2(34, 14)},
}

var main: Main
var kind: String = "barricade"
var hp: float = 100.0
var max_hp: float = 100.0
var cost: int = 0
var target: Zombie = null

var _fire_cd: float = 0.0
var _scan_t: float = 0.0
var _flame_t: float = 0.0
var _arm_t: float = 1.0
var _blink: float = 0.0
var _flash_t: float = 0.0
var _barrel: Sprite2D
var _sprite: Sprite2D
var _mat: ShaderMaterial
var _light: PointLight2D
var _shown_hp_t: float = 0.0
var _dead: bool = false


func setup(k: String, m: Main) -> void:
	kind = k
	main = m
	var d: Dictionary = DEFS[k]
	max_hp = float(d["hp"])
	if k == "barricade":
		max_hp *= float(main.st["bhp_mult"])
	elif k == "core":
		max_hp = float(main.st["core_hp"])
	hp = max_hp
	for b in Game.BUILDABLES:
		if b["id"] == k:
			cost = int(b["cost"])


func _ready() -> void:
	add_to_group("structures")
	var d: Dictionary = DEFS[kind]
	var size: Vector2 = d["size"]
	if size != Vector2.ZERO:
		collision_layer = Game.L_STRUCT
		collision_mask = 0
		var cs := CollisionShape2D.new()
		var rs := RectangleShape2D.new()
		rs.size = size
		cs.shape = rs
		cs.position = Vector2(0, -size.y * 0.5)
		add_child(cs)
	else:
		collision_layer = 0
		collision_mask = 0
	var tex_key := kind
	if kind == "mine":
		tex_key = "mine_0"
	var shadow := Sprite2D.new()
	shadow.texture = Art.get_tex("shadow_l" if kind == "core" else "shadow_m")
	shadow.position = Vector2(0, -1)
	shadow.z_index = -1
	shadow.scale = Vector2(2.2, 1.6) if kind == "core" else Vector2.ONE
	add_child(shadow)
	_sprite = Sprite2D.new()
	_sprite.texture = Art.get_tex(tex_key)
	_sprite.offset = Vector2(0, -float(_sprite.texture.get_height()) * 0.5 + 1.0)
	_mat = ShaderMaterial.new()
	_mat.shader = Hit.shader()
	_sprite.material = _mat
	add_child(_sprite)
	if kind == "turret_mg" or kind == "turret_flame":
		_barrel = Sprite2D.new()
		_barrel.texture = Art.get_tex("barrel_mg" if kind == "turret_mg" else "barrel_flame")
		_barrel.offset = Vector2(4, 0)
		_barrel.position = Vector2(0, -9)
		add_child(_barrel)
	if kind == "core" or kind.begins_with("turret"):
		_light = PointLight2D.new()
		_light.texture = Art.radial_light(128)
		_light.texture_scale = 1.4 if kind == "core" else 0.6
		_light.energy = 0.9 if kind == "core" else 0.5
		_light.color = Color(0.5, 1.0, 0.7) if kind == "core" else Color(1.0, 0.85, 0.6)
		_light.position = Vector2(0, -8)
		add_child(_light)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	_flash_t = maxf(0.0, _flash_t - delta)
	_mat.set_shader_parameter("flash", 1.0 if _flash_t > 0.0 else 0.0)
	if _shown_hp_t > 0.0:
		_shown_hp_t = maxf(0.0, _shown_hp_t - delta)
		if _shown_hp_t == 0.0:
			queue_redraw()
	# tinte de dano: cuanto menos vida, mas oscuro y rojizo
	var ratio := hp / max_hp
	var dmg_tint := lerpf(0.55, 1.0, clampf(ratio * 1.4, 0.0, 1.0))
	_mat.set_shader_parameter("tint", Color(1.0, dmg_tint, dmg_tint) if kind != "mine" else Color.WHITE)
	match kind:
		"turret_mg":
			_think_turret(delta)
		"turret_flame":
			_think_flame(delta)
		"mine":
			_think_mine(delta)
		"core":
			if _light != null:
				_light.energy = 0.8 + 0.12 * sin(Time.get_ticks_msec() * 0.011) + (0.2 if main.phase == Main.Phase.WAVE else 0.0)


func _find_target(max_range: float) -> void:
	_scan_t -= get_physics_process_delta_time()
	if _scan_t > 0.0 and is_instance_valid(target) and not target.dead:
		if global_position.distance_to(target.global_position) <= max_range * 1.05:
			return
	_scan_t = 0.15
	target = null
	var best := max_range
	for o: Node in get_tree().get_nodes_in_group("zombies"):
		var z := o as Zombie
		if z.dead:
			continue
		var d := global_position.distance_to(z.global_position)
		if d < best:
			best = d
			target = z


func _muzzle() -> Vector2:
	return global_position + Vector2(0, -9)


func _think_turret(delta: float) -> void:
	var d: Dictionary = DEFS[kind]
	_fire_cd = maxf(0.0, _fire_cd - delta)
	_find_target(float(d["range"]))
	if target == null:
		return
	var dir := (target.global_position - global_position).normalized()
	_barrel.rotation = dir.angle()
	_barrel.scale.y = -1.0 if dir.x < 0.0 else 1.0
	if _fire_cd <= 0.0:
		_fire_cd = 1.0 / float(d["rate"])
		var spread := deg_to_rad(randf_range(-3.0, 3.0))
		var dmg := float(d["dmg"]) * float(main.st["tdmg_mult"])
		var ground_tip := global_position + dir * 10.0
		main.hitscan(ground_tip, dir.rotated(spread), float(d["range"]), dmg, false, Color(0.7, 1.0, 1.0), self, 9.0)
		var tip := ground_tip + Vector2(0, -9)
		Sfx.play("turret", -8.0, global_position)
		Fx.play("muzzle_smg", tip, {"rot": dir.angle(), "max_frames": 5, "scale": 0.8, "fade": true})
		main.flash_light(tip, Color(0.7, 1.0, 1.0), 0.7, 0.4, 0.05)


func _think_flame(delta: float) -> void:
	var d: Dictionary = DEFS[kind]
	_fire_cd = maxf(0.0, _fire_cd - delta)
	_flame_t = maxf(0.0, _flame_t - delta)
	_find_target(float(d["range"]))
	if target == null:
		return
	var dir := (target.global_position - global_position).normalized()
	_barrel.rotation = dir.angle()
	_barrel.scale.y = -1.0 if dir.x < 0.0 else 1.0
	var tip := _muzzle() + dir * 9.0
	if _flame_t <= 0.0:
		_flame_t = 0.85
		Fx.play("flame", tip, {"rot": dir.angle(), "max_frames": 30, "fade": true})
		Sfx.play("flame", -9.0, global_position)
		main.flash_light(tip + dir * 20.0, Color(1.0, 0.55, 0.2), 1.0, 0.9, 0.7)
	if _fire_cd <= 0.0:
		_fire_cd = 0.1
		var tick := float(d["dps"]) * 0.1 * float(main.st["tdmg_mult"])
		for o: Node in get_tree().get_nodes_in_group("zombies"):
			var z := o as Zombie
			if z.dead:
				continue
			var to := z.global_position - (global_position + dir * 9.0)
			if to.length() < float(d["range"]) and absf(wrapf(to.angle() - dir.angle(), -PI, PI)) < 0.45:
				z.hurt(tick, Vector2.ZERO, false, false)
				if not z.dead:
					z.ignite(2.5)


func _think_mine(delta: float) -> void:
	_arm_t = maxf(0.0, _arm_t - delta)
	_blink += delta
	_sprite.texture = Art.get_tex("mine_1" if (_arm_t <= 0.0 and int(_blink * 3.0) % 2 == 0) else "mine_0")
	if _arm_t > 0.0:
		return
	for o: Node in get_tree().get_nodes_in_group("zombies"):
		var z := o as Zombie
		if not z.dead and z.global_position.distance_to(global_position) < 10.0:
			_dead = true
			main.explode(global_position, 40.0, 110.0, 0.0, 0.0, "explosion", "mine")
			queue_free()
			return


func take_damage(amount: float, from: Vector2 = Vector2.ZERO) -> void:
	if _dead or kind == "mine":
		return
	hp -= amount
	_flash_t = 0.06
	_shown_hp_t = 3.0
	queue_redraw()
	Sfx.play("thump", -8.0, global_position)
	if randf() < 0.5:
		Fx.play("hit_spark", global_position + Vector2(0, -6), {"flip": from.x < global_position.x, "scale": 0.6, "max_frames": 8})
	if kind == "core":
		main.shake(1.2)
	if hp <= 0.0:
		_dead = true
		if kind == "core":
			main.core_destroyed()
		else:
			Fx.play("poof", global_position + Vector2(0, -4), {"max_frames": 20, "fade": true})
			Sfx.play("explode", -12.0, global_position, 1.5)
			queue_free()


func repair(amount: float) -> void:
	hp = minf(max_hp, hp + amount)
	_shown_hp_t = 1.5
	queue_redraw()


func refund() -> int:
	return int(float(cost) * lerpf(0.3, 0.6, hp / max_hp))


func _draw() -> void:
	if _dead or kind == "mine":
		return
	if hp >= max_hp and _shown_hp_t <= 0.0:
		return
	var w := 24.0 if kind == "core" else 12.0
	var y := -float(_sprite.texture.get_height()) - 3.0
	draw_rect(Rect2(-w * 0.5 - 1, y - 1, w + 2, 4), Color(0, 0, 0, 0.8))
	var ratio := clampf(hp / max_hp, 0.0, 1.0)
	var col := Color(0.35, 0.9, 0.4) if ratio > 0.5 else (Color(0.95, 0.75, 0.25) if ratio > 0.25 else Color(0.95, 0.3, 0.25))
	draw_rect(Rect2(-w * 0.5, y, w * ratio, 2), col)
