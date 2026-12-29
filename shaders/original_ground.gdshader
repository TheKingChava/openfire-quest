// The original's ground (`OriginalGround`): each map cell shows the 32 × 32 picture of its ground class, deep water
// past the edge of the map. Unlit, but what still has a real shadow (Open Fire's own soldiers, drones and rounds)
// throws it here. A clear texel is a hole: the bunker's pit while its hatch is open.
shader_type spatial;
render_mode cull_back, specular_disabled, ambient_light_disabled;

#include "res://shaders/original_palette.gdshaderinc"

uniform sampler2DArray pictures : filter_nearest, repeat_disable;
uniform sampler2D cells : filter_nearest, repeat_disable;  // a ground class (0–255) per map cell
uniform sampler2D averages : source_color, filter_nearest, repeat_disable;  // a class's mean colour
uniform float map_half = 256.0;
uniform float tile = 4.0;
uniform int outside = 2;
uniform float shade = 0.65;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 at = (world_pos.xz + map_half) / tile;
	ivec2 cell = ivec2(floor(at));
	ivec2 size = textureSize(cells, 0);
	int kind = outside;
	if (cell.x >= 0 && cell.y >= 0 && cell.x < size.x && cell.y < size.y) {
		kind = int(texelFetch(cells, cell, 0).r * 255.0 + 0.5);
	}
	vec4 c = palette_color(texelFetch(pictures, ivec3(ivec2(fract(at) * 32.0), kind), 0).r, 0);
	if (c.a < 0.5) {
		discard;
	}
	// Far off, where a screen pixel covers several texels, the picture's mean colour: single texels would flicker.
	vec2 texels = fwidth(at) * 32.0;
	ALBEDO = mix(c.rgb, texelFetch(averages, ivec2(kind, 0), 0).rgb, smoothstep(1.5, 4.0, max(texels.x, texels.y)));
	ROUGHNESS = 1.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += vec3(mix(shade, 1.0, ATTENUATION));
	}
}
