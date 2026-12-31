// The original's ground (`OriginalGround`): each map cell shows the 32 × 32 picture of its ground class, deep water
// past the edge of the map. Unlit: the shadows on it are the original's own pictures. A clear texel is a hole: the
// bunker's pit while its hatch is open.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

#include "res://shaders/original_palette.gdshaderinc"
#include "res://shaders/exploration.gdshaderinc"

uniform sampler2DArray pictures : filter_nearest, repeat_disable;
uniform sampler2D cells : filter_nearest, repeat_disable;  // a ground class (0–255) per map cell
uniform sampler2D averages : source_color, filter_nearest, repeat_disable;  // a class's mean colour
uniform float map_half = 256.0;
uniform float tile = 4.0;
uniform int outside = 2;
// The tabletop's cut (world x, z: min, max) and its one still colour for deep water; unset on a screen.
uniform vec4 area = vec4(-1000000.0, -1000000.0, 1000000.0, 1000000.0);
uniform bool solid_sea = false;
global uniform mat4 tabletop_inverse;  // as in original_art.gdshader

varying vec3 world_pos;

void vertex() {
	world_pos = (tabletop_inverse * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (unexplored(world_pos)) {
		discard;
	}
	if (world_pos.x < area.x || world_pos.z < area.y || world_pos.x > area.z || world_pos.z > area.w) {
		discard;
	}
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
	if (solid_sea && kind == outside) {
		ALBEDO = texelFetch(averages, ivec2(kind, 0), 0).rgb;
	}
}
