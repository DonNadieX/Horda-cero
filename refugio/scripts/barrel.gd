class_name Barrel
extends StaticBody2D
## Barril explosivo: un disparo o una explosion cercana lo detona (reaccion en cadena).

var main: Main
var hp: float = 18.0
var _dead: bool = false
var _mat: ShaderMaterial
var _flash_t: float = 0.0


func _ready() -> void:
	collision_layer = Game.L_BARREL
	collision_mask = 0
	var cs := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = Vector2(8, 6)
	cs.shape = rs
	cs.position = Vector2(0, -3)
	add_child(cs)
	var sh := Sprite2D.new()
	sh.texture = Art.get_tex("shadow_s")
	sh.position = Vector2(0, -1)
	sh.z_index = -1
	add_child(sh)
	var sp := Sprite2D.new()
	sp.texture = Art.get_tex("barrel")
	sp.offset = Vector2(0, -float(sp.texture.get_height()) * 0.5 + 1.0)
	_mat = ShaderMaterial.new()
	_mat.shader = Hit.shader()
	sp.material = _mat
	add_child(sp)


func _process(delta: float) -> void:
	if _flash_t > 0.0:
		_flash_t -= delta
		_mat.set_shader_parameter("flash", 1.0 if _flash_t > 0.0 else 0.0)


func hurt(amount: float, _dir: Vector2, _crit: bool, _show_fx: bool = true) -> void:
	if _dead:
		return
	hp -= amount
	_flash_t = 0.06
	if hp <= 0.0:
		detonate()


func detonate() -> void:
	if _dead:
		return
	_dead = true
	main.explode(global_position, 46.0, 150.0, 40.0, 25.0, "barrel", "barrel")
	queue_free()


func take_damage(amount: float, _from: Vector2 = Vector2.ZERO) -> void:
	hurt(amount, Vector2.ZERO, false)
