// The original's shadow pictures (`OriginalArt`): where one has a texel, what is under it goes darker. UV and UV2 as in
// `original_art.gdshader`.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

#include "res://shaders/original_palette.gdshaderinc"

uniform sampler2D atlas : filter_nearest, repeat_disable;
uniform float strength = 0.35;

void vertex() {
	vec3 view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(view - normalize(view) * UV2.x, 1.0);
}

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = strength * step(0.5, palette_color(texelFetch(atlas, ivec2(floor(UV)), 0).r, 0).a);
}
