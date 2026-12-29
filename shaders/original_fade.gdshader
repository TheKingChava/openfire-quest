// The original's pictures as they fade away (`OriginalFx`): `original_art.gdshader`'s, let through by the colour's alpha.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

#include "res://shaders/original_palette.gdshaderinc"

uniform sampler2D atlas : filter_nearest, repeat_disable;

varying flat int row;

void vertex() {
	row = int(UV2.y + 0.5);
	vec3 view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(view - normalize(view) * UV2.x, 1.0);
}

void fragment() {
	vec4 c = palette_color(texelFetch(atlas, ivec2(floor(UV)), 0).r, row);
	ALBEDO = c.rgb;
	ALPHA = COLOR.a * step(0.5, c.a);
}
