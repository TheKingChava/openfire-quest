// The ground (`TerrainView`): vertex colours are the original's tile colours (sRGB), toned down by `gain` so that under
// our sun they come out as the original shows them, with a fine grain like its pixel-grained tiles: one grain per
// original texel, 8 to a world unit (`grain` is 64 texels across, repeated every 8 units).
shader_type spatial;
render_mode cull_back, specular_disabled;
#include "res://shaders/exploration.gdshaderinc"

uniform float gain = 0.8;
uniform float speckle = 0.22;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;

global uniform mat4 tabletop_inverse;

varying vec3 world_pos;

void vertex() {
	world_pos = (tabletop_inverse * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void fragment() {
	if (unexplored(world_pos)) {
		discard;
	}
	float n = texture(grain, world_pos.xz * 0.125).r;
	vec3 c = COLOR.rgb * gain * (1.0 + (n - 0.5) * speckle);
	ALBEDO = to_linear(clamp(c, 0.0, 1.0));
	ROUGHNESS = 0.92;
}
