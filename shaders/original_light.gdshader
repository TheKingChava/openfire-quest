// The light on the bunker's hatch while its player can go down (`OriginalArt.pad_light`): the original's picture isn't
// colours but how far to change what is under it, from 0 at the rim to 24 in the middle. The low half darkens (a soft
// ring), the high half brightens, and it pulses as the original cycles those palette entries (`sub_419E70`: 9830 /
// 65536 of a step a tick, seven steps round).
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

#include "res://shaders/original_palette.gdshaderinc"
#include "res://shaders/exploration.gdshaderinc"

uniform sampler2D atlas : filter_nearest, repeat_disable;

global uniform mat4 tabletop_inverse;  // as in original_art.gdshader
varying vec3 world_pos;

void vertex() {
	world_pos = (tabletop_inverse * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(view - normalize(view) * UV2.x / length(tabletop_inverse[0].xyz), 1.0);
}

void fragment() {
	if (outside_tabletop(world_pos) || unexplored(world_pos)) {
		discard;
	}
	float v = floor(texelFetch(atlas, ivec2(floor(UV)), 0).r * 255.0 + 0.5);
	float pulse = 0.85 + 0.15 * cos(TIME * 60.0 * 9830.0 / 65536.0 / 7.0 * TAU);
	bool bright = v > 12.0;
	ALBEDO = vec3(bright ? 1.0 : 0.0);
	ALPHA = pulse * (bright ? 0.7 * (v - 12.0) / 12.0 : 0.35 * sin(PI * v / 12.0));
}
