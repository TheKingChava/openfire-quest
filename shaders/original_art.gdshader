// The original's pictures on its low-poly shapes (`OriginalArt`), as it draws them: no light, no shading, one flat
// texel to a square. UV is in atlas texels. UV2.x is how far towards the camera (world units) a face counts as being,
// which settles what lies flat on the ground or on another face the way the original's drawing order does; UV2.y is
// the palette row. `clip_rect` cuts away what is outside a world x/z rectangle: the bunker's shaft.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

#include "res://shaders/original_palette.gdshaderinc"

uniform sampler2D atlas : filter_nearest, repeat_disable;
uniform vec4 clip_rect = vec4(-1000000.0, -1000000.0, 1000000.0, 1000000.0);

varying vec3 world_pos;
varying flat int row;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	row = int(UV2.y + 0.5);
	vec3 view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(view - normalize(view) * UV2.x, 1.0);  // along the ray: the same spot on screen
}

void fragment() {
	if (world_pos.x < clip_rect.x || world_pos.x > clip_rect.z || world_pos.z < clip_rect.y || world_pos.z > clip_rect.w) {
		discard;
	}
	vec4 c = palette_color(texelFetch(atlas, ivec2(floor(UV)), 0).r, row);
	if (c.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb;
}
