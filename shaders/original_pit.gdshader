// The inside of an Original bunker shaft, visible only where the ground is explored.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

#include "res://shaders/exploration.gdshaderinc"

global uniform mat4 tabletop_inverse;
varying vec3 game_position;

void vertex() {
	game_position = (tabletop_inverse * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (outside_tabletop(game_position) || unexplored(game_position)) {
		discard;
	}
	ALBEDO = vec3(0.0);
}
