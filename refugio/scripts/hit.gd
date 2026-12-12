class_name Hit
extends RefCounted
## Shader compartido para el destello blanco al recibir dano.

static var _shader: Shader


static func shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type canvas_item;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0);
void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	c.rgb *= tint.rgb;
	c.rgb = mix(c.rgb, vec3(1.0), flash);
	COLOR = c;
}
"""
	return _shader
