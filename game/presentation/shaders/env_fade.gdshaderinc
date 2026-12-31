// Low free-standing cover between the lens and the player gives way (ArenaView._fade_covers), and so does a side of the court that the lens has to pass
// (ArenaView._sink_sides: fade_a with a reach over everything): the dither pattern lives only as long as the change does. Only the few cover
// pieces and the materials of a side that is on its way use it: `discard` costs a tile-based GPU its early depth test, which floors and walls must keep.
uniform vec4 fade_a = vec4(0.0);      // centre x, z, reach, how far this piece has gone (0..1)
uniform vec4 fade_b = vec4(0.0);      // a second piece
uniform vec2 fade_foot = vec2(0.0);   // the floor each of the two stands on (the Cistern's columns stand on a platform)

varying mediump vec2 v_fade;          // how far this piece has gone; height over the floor it stands on

vec2 env_fade(vec3 world) {
	float a = fade_a.w * step(distance(world.xz, fade_a.xy), fade_a.z);
	float b = fade_b.w * step(distance(world.xz, fade_b.xy), fade_b.z);
	return vec2(max(a, b), world.y - (a >= b ? fade_foot.x : fade_foot.y));
}

// 4 x 4 ordered dither on screen pixels; a piece that has quite gone leaves none of it over the player. Its foot stays whole, so one still
// sees that cover stands there and where.
bool env_faded(vec2 at) {
	vec2 p = mod(floor(at), 4.0);
	vec2 q = mod(p, 2.0);
	vec2 r = floor(p * 0.5);
	float fine = 2.0 * q.x + 3.0 * q.y - 4.0 * q.x * q.y;
	float wide = 2.0 * r.x + 3.0 * r.y - 4.0 * r.x * r.y;
	return v_fade.x * smoothstep(0.25, 0.29, v_fade.y) > (4.0 * fine + wide + 0.5) / 16.0;
}
#ifdef ENV_RUIN      // cover that has been hurt (RuinField)
#include "res://presentation/shaders/ruin.gdshaderinc"
#endif
