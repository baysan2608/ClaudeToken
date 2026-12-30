// Twig cards and bark of trees, shrubs and creepers (tools/blender_env/grow.py, plants.py). Normals follow the leaf masses, not the cards, so each shades as
// one body; COLOR.a is how open that part of the crown is to the sky, UV2 = (how freely it moves, tint of the card; below 0: bark).
// Beyond the walls (`far` = 1) COLOR.r is the open sky and COLOR.g or .b (`key_b`) how much of the key light comes through the crown to this place, all baked;
// inside them COLOR.gb are the sun's bounce and the lamps, as on stone.
// Also what grows in the joints and lies about (ArenaView._build_scatter), one MultiMesh a kind: there the instance colour is the baked light.
// The sheet of twigs is `packed`: red, green, how much light a leaf lets through, cut-out; what blue there is follows from red and green.
// Pushes (env_push) bend branches and tufts and carry leaves that lie loose (`loose`) away.
// Needs MSAA for the soft cut-out (alpha to coverage); without it the edge is a plain cut.
shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled, specular_disabled, alpha_to_coverage;

#include "env_common.gdshaderinc"
#include "env_push.gdshaderinc"
#include "env_wind.gdshaderinc"

uniform sampler2D albedo_tex : source_color, repeat_disable, filter_linear_mipmap;
uniform float sway = 1.0;
uniform float wind = 1.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float packed = 0.0;
uniform float far = 0.0;
uniform float key_b = 0.0;                            // which baked key light the theme uses: 0 = COLOR.g, 1 = COLOR.b
uniform float loose : hint_range(0.0, 1.0) = 0.0;     // 1: dry leaves on the ground
uniform float variety = 0.0;                          // width in UV of one of the pictures in a row of which each instance shows one
uniform float variants = 4.0;
uniform float shine = 0.0;                            // how much of the sky what lies flat shows when it is wet (moss)
uniform float wetness = 0.0;
uniform vec3 wet_sky = vec3(0.0);
uniform vec3 through = vec3(0.0);                     // sunlight coming through the leaves (linear)

varying mediump vec4 v_fog;
varying mediump vec3 v_gi;
varying mediump vec3 v_tint;
varying mediump vec4 v_glow;                          // xyz: light from behind, w: how much of the key light arrives

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * (0.9 + 0.6 * wind);
	float gust = max(env_gust(w, TIME), weather.z);      // in the storm the gust one hears
	vec3 off;
	{      // twigs flutter, quickest in a gust
		float s = sin(t * 1.3 + w.x * 0.7 + w.z * 0.9) * 0.6 + sin(t * 2.9 + w.x * 2.1 + w.y * 1.3) * 0.4;
		float quick = sin(t * 6.1 + w.x * 5.3 + w.y * 4.1) * sin(t * 3.7 + w.z * 4.7 + w.y * 2.3);
		off = (vec3(0.8, 0.12, -0.35) * s * 0.030 + vec3(0.3, 0.5, 0.4) * quick * 0.022 * gust) * UV2.x * (0.45 + 0.9 * gust);
	}
	if (far > 0.0) {       // boughs swing at about half a hertz, the whole tree leans with the gust and comes back
		float limb = min(UV2.x * 2.2, 1.0);
		float bough = sin(t * 1.9 + dot(w, vec3(0.9, 0.5, 1.1)));
		float stem = 0.55 * gust + 0.25 * sin(t * 0.75 + dot(w.xz, vec2(0.13, 0.17)));
		off += limb * limb * (vec3(WIND.x, -0.12, WIND.y) * stem * 0.11 + vec3(0.25, 0.6, 0.3) * bough * 0.032 * (0.4 + gust));
	}
	off *= sway * wind;
	vec3 drift;
	vec4 thrown = env_pushed(w, drift);
	off += thrown.xyz * UV2.x * 0.40;
	off += (drift * vec3(1.1, 0.55, 1.1) + vec3(0.0, VERTEX.x * sin(push_clock * 11.0 + w.x * 9.0) * min(drift.y * 1.5, 1.0) * 0.06, 0.0)) * loose;
	if (w.y < 0.6) {      // a blow that runs through the ground: what lies hops 5 to 11 cm and turns over a little, what grows there quivers
		vec3 at = MODEL_MATRIX[3].xyz;
		float hop = env_shaken(at);
		off += vec3(0.0, hop * (0.080 + 0.030 * sin(at.x * 17.0 + at.z * 29.0)) + hop * VERTEX.x * sin(at.x * 31.0 + at.z * 11.0) * 0.8, 0.0) * loose;
		off.xz += hop * 0.022 * sin(push_clock * 55.0 + at.xz * 9.0) * UV2.x * (1.0 - loose);
	}
	VERTEX += transpose(mat3(MODEL_MATRIX)) * off / dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);      // instances are turned and scaled
	float own = 1.0 + 0.22 * (1.0 - packed) * sin(MODEL_MATRIX[3].x * 7.1 + MODEL_MATRIX[3].z * 3.3);    // and differ in tone
	UV.x += variety * floor(fract(MODEL_MATRIX[3].x * 3.71 + MODEL_MATRIX[3].z * 5.37) * variants);
	float open_sky = COLOR.a * mix(1.0, 0.25 + 0.75 * COLOR.r, far);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float behind = clamp(dot(normalize(w - cam), sun_dir) * 0.5 + 0.5, 0.0, 1.0);
	v_fog = env_air(w, cam);
	if (shine > 0.0) {      // a drop on every tip: seen as a soft gleam at a low angle, stronger on the far side of the cushion
		float low = 1.0 - clamp(dot(normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz), normalize(cam - w)), 0.0, 1.0);
		v_fog.rgb += wet_sky * (shine * wetness * (0.05 + 0.40 * low * low * low) * open_sky);
	}
	float leaf = step(0.0, UV2.y);
	v_tint = tint * mix(vec3(1.0), mix(vec3(0.86, 0.98, 0.92), vec3(1.20, 1.06, 0.84), UV2.y), leaf) * mix(0.55, 1.10, open_sky) * own * (1.0 - 0.30 * wetness * far);
	float key = mix(1.0, mix(COLOR.g, COLOR.b, key_b), far);
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_gi = env_ambient(n) * open_sky * mix(COLOR.r, 1.0, 0.25) + shadow_fill * open_sky + (bounce_color * COLOR.g + lamp_color * COLOR.b * COLOR.b) * (1.0 - far);
	v_glow = vec4(through * behind * behind * behind * mix(open_sky * open_sky, key, far) * leaf, key);
}

void fragment() {
	mediump vec4 c = texture(albedo_tex, UV, -0.6 * packed);
	// mip-maps thin a cut-out; give the lost cover back so far crowns stay full
	vec2 px = fwidth(UV) * vec2(textureSize(albedo_tex, 0));
	mediump float lod = max(0.0, 0.5 * log2(max(dot(px, px) * 0.5, 1e-6)));
	mediump float alpha = clamp(c.a * (1.0 + mix(0.22, 0.05, packed) * lod), 0.0, 1.0);
	mediump float let_through = mix(1.0, c.b * 1.6, packed);
	c.b = mix(c.b, min(c.r, c.g) * 0.62, packed);
	mediump vec3 a = mix(c.rgb, vec3(dot(c.rgb, vec3(0.30, 0.59, 0.11))), 0.28) * v_tint;
	ALBEDO = a * v_fog.a;
	ALPHA = clamp((alpha - 0.42) / max(fwidth(alpha), 0.06) + 0.5, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	ROUGHNESS = 1.0;
	// both sides of a card use the crown normal
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	EMISSION = a * (v_gi + v_glow.rgb * let_through) * v_fog.a + v_fog.rgb;
}

void light() {      // wrapped, so crowns turn softly into their shadow side
	mediump float nl = clamp((dot(NORMAL, LIGHT) + 0.45) * 0.4756, 0.0, 1.0) * v_glow.w;
	DIFFUSE_LIGHT += LIGHT_COLOR * (ATTENUATION * 0.31831 * nl);
}
