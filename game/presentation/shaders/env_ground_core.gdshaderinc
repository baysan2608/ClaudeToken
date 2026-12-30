// Court paving. World-space flagstones under two baked maps per arena: light (sky, bounce, lamps, damp) and tone (wear, dust, moss,
// mottling as one colour multiplier; alpha = where rain stands first). The inlay is a signed-distance map, so its lines stay sharp
// underfoot and dissolve at range instead of breaking into dashes.
// Beyond a few metres joints, cracks and stone-to-stone tone sink into one calm tone: fighters read first, paving last.
//   ENV_TIER 2: 5 reads (colour, detail, light, tone, inlay), relief and highlight
//   ENV_TIER 1: 4 reads, no relief       ENV_TIER 0: 3 reads, no relief, no large-scale tone
//   ENV_WET   : standing water; + 1 read of the wall panorama for lamp reflections (tiers 1 and 2)
//   ENV_SLAB  : a piece of this paving torn loose (ground_slab*.gdshader): it looks as the floor did where it came from
// Where the paving was torn open (GroundBreak) the floor shows a hole with depth, marched in a small height field; nothing is spent while none is open.
#include "env_common.gdshaderinc"
#if ENV_TIER == 2
#define ENV_GLOSS
#endif
#define ENV_SOFT_WALL
#include "env_light.gdshaderinc"

uniform sampler2D color_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
#if ENV_TIER == 2
uniform sampler2D detail_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
#endif
#if ENV_TIER >= 1
uniform sampler2D tone_tex : source_color, repeat_disable, filter_linear_mipmap;
#endif
uniform sampler2D light_tex : hint_default_white, repeat_disable, filter_linear_mipmap;
uniform sampler2D inlay_tex : hint_default_black, repeat_disable, filter_linear_mipmap;  // tools/blender_env/build_inlay.py
#ifdef ENV_WET
uniform sampler2D walls_tex : hint_default_black, repeat_disable, filter_linear_mipmap;
#endif
uniform float tile_m = 4.0;
uniform float map_half = 17.0;                       // the baked maps cover +-this many metres
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 mean_color = vec3(0.40, 0.37, 0.32);    // average of color_tex (linear)
uniform vec3 cut_tint = vec3(1.0);                   // ... where it is freshly broken: the flagstones of the yard are greyer than the mean of slabs and bricks
uniform float calm : hint_range(0.0, 1.0) = 0.62;    // how far joints and stone tones fade out at range
uniform vec2 calm_span = vec2(4.0, 14.0);           // metres from the camera over which they do
uniform float lift = 1.0;                            // brightens the paving beyond arm's length (dark weather: fighters stay the darkest shapes)
uniform vec3 pale_stone = vec3(0.50, 0.46, 0.38);     // third inlay material (linear): pale stone, in the Kiln Yard brick
uniform float sign_light = 0.62;                     // how pale the element signs and the star are, against pale_stone: fighters win over them
uniform vec3 marks = vec3(0.0);                      // where the element signs lie (+-x, +-z) and how far their bronze reaches
uniform float ash = 0.12;                            // how thick what the tone map shows as pale lies on the dark inlay
uniform float star = 0.0;                            // 1: compass star in the centre disc of the inlay
uniform float baked = 1.0;                           // 0 when the arena has no baked maps
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform vec3 wet_sky = vec3(0.3);                    // sky colour that polished bronze shows, and standing water between the clouds
uniform vec3 wet_cloud = vec3(0.4);                  // the lit clouds in that water
uniform float wall_dist = 16.0;
// Moonlight that fades out towards the walls it comes over, instead of the hard line their cast shadow would draw across firelight. xy: how many
// metres the light rises per metre from the north and from the east wall; zw: heights over which the wall lets go. z = 0: a cast shadow does it.
uniform vec4 soft_wall = vec4(0.0);

// Strips scraped by a wall that was pushed over the paving (GroundBreak.score): x, z it began, its way | m long, half its width, how fresh 0..1, seed.
uniform vec4 score_at[4];
uniform vec4 score_how[4];
uniform int scores = 0;
#ifndef ENV_SLAB
global uniform mat4 push_how;                        // zw: blows that run out through the ground (env_push.gdshaderinc)
global uniform float push_clock;
#endif

varying vec3 v_world;
varying mediump vec4 v_fog;
varying mediump vec3 v_lamp;

const float SLAB = 0.060;            // m, thickness of the paving; as GroundBreak.THICK
#ifndef ENV_SLAB
#include "env_ground_pits.gdshaderinc"
#else
#include "ground_slab_shape.gdshaderinc"
#endif

#ifndef ENV_SLAB
void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_fog = env_fog(v_world, INV_VIEW_MATRIX[3].xyz);
	v_lamp = lamp_color * env_flicker(TIME);
}
#endif

// Four-point star: signed distance (metres, > 0 inside) to the edge, and which half of its point we are on (+-1).
vec2 star4(vec2 p, float tip, float waist) {
	vec2 q = abs(p);
	float side = q.x > q.y ? sign(p.x) * p.y : -sign(p.y) * p.x;
	q = q.y > q.x ? q.yx : q;
	vec2 e = vec2(waist * 0.7071 - tip, waist * 0.7071);
	return vec2(((q.x - tip) * e.y - q.y * e.x) / -length(e), side);
}

float ground_grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f *= f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(0.0, 1.0, 57.0, 58.0) + dot(mod(i, 289.0), vec2(1.0, 57.0))) * 43758.5453);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

// The broken edge of the paving and what lies under it, `y` m below the surface: stone, its bed of pale sand, dark earth with pebbles in it.
// `fine`: 1 close by, 0 where a pebble is smaller than a pixel. (No mediump in the arguments here and in the pits: the engine's SPIR-V reader stumbles.)
vec3 ground_cut(vec2 at, float y, float fine) {
	vec2 q = at + vec2(y, -y) * 0.35;
	mediump float lumps = ground_grain(q * 13.0);
	mediump float grit = mix(0.5, ground_grain(q * 71.0), fine);
	mediump float pebble = smoothstep(0.76, 0.84, mix(0.4, ground_grain(q * 30.0 + 5.0), fine));
	mediump float under = smoothstep(-0.135, -0.078, y);         // 0 earth, 1 sand
	mediump vec3 earth = mix(vec3(0.052, 0.043, 0.035), vec3(0.172, 0.150, 0.120), under) * (0.50 + 0.60 * lumps + 0.50 * grit);
	earth = mix(earth, mean_color * (0.24 + 0.36 * grit), pebble * mix(0.60, 0.25, under));
	mediump float chip = smoothstep(0.42, 0.58, mix(0.5, ground_grain(q * 31.0 + 9.0), fine));       // fresh stone, darker where it broke deeper
	mediump vec3 stone = mean_color * cut_tint * (0.40 + 0.22 * lumps + 0.26 * grit + 0.20 * chip) * (0.78 + 0.22 * smoothstep(-SLAB, -SLAB * 0.4, y));
	return mix(earth, stone, smoothstep(-SLAB - 0.003, -SLAB + 0.003, y));
}

void fragment() {
#ifdef ENV_SLAB
	vec2 p = v_rest;
	mediump float hole = 1.0 - smoothstep(0.35, 0.65, v_face);      // 0 on the face people walked on
	mediump vec3 cut_a = hole > 0.0 ? ground_cut(p + vec2(v_deep, -v_deep) * 0.7, max(v_deep, 0.004 - SLAB), 1.0 - smoothstep(3.0, 9.0, length(VERTEX))) : vec3(0.0);
	mediump vec3 cut_n = normalize(v_wn);
	if (hole > 0.0) cut_n = normalize(cut_n + 0.55 * vec3(ground_grain((p + v_deep) * 37.0) - 0.5, ground_grain((p - v_deep) * 41.0 + 3.0) - 0.5, ground_grain((p + v_deep) * 43.0 + 7.0) - 0.5));
	mediump float cut_occ = mix(0.72, 1.0, smoothstep(-0.02, 0.10, v_world.y));      // a crack between two slabs is a gap with sand in it, not a black line
	cut_a *= mix(1.0, 1.0 + (0.45 + 0.75 * v_bow) * hole, smoothstep(5.0, 10.0, length(VERTEX)));      // from across the court the fresh edge and the dark bowl are all there is to see
	mediump float cut_key = 1.0;
#else
	vec2 p = v_world.xz;
	mediump float hole = 0.0;
	mediump vec3 cut_a = vec3(0.0);
	vec3 cut_n = vec3(0.0, 1.0, 0.0);
	float cut_occ = 1.0;
	float cut_key = 1.0;
	mediump float cut_sky = 0.0;      // in the shade: how bright it is at least, beside the paving it lies in
	for (int i = 0; i < pits; i++) {
		vec2 far = p - pit_at[i].xy;
		if (pit_at[i].w > 0.004 && dot(far, far) < pit_way[i].w && abs(v_world.y) < 0.05) {
			vec3 hit = vec3(0.0);     // x, depth, z
			if (pit_look(i, p, normalize(v_world - INV_VIEW_MATRIX[3].xyz), hit, cut_n, cut_occ, cut_key)) {
				hole = smoothstep(0.0, 0.35, pit_at[i].w);
				cut_occ *= mix(1.0, mix(1.0, pit_dig[i] < 0.2 ? 0.80 : 0.45, smoothstep(0.0, 0.5, pit_deep(i, p))), smoothstep(3.5, 7.5, length(VERTEX)));
				cut_a = ground_cut(hit.xz, hit.y, 1.0 - smoothstep(3.0, 9.0, length(VERTEX)));
				if (pit_way[i].z > 0.0) {      // long ones, of a wall: earth turned up under open sky, not the dark of a hole
					bool ploughed = pit_dig[i] < 0.2;
					cut_sky = (ploughed ? 0.50 : 0.42) * mix(0.55, 1.25, smoothstep(0.15, 0.90, cut_occ)) * (0.72 + 0.40 * cut_n.z * sign(sun_dir.z) + 0.30 * cut_n.x);
					cut_a *= mix(1.0, ploughed ? 2.1 : 1.6, smoothstep(0.02, 0.08, -hit.y));
					cut_occ = mix(cut_occ, 1.0, ploughed ? 0.6 : 0.35);
				}
				break;
			}
		}
	}
#endif
	vec2 uv = p / tile_m;
	vec2 muv = p / (map_half * 2.0) + 0.5;
	mediump vec4 c = texture(color_tex, uv);
	mediump vec4 lm = mix(vec4(1.0, 0.0, 0.0, 0.0), texture(light_tex, muv), baked);
	mediump float dist = min(length(VERTEX), 100.0);
	mediump float body = smoothstep(0.55, 0.95, c.a);     // 1 on stone, 0 down in the joints
	mediump float ease = calm * smoothstep(calm_span.x, calm_span.y, dist);
	mediump float close = 1.0 - smoothstep(3.0, 12.0, dist);
	mediump vec3 a = mix(c.rgb, mean_color, ease) * tint * mix(1.0, lift, smoothstep(1.5, 5.0, dist));
	mediump float stand = 0.5;
#if ENV_TIER >= 1
	mediump vec4 tn = texture(tone_tex, muv);
	a *= mix(vec3(1.0), tn.rgb * 2.0, baked);
	stand = tn.a;
#endif
	mediump float rough = 0.80;
	mediump vec2 nxy = vec2(0.0);
#if ENV_TIER == 2
	mediump vec4 d = texture(detail_tex, uv);
	// each stone gets its own tone, re-drawn slowly across the court so the 4 m tile never reads as a pattern
	a *= 1.0 + 0.10 * (1.0 - ease) * sin(d.a * 57.0 + stand * 9.0);
	nxy = (d.rg * 2.0 - 1.0) * (1.05 - 0.4 * wetness) * (1.0 - 0.85 * ease);
	rough = d.b;
#endif
	mediump float occ = mix(c.a, 1.0, min(0.25 + 0.25 * wetness + 0.6 * ease, 1.0));
	mediump float damp = max(lm.a, 0.45 * wetness);
#ifdef ENV_SLAB
	damp = max(damp, 0.80 * wetness);                       // the water has run off, the stone is dark with it
#endif
#ifdef ENV_WET
	// water finds the joints and the low slabs first (the hollows of the colour map's alpha); it ends in a crisp line with a darker damp rim outside it
	mediump float level = stand + (1.0 - c.a) * 0.34 * (1.0 - 0.5 * ease);
#if ENV_TIER == 2
	level += (fract(d.a * 7.3 + stand * 0.7) - 0.5) * 0.11;
#endif
	level += weather.w * 0.050;                             // in the course of a duel the hollows fill
	mediump float edge = max(fwidth(level), 0.006);
	mediump float film = smoothstep(0.565 - edge, 0.565 + edge, level) * step(0.01, wetness);
	mediump float rim = smoothstep(0.42, 0.565, level);
	damp = max(damp, wetness * mix(0.72 + 0.55 * rim, 1.38, film));
	nxy *= 1.0 - 0.92 * film;                               // still water is flat, whatever lies under it
#endif
	a *= mix(1.0, 0.46, damp * mix(0.6, 1.0, body));      // sand in the joints takes up less water than it seems to: dark joints would draw a net

	// inlay: dressed stones set flush in the paving, so its joints and cracks stop at their edge
	vec4 sd = (texture(inlay_tex, muv) - 0.5) * 0.24 * baked - (1.0 - baked);
	// its edges are chipped where the stone beside them is: some millimetres along the ring, up to a centimetre at the signs
	float whole = max(sd.r, max(sd.g, sd.b));
	mediump float bite = clamp((c.g - 0.34) * 0.040, -0.006, 0.002) - (1.0 - body) * 0.007;
	sd.rgb += bite * vec3(0.8, 0.6, 1.2);
	mediump vec4 cov = clamp(sd / max(fwidth(sd) * 1.5, vec4(0.004)) + 0.5, 0.0, 1.0);
	mediump float set = max(cov.r, max(cov.g, cov.b));
	// basalt keeps the broken face of the stone, greyed by grit on its high spots; dirt, ash and wear of the tone map lie on all of it
	mediump float cut = mix(mean_color.g, c.g, body);      // the joints of the paving stop at its edge
	mediump float face = clamp(0.30 + 1.95 * cut, 0.45, 1.6);
	mediump float scuff = smoothstep(0.36, 0.52, cut);
	mediump vec3 dark = mix(mix(vec3(0.047, 0.048, 0.052) * face, vec3(0.115, 0.108, 0.096), scuff * 0.30), vec3(0.26, 0.235, 0.19) * face, cov.a * 0.62);
	mediump vec3 lime = pale_stone * face * (1.0 - 0.45 * cov.a) * sign_light;
#if ENV_TIER >= 1
	{
		mediump vec3 worn_to = mix(vec3(1.0), tn.rgb * 2.0, baked);
		dark = mix(dark * worn_to, vec3(0.215, 0.200, 0.180), ash * smoothstep(1.04, 1.60, worn_to.g));      // where ash or sand lies thick it covers the stone
		lime *= worn_to;
	}
#endif
	if (star > 0.0 && dot(p, p) < 0.81) {      // drawn from its outline: a texture cannot hold points this sharp underfoot
		vec2 s1 = star4(p, 0.74, 0.205);
		vec2 s2 = star4(vec2(p.x + p.y, p.y - p.x) * 0.7071, 0.50, 0.185);
		float px = max(length(vec2(length(dFdx(p)), length(dFdy(p)))), 0.003);
		vec2 c12 = clamp((vec2(s1.x, s2.x) + bite) / px + 0.5, 0.0, 1.0);
		vec2 half_tone = clamp(vec2(s1.y, s2.y) / px + 0.5, 0.0, 1.0);
		// cut like a compass rose: each point has a pale half and a shaded half; the four long points lie on top
		cov.b = max(c12.x, c12.y);
		lime *= mix(mix(1.0, 0.62, half_tone.y), mix(1.0, 0.62, half_tone.x), c12.x);
	}
#if ENV_TIER >= 1
	// bronze: kept bright where feet go (the tone map is lighter there), brown and a little green where they do not
	mediump float worn = smoothstep(0.44, 0.60, tn.g + (c.g - 0.36) * 0.45);
	mediump vec3 metal = mix(mix(vec3(0.138, 0.102, 0.062), vec3(0.106, 0.126, 0.094), smoothstep(0.30, 0.55, c.b) * 0.55), vec3(0.330, 0.222, 0.098), worn * 0.85) * clamp(0.20 + 1.75 * c.g, 0.35, 1.3);
#else
	mediump vec3 metal = vec3(0.225, 0.152, 0.070) * face;
#endif
	mediump vec3 ia = mix(mix(dark, lime, cov.b), metal, cov.g);
	mediump float seam = 1.0 - smoothstep(0.0, 0.016, abs(max(sd.r, sd.g)));
	a = mix(a, ia * mix(1.0, 0.55, damp), set) * (1.0 - 0.38 * seam * close);
#if ENV_TIER == 2
	mediump float brushed = 0.5;      // how much of the bright side of the sky this piece of bronze shows: it is drawn along its line, so that changes round the ring
	{	// each piece is set in the stone and has an arris: the normal leans along the gradient of the distance map there
		float sm = max(sd.r, max(sd.g, sd.b));
		vec2 px = dFdx(p), py = dFdy(p);
		float det = px.x * py.y - px.y * py.x;
		det = det < 0.0 ? min(det, -1e-9) : max(det, 1e-9);
		// along the line as it was laid (before `bite`), or every chip would shine; `steep`: 1 beside an edge, less where two of them meet
		vec2 gs = vec2(dFdx(whole), dFdy(whole));
		vec2 gr = vec2(gs.x * py.y - gs.y * px.y, gs.y * px.x - gs.x * py.x) / det;
		float steep = length(gr);
		gr /= max(steep, 1e-5);
		// bronze bends round the middle of the court or of the sign it frames, and was brushed along the bend
		vec2 q = p - sign(p) * marks.xy;
		q = dot(q, q) < marks.z * marks.z ? q : p;
		vec2 bright = normalize(normalize(INV_VIEW_MATRIX[3].xz - p) + normalize(sun_dir.xz));
		mediump float across = dot(vec2(-q.y, q.x) / max(length(q), 0.05), bright);
		brushed = pow(1.0 - 0.94 * across * across, 3.0);
		a *= mix(1.0, 0.50 + 0.80 * brushed, cov.g);
		mediump float lip = (1.0 - smoothstep(0.003, 0.020, abs(sm - 0.007))) * close * smoothstep(0.55, 0.90, steep) * (1.0 - smoothstep(0.007, 0.018, length(px) + length(py)));
#ifdef ENV_WET
		lip *= (1.0 - film) * (1.0 - 0.6 * wetness);
#endif
		nxy = nxy * mix(1.0, mix(0.85, 0.40, cov.g) * body, set) - vec2(gr.x, -gr.y) * lip * 0.42;
	}
#else
	nxy *= 1.0 - set;
#endif
	occ = mix(occ, mix(1.0, c.a, 0.15), set);

	mediump vec3 powder = mix(mean_color, vec3(dot(mean_color, vec3(0.33))), 0.45) * mix(1.22, 0.75, wetness);      // stone ground to dust
	for (int i = 0; i < scores; i++) {
		vec2 off = p - score_at[i].xy;
		float along = dot(off, score_at[i].zw);
		float across = off.y * score_at[i].z - off.x * score_at[i].w;
		float inside = score_how[i].y - abs(across);
		if (inside > -0.10 && along > -0.40 && along < score_how[i].x + 0.25) {
			float seed = score_how[i].w;
			float ragged = 0.13 * (ground_grain(vec2(along * 2.7 + seed, sign(across) * 9.0 + 20.0)) - 0.5) + 0.05 * (ground_grain(vec2(along * 13.0, seed + across * 3.0)) - 0.5);
			mediump float on = smoothstep(0.0, 0.05, inside + ragged) * smoothstep(-0.32, -0.16, along + ragged) * (1.0 - smoothstep(0.0, 0.14, along + ragged * 2.0 - score_how[i].x));
			mediump float broad = ground_grain(vec2(across * 15.0 + seed + 40.0, along * 0.8));
			mediump float fine = ground_grain(vec2(across * 47.0 + seed + 90.0, along * 2.1));
			mediump float line = smoothstep(0.30, 0.72, 0.6 * broad + 0.4 * fine);
			mediump float lies = on * score_how[i].z * (0.16 + 0.27 * line + 0.26 * (1.0 - smoothstep(0.04, 0.34, inside)));      // most of it is left along both edges
			a = mix(a * (1.0 - 0.45 * on * score_how[i].z * smoothstep(0.70, 0.86, broad)), powder * (0.80 + 0.40 * fine), lies);
			occ = mix(occ, 1.0, lies);
		}
	}
#ifndef ENV_SLAB
	for (int i = 0; i < 4; i += 2) {      // a blow runs out: as it passes, the joints gape for a moment and breathe out dust, the stones jump in their beds
		float power = push_how[i + 1].w;
		if (power > 0.0) {
			float r = distance(p, push_how[i].zw);
			float since = push_clock - push_how[i + 1].z - r / 18.0;
			if (since > 0.0 && r < 4.0) {
				mediump float felt = power * (1.0 - smoothstep(2.8, 4.0, r));
				mediump float joint = (1.0 - smoothstep(0.55, 1.0, c.a)) * (1.0 - set);
				a *= 1.0 - felt * (0.60 * joint + 0.27) * exp(-since * 24.0);
				a = mix(a, powder * 1.3, felt * joint * 0.95 * smoothstep(0.02, 0.07, since) * exp(-since * 4.0));
				occ = mix(occ, 1.0, felt * joint * smoothstep(0.02, 0.07, since) * exp(-since * 4.0));
			}
		}
	}
#endif

	v_key = 1.0;
	if (soft_wall.z > 0.0) {
		mediump vec2 rise = smoothstep(soft_wall.zz, soft_wall.ww, vec2(wall_dist + p.y, wall_dist - p.x) * soft_wall.xy);
		v_key = rise.x * rise.y;
	}
	mediump float nz = sqrt(max(1.0 - dot(nxy, nxy), 0.05));
#ifdef ENV_SLAB
	mediump vec3 up = normalize(v_wn);
	mediump vec3 east = normalize(vec3(1.0, 0.0, 0.0) - up * up.x);
	mediump vec3 n = normalize(mix(east * nxy.x + up * nz + cross(up, east) * nxy.y, cut_n, hole));
#else
	mediump vec3 n = mix(vec3(nxy.x, nz, -nxy.y), cut_n, hole);
#endif
	if (hole > 0.0) {
		cut_a *= mix(1.0, 0.52, wetness);
		a = mix(a, cut_a, hole);
		occ = mix(occ, cut_occ, hole);
		v_key *= mix(1.0, cut_key, hole);
		cov *= 1.0 - hole;
	}
#if ENV_TIER == 2
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	v_gloss = (0.030 + 0.02 * damp) * (1.0 - 0.80 * wetness);      // the veiled storm sun leaves a sheen, not a glare that could pass for ice
	v_gloss = mix(v_gloss, 0.085 * (1.0 - 0.7 * wetness), cov.g * (0.20 + 0.80 * worn));
	v_gloss *= 1.0 - hole;
	ROUGHNESS = clamp(mix(rough, 0.80 - 0.18 * scuff - 0.14 * cov.g * worn, set) - 0.42 * damp, 0.14, 1.0);
#else
	ROUGHNESS = 1.0;
#endif
	mediump vec3 amb = env_ambient(n);
	mediump float ao = occ * (0.25 + 0.75 * lm.r);
	mediump float sun_ao = ao;
#ifndef ENV_SLAB
	if (cut_sky > 0.0) {      // the sky and the bright stone round it reach into what is long and shallow
		mediump float dull = dot(a, vec3(0.33)) * occ;
		mediump float least = cut_sky * dot(mean_color, vec3(0.33)) * (0.70 + 0.60 * ground_grain(p * 9.0)) * mix(1.0, 0.60, wetness);
		dull = max(dull, 0.004);
		mediump float more = mix(1.0, 1.0 + least * least / ((dull + least) * dull), hole);
		occ *= more;
		ao *= more;
	}
#else
	{	// before a sliding wall it all lies in the wall's own shadow: fresh edges and the dust on them are what tells the pieces apart
		mediump float out_of = 1.0 + v_bow * (0.30 + 0.80 * hole + 0.35 * smoothstep(0.02, 0.16, v_world.y));
		occ *= out_of;
		ao *= out_of;
	}
#endif
	mediump vec3 e = (a + 0.022) * amb * ao + a * occ * (bounce_color * lm.g * env_fires(p) + shadow_fill * (0.4 + 0.6 * lm.r) + v_lamp * env_lamplit(p) * mix(lm.b * lm.b, lm.b, lamp_spread));
#if ENV_TIER == 2
	{	// the sky in polished metal
		mediump float fv = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		e += wet_sky * vec3(1.0, 0.74, 0.42) * (cov.g * (0.25 + 0.75 * worn) * (0.05 + 0.40 * fv * fv) * brushed * ao);
	}
#endif
#ifdef ENV_WET
	{	// a film of water mirrors the grey sky at a low angle, and every lamp on the walls as a long streak
		vec3 v = normalize(INV_VIEW_MATRIX[3].xyz - v_world);
		mediump float f = 1.0 - clamp(v.y, 0.0, 1.0);
		f = mix(0.03 + 0.42 * f * f * f + 0.55 * f * f * f * f * f * f, 0.10 + 0.90 * f * f * sqrt(f), film);
		f *= (1.0 - hole) * mix(0.40, 0.80, film) * mix(0.6, 1.0, smoothstep(0.3, 0.9, body + set + film)) * (0.35 + 0.65 * lm.r);
		vec3 r = vec3(-v.x + (c.r - 0.45) * 0.10 + nxy.x * 0.25, v.y, -v.z + (c.b - 0.40) * 0.10 - nxy.y * 0.25);
		vec2 far = (sign(r.xz) * wall_dist - p) / (r.xz + sign(r.xz) * 1e-4);
		float hit = min(far.x, far.y);
		bool side = far.x < far.y;
		float row = side ? (r.x > 0.0 ? 1.0 : 3.0) : (r.z > 0.0 ? 2.0 : 0.0);
		float along = side ? p.y + r.z * hit : p.x + r.x * hit;
		along = row == 0.0 || row == 1.0 ? along : -along;
		float hy = v_world.y + r.y * hit;
		mediump float glow = textureLod(walls_tex, vec2(along / 32.0 + 0.5, (row + 1.0 - clamp(0.42 + (hy - 1.9) * 0.10, 0.06, 0.94)) * 0.25), 2.5).b;
		glow *= (1.0 - smoothstep(1.0, 9.0, hy)) / (1.0 + 0.05 * hit);
		// broken cloud, drawn from sines: it slides under the camera as a mirror does, so a puddle never looks painted
		vec2 cp = r.xz / (r.y + 0.12);
		mediump float cl = sin(cp.x * 2.7 + 1.5 * sin(cp.y * 1.9 + TIME * 0.05)) + 0.7 * sin(cp.y * 5.1 + 1.8 * sin(cp.x * 3.1) - TIME * 0.04);
		mediump vec3 above = mix(wet_sky * 0.50, wet_cloud * 0.80, smoothstep(-0.9, 1.5, cl)) * (1.0 + 1.6 * flash.w);      // a stroke far away stands in the puddles
		e = e * (1.0 - f) + (mix(wet_sky * 0.22, above, smoothstep(2.6, 5.2, hy)) + v_lamp * glow * 2.6) * f;
	}
#endif
	ALBEDO = a * mix(1.0, sun_ao, 0.22) * v_fog.a;
	EMISSION = e * v_fog.a + v_fog.rgb;
}
