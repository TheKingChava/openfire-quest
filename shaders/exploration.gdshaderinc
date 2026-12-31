global uniform bool exploration_enabled;
global uniform sampler2D exploration_mask : filter_linear, repeat_disable;
global uniform bool tabletop_active;
global uniform vec4 tabletop_bounds;

bool outside_tabletop(vec3 game_position) {
	return tabletop_active && (game_position.x < tabletop_bounds.x || game_position.z < tabletop_bounds.y
		|| game_position.x > tabletop_bounds.z || game_position.z > tabletop_bounds.w);
}

bool unexplored(vec3 game_position) {
	return exploration_enabled && texture(exploration_mask, game_position.xz / 512.0 + vec2(0.5)).a > 0.97;
}
