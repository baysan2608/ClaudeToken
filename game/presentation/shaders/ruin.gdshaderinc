// Free-standing cover that has been hurt (RuinField): the parts of one mesh, each in its place. For env_surface_core and env_metal_core;
// nothing of this is in the materials of a court whose cover is whole.
//   CUSTOM0.xyz: how far a corner has moved when the cracks are open, .w: number of the part     UV2.x: 1 on a broken face, 0.8 where a corner came off, 0.25 on what breaks when the piece cracks, .y: 1 where dust settles
uniform vec4 ruin_at[64];        // the middle of part p as it was built (cracks open)
uniform vec4 ruin_place[64];     // ... and where that is now; w: 0 = as it was built .. 1 = lies in the open (what light reaches it)
uniform vec4 ruin_turn[64];      // quaternion, of any length
uniform vec4 ruin_state[64];     // x: how far its cracks are open, y: dust on it, z: 1 = the stump of it lies bare, CARRIED and more: in somebody's hands, on its way, or left where that ended (and how much of a danger it is), w: size (0: gone)
uniform vec4 ruin_mark[8];       // pale bruises where it was struck: place on the standing piece, w: radius
uniform float ruin_bruise = 0.8;
uniform float ruin_expo = 1.0;               // the exposure of the light undone (vfx_common.gdshaderinc, expo)
uniform vec3 ruin_dust : source_color = vec3(0.62, 0.56, 0.47);
uniform vec3 ruin_fresh = vec3(1.7);         // a broken face against the old skin
uniform vec2 ruin_floor = vec2(0.6, 0.20);   // sky and scattered light that a broken face shows at least, whatever was baked there: what is broken has to be seen
const float RUIN_CARRIED = 2.0;

#ifdef ENV_RUIN_SKIN
varying vec3 v_rest;             // where this spot was on the whole piece
varying mediump vec3 v_ruin;     // broken face (up to 2: deep in a crack), dust, how far the cracks are open
varying vec2 v_map;
varying mediump vec4 v_lump;     // a stone that comes: its outline, and how much of a danger it is (as stone.gdshader has it)
uniform sampler2D crack_tex : hint_default_black, repeat_disable, filter_linear_mipmap;      // over the old skin: more than half crushed and pale, less a hair crack
#endif

vec3 ruin_turned(vec4 q, vec3 v) {
	return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}

void ruin_step(inout vec3 world, inout vec3 at, inout vec3 n, inout vec3 t, inout vec3 b, inout vec4 light, vec4 part, vec2 mark, out vec4 lump, out float broken) {
	int p = int(part.w + 0.5);
	vec4 q = normalize(ruin_turn[p]);
	vec4 s = ruin_state[p];
	lump = vec4(ruin_turned(q, at + part.xyz * s.x - ruin_at[p].xyz), max(s.z - RUIN_CARRIED, 0.0));
	at = s.w > 0.3 ? lump.xyz * s.w + ruin_place[p].xyz : vec3(0.0, -50.0, 0.0);
	n = ruin_turned(q, n);
	t = ruin_turned(q, t);
	b = ruin_turned(q, b);
	world = at;
	// What was baked for the standing piece holds as long as it stands. A part that lies in the open has the whole sky over it, and so has the break.
	float out_ = max(ruin_place[p].w, min(s.z, 1.0) * mark.x);
	broken = mark.x > 0.9 ? 2.0 - out_ : mark.x > 0.1 && mark.x < 0.5 ? smoothstep(0.3, 0.5, s.x) : mark.x;
	light.r = mix(light.r, 0.66 + 0.16 * n.y, out_);
	light.g = mix(light.g, light.g * 0.5 + 0.10, out_ * (1.0 - mark.x));
}

#ifndef ENV_RUIN_SKIN
// env_metal_core knows nothing of this. The first thing its vertex() asks for is where the mesh stands, and there the parts are put in their places
// (the court stands at the origin). A macro of Godot's preprocessor also changes the text before it, so it cannot have the name of anything declared.
mat4 ruin_stands(inout vec3 at, inout vec3 n, inout vec3 t, inout vec3 b, inout vec4 light, vec4 part, vec2 mark) {
	vec3 world;
	vec4 lump;
	float broken;
	ruin_step(world, at, n, t, b, light, part, mark, lump, broken);
	return mat4(1.0);
}
#define MODEL_MATRIX ruin_stands(VERTEX, NORMAL, TANGENT, BINORMAL, COLOR, CUSTOM0, UV2)
#endif

#ifdef ENV_RUIN_SKIN
// a: the old skin, c: its texture as it is
// bare: how much of it is broken
vec3 ruin_skin(vec3 a, vec4 c, float grain, out float bare) {
	float broken = smoothstep(0.35, 0.65, v_ruin.x);
	float l = dot(a, vec3(0.30, 0.50, 0.20));
	vec3 inner = mix(a, vec3(l), 0.35) * ruin_fresh * (0.72 + 0.56 * grain) * (0.75 + 0.5 * c.a);
	a = mix(a, inner * (v_ruin.x < 0.95 ? 1.15 : 1.0), broken);
	a *= 1.0 - 0.86 * clamp(v_ruin.x - 1.0, 0.0, 1.0);
	vec3 pale = max(a * ruin_fresh * 1.15, ruin_dust * 0.62) * (0.70 + 0.6 * grain);
	float k = v_map.x < 0.0 ? 0.0 : (texture(crack_tex, v_map).r - 0.502) * 2.0 * (1.0 - broken);
	float late = 0.95 - 0.95 * v_ruin.z;
	bare = smoothstep(late, late + 0.35, k) * 0.85;
	a = mix(a, pale, bare);
	float hair = 1.0 - 0.88 * smoothstep(late, late + 0.30, -k);
	a *= hair;
	bare = max(bare, broken * (1.0 - clamp(v_ruin.x - 1.0, 0.0, 1.0))) * hair;
	for (int i = 0; i < 8; i++) {
		if (ruin_mark[i].w > 0.0) {
			float d = distance(v_rest, ruin_mark[i].xyz) / ruin_mark[i].w + (grain - 0.5) * 0.9 + (c.g - 0.4) * 0.5;
			d = (1.0 - smoothstep(0.30, 0.95, d)) * ruin_bruise * (1.0 - broken);
			a = mix(a, pale, d);
			bare = max(bare, d);
		}
	}
	a *= 1.0 - 0.62 * v_lump.w;            // the danger is a dark shape with a burning edge (stone.gdshader)
	bare *= 1.0 - v_lump.w;
	return mix(a, ruin_dust * (0.75 + 0.4 * grain), clamp(v_ruin.y * (grain * 1.3 - 0.25), 0.0, 0.55));
}

vec3 ruin_rim(vec3 n, vec3 view, mat4 to_view) {
	float nv = clamp(dot(normalize(normalize(mat3(to_view) * v_lump.xyz) + 0.35 * normalize(n)), view), 0.0, 1.0);
	float rim = smoothstep(mix(0.42, 0.52, v_lump.w), 0.16, nv);
	return mix(vec3(1.0, 0.09, 0.006), vec3(1.0, 0.20, 0.018), rim) * rim * (0.70 + 0.75 * v_lump.w * v_lump.w) * ruin_expo;
}
#endif
