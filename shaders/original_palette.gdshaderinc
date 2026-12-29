// What the Original graphics' shaders share (`OriginalArt`): pictures are kept as the original's palette entries, one
// byte a texel, and coloured here. The palette's row 0 is the original's; the rows after it have the team's greens
// repainted in the colours the players picked.
uniform sampler2D palette : source_color, filter_nearest, repeat_disable;

vec4 palette_color(float entry, int row) {
	return texelFetch(palette, ivec2(int(entry * 255.0 + 0.5), row), 0);
}
