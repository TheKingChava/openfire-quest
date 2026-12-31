shader_type spatial;
render_mode specular_disabled;

#include "res://shaders/exploration.gdshaderinc"

global uniform mat4 tabletop_inverse;
varying vec3 game_position;

void vertex() {
	game_position = (tabletop_inverse * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (unexplored(game_position)) {
		discard;
	}
	ALBEDO = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), COLOR.rgb));
	ROUGHNESS = 0.92;
}
