// The original's pictures on its low-poly shapes (`OriginalArt`), as it draws them: no light, no shading, one flat
// texel to a square. UV is in atlas texels. UV2.x is how far towards the camera (world units) a face counts as being,
// which settles what lies flat on the ground or on another face the way the original's drawing order does; UV2.y is
// the palette row. `clip_rect` cuts away what is outside a world x/z rectangle: the bunker's shaft.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

#include "res://shaders/original_palette.gdshaderinc"
#include "res://shaders/exploration.gdshaderinc"

uniform sampler2D atlas : filter_nearest, repeat_disable;
uniform vec4 clip_rect = vec4(-1000000.0, -1000000.0, 1000000.0, 1000000.0);
instance uniform bool face_viewer = false;
global uniform bool quest_sprite_facing;

varying vec3 world_pos;
varying flat int row;
// World to game space: identity, except for the tabletop, which is moved and scaled into the room.
global uniform mat4 tabletop_inverse;

void vertex() {
	if (face_viewer && quest_sprite_facing) {
		vec3 camera_local = (inverse(MODEL_MATRIX) * MAIN_CAM_INV_VIEW_MATRIX[3]).xyz;
		float yaw = atan(camera_local.x, camera_local.z);
		float c = cos(yaw);
		float s = sin(yaw);
		VERTEX = mat3(vec3(c, 0.0, -s), vec3(0.0, 1.0, 0.0), vec3(s, 0.0, c)) * VERTEX;
	}
	world_pos = (tabletop_inverse * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	row = int(UV2.y + 0.5);
	vec3 view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float lift = UV2.x / length(tabletop_inverse[0].xyz);  // game units, as the tabletop shrinks them
	POSITION = PROJECTION_MATRIX * vec4(view - normalize(view) * lift, 1.0);  // along the ray: the same spot on screen
}

void fragment() {
	if (outside_tabletop(world_pos) || unexplored(world_pos)) {
		discard;
	}
	if (world_pos.x < clip_rect.x || world_pos.x > clip_rect.z || world_pos.z < clip_rect.y || world_pos.z > clip_rect.w) {
		discard;
	}
	vec4 c = palette_color(texelFetch(atlas, ivec2(floor(UV)), 0).r, row);
	if (c.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb;
}
