// The flash of an explosion on what is round it (`OriginalFx`): as in `original_light.gdshader` the picture isn't
// colours but how much to change what is under it, here by adding 3 of 255 to every channel for each step
// (`dword_48264C`, blend mode 5).
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, depth_test_disabled, blend_add;

uniform sampler2D atlas : filter_nearest, repeat_disable;

void fragment() {
	float v = floor(texelFetch(atlas, ivec2(floor(UV)), 0).r * 255.0 + 0.5);
	ALBEDO = vec3(1.0);
	ALPHA = 3.0 * (v + 1.0) / 255.0;
}
