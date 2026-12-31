// One surface for the whole fighter, so that everything baked into one atlas is one draw call. Skin, cloth, bandage, hair and eye
// each answer light in their own way (light()); what stuff a vertex is made of, and the rest of what it knows, comes from
// fighter_post_import.gd:
//   COLOR    r slot / 8 (skin, cloth_main, cloth_accent, wraps, hair, eye); g, b: eye: height inside the opening (0 lower lid .. 1 upper)
//            and side of the face; hair: which way it is combed, in the tangent frame (0.5, 0.5: cropped, no way);
//            cloth: a how firmly it is sewn on (1) .. 0 a free hem, g, b the way outwards there in the tangent frame (r a quarter step more: the
//            rest of that way is against the normal, on linings)
//            skin: g 1 where the roots painted into the face are to be the colour of the hair (a grey beard over a face that was painted for a dark one)
//   UV2      metres on cloth and skin; hair: round the crown and away from it
//   CUSTOM0  x, y: place in the fold map; z, w: strength of the folds times the way "round the body" in the tangent frame
//            the head's skin, and cropped hair and beards on it: x, y, z where it is in the rest pose (y less 1.6 m), w 1 (it takes part in the face)
//   CUSTOM1  x height / 2 in the rest pose, y the way it faces there (0 back .. 1 front); skin: z its sheen, w how thin it is (ears, fingers);
//            everything else: z how far to the side (1 m across, 0.5 the middle); cloth: w what kind of free edge it is (fighter_swing.gdshaderinc)
// 5 texture reads on cloth with folds, 4 elsewhere, 1 more on whoever has dust on them.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray detail_tex : filter_linear_mipmap, repeat_enable;      // rg normal, b shade, a roughness; linen, skin, gauze, hair
uniform sampler2D fold_tex : filter_linear_mipmap, repeat_enable;              // rg normal, b shade
uniform vec4 tint[6] : source_color;
uniform vec2 waist = vec2(0.0);           // how far the trunk is twisted and bent forward, 0..1: its folds deepen, over a bent back they are pulled flat
uniform float fold = 1.0;                 // all folds at once (their strength per garment lies in the vertices)
uniform float second = 1.0;               // 0 leaves out the sharper of the two highlights on skin and hair (lower tiers)
// ---- the light of the place, set by FighterView
uniform vec3 sheen_color = vec3(0.50, 0.58, 0.72);     // sky at grazing angles
uniform float sheen = 0.16;
uniform float lift = 0.05;
uniform vec3 fill = vec3(0.0);             // light scattered around the court into its shadows
uniform vec3 floor_light = vec3(0.0);      // what the floor under this fighter throws back up
uniform vec3 near_color = vec3(0.0);       // fires and lamps as they reach this place
uniform vec3 near_dir = vec3(0.0);         // where they come from (world); shorter than 1 where they stand all round
uniform float in_sun = 1.0;                // 1: nothing stands between this fighter and the sun
// the same for a fighter across the court: both grow from 6 to 14 m, so the rival stands out from what is behind them and close-ups stay natural
uniform vec3 rim_color = vec3(0.0);        // light from behind along the outline, strength included
uniform float far_lift = 0.0;
// ---- what the fight leaves on them
uniform float sweat = 0.1;
uniform float wet_all = 0.0;               // rain or a water hit
uniform float water_y = -100.0;            // WATERLINE: height of the pool he stands in (FxDirector), in the world
uniform float pour = 0.0;                  // RAIN ON PEOPLE: water that runs off in sheets, from the shoulders down (just out of the pool)
uniform float wet_line = 0.0;              // m, how high the pool has reached: below it cloth is soaked through
uniform float dust = 0.0;                  // on the side that lay on the floor
uniform float dust_side = -1.0;            // -1 the back .. 1 the front
uniform float dust_low = 0.0;              // below the knee
uniform vec3 dust_color = vec3(0.34, 0.29, 0.23);
// ---- eyes: u and v change of the eye's own map per metre to the side and up, blink 0 open .. 1 shut, gaze in metres on the eyeball
// The light of a close picture (FighterView._light_portrait): xyz where its key stands (world), w how much of it, 0 outside of portraits.
uniform vec4 portrait = vec4(0.0);
uniform float portrait_shade = 0.0;
uniform vec3 portrait_color = vec3(1.0, 0.9, 0.78);
uniform vec4 eye_axes = vec4(0.0);
uniform float blink = 0.0;
uniform vec2 gaze = vec2(0.0);

// ---- the face (fighter_face.gd): brow, squint, mouth open, corners; teeth, skew, -, 1 on; how the head is turned and grown against its rest pose
uniform vec4 face_a = vec4(0.0);
uniform vec4 face_b = vec4(0.0);
uniform mat3 head_turn = mat3(1.0);

#include "fighter_swing.gdshaderinc"
#include "fighter_face.gdshaderinc"
#include "fighter_eye.gdshaderinc"

varying vec3 v_tint;
varying vec4 v_is;            // skin, cloth, hair, eye
varying vec4 v_mat;           // reflectance at normal incidence, strength of the detail's normal and shade, gain of the sky sheen
varying vec4 v_fold;
varying vec4 v_own;           // CUSTOM1, the height in metres
varying vec4 v_flow;          // combing direction in view space, w: 1 combed .. 0 cropped
varying vec3 v_near;
varying float v_under;        // WATERLINE: m below the surface
varying vec3 v_misc;          // detail layer, handedness of the tangent frame, far
#ifdef NAP
varying float v_reach;        // how far this copy stands off: 1 the longest hairs
varying vec4 v_strip;         // a single strand (fighter_strands.gd): along it, its tone, across it -1..1, is it one
#endif
varying vec3 f_for_light;      // set in fragment(): shade of the strand, reflectance, ambient occlusion

const vec3 GREYED = vec3(0.455, 0.405, 0.345);            // mean of the baked cropped hair
const float DETAIL_TILES = 5.0;            // per metre (tools/blender/textures.py: DETAIL_M)
const float F0[6] = float[](0.028, 0.026, 0.030, 0.024, 0.046, 0.040);
const float LAYER[6] = float[](1.0, 0.0, 0.0, 2.0, 3.0, 1.0);
const float BUMP[6] = float[](0.55, 0.60, 0.70, 0.9, 0.8, 0.0);
const float SHADE[6] = float[](0.20, 0.50, 0.50, 0.50, 0.75, 0.0);
const float SHEEN[6] = float[](0.40, 0.75, 0.80, 0.45, 0.9, 0.0);

// slow, irregular breathing of fires and lamps: the same as env_common.gdshaderinc, so that people and walls flicker together
float flicker(float t) {
	return 0.90 + 0.05 * sin(t * 7.3) + 0.03 * sin(t * 13.1 + 1.7) + 0.02 * sin(t * 23.7 + 0.4);
}

void vertex() {
	int slot = int(COLOR.r * 8.0 + 0.5);
	v_tint = tint[slot].rgb;
	v_is = vec4(slot == 0 ? 1.0 : 0.0, slot >= 1 && slot <= 3 ? 1.0 : 0.0, slot == 4 ? 1.0 : 0.0, slot == 5 ? 1.0 : 0.0);
	v_mat = vec4(F0[slot], BUMP[slot], SHADE[slot], SHEEN[slot]);
	v_fold = CUSTOM0;
	v_own = vec4(CUSTOM1.x * 2.0, CUSTOM1.yzw);
	v_near = near_color * flicker(TIME);
	v_fold.zw *= mix(1.0, 1.0 + smoothstep(0.86, 1.00, v_own.x) * smoothstep(1.42, 1.22, v_own.x) * (1.1 * waist.x + waist.y * (v_own.y * 2.4 - 1.0)), v_is.y);
	if (v_is.x + v_is.z > 0.5) {
		v_fold.w *= face_b.w;
		if (v_fold.w > 0.0) {
			bend_face(VERTEX, NORMAL, CUSTOM0.xyz, face_a, face_b, head_turn);
		}
	}
	vec2 way = (COLOR.gb * 2.0 - 1.0) * v_is.z;
	float combed = step(0.3, length(way));
	float free = (1.0 - COLOR.a) * v_is.y;
	if (free > 0.003) {
		vec2 tb = COLOR.gb * 2.0 - 1.0;
		vec3 out_ = TANGENT * tb.x + BINORMAL * tb.y + NORMAL * sqrt(max(1.0 - dot(tb, tb), 0.0)) * (fract(COLOR.r * 8.0 + 0.08) > 0.2 ? -1.0 : 1.0);
		swing_cloth(VERTEX, NORMAL, TANGENT, BINORMAL, out_, free, CUSTOM1.z, CUSTOM1.x, CUSTOM1.w);
	}
	v_flow = vec4(normalize(MODELVIEW_NORMAL_MATRIX * (TANGENT * way.x + BINORMAL * way.y) + vec3(0.0, 1e-4, 0.0)), combed);
	if (slot == 0) {
		v_flow.w = COLOR.g;
	}
	bool cropped = slot == 4 && combed < 0.5;
	// Cropped hair: dark curls are a net, grey ones short strokes (every light curl beside a dark one would read as speckled stone).
	float grey = cropped ? smoothstep(0.10, 0.30, dot(v_tint, vec3(0.333))) : 0.0;
	v_misc = vec3(cropped && grey < 0.5 ? 1.0 : LAYER[slot], sign(dot(cross(NORMAL, TANGENT), BINORMAL)), smoothstep(6.0, 14.0, -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z));
	UV2 *= DETAIL_TILES;
	if (cropped) {
		UV2.y *= grey > 0.5 ? 2.0 : 1.0;
		v_mat = vec4(v_mat.x * 0.35, mix(2.0, 1.0, grey), mix(0.9, 0.55, grey), 0.5);
		v_own.w = grey;
		// grey comes unevenly: first at the chin, last on the upper lip
		float beard = smoothstep(1.625, 1.600, v_own.x) * step(0.4, v_own.y);
		float chin = smoothstep(1.565, 1.535, v_own.x) * smoothstep(0.62, 0.92, v_own.y);
		v_tint *= mix(1.0, mix(0.72, 1.28, chin), grey * beard);
	}
#ifdef NAP
	v_reach = 1.0 - COLOR.a;
	v_strip = vec4(CUSTOM0.xy, COLOR.a * 2.0 - 1.0, step(0.9, CUSTOM1.w));
	VERTEX *= step(0.5, second);         // not on the lowest tier, nor from afar
#endif
	if (slot == 5) {
		if (abs(CUSTOM0.w) > 1.5) {                  // lashes ride on the edge of the lid; COLOR.g: from the root to the tips
			vec2 e = lid_edges(CUSTOM0.x * sign(CUSTOM0.w) / BALL);
			float down = lid_now(e, blink) - lid_now(e, 0.0);
			VERTEX += head_turn * vec3(0.0, down * 1.05 - 0.0019 * COLOR.g * blink, 0.0016 * blink * (1.0 - blink) + 0.0022 * COLOR.g * blink);
		}
		vec3 eye_to = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz - VERTEX;
		v_flow = vec4(normalize(transpose(head_turn) * eye_to), floor(UV2.x + 0.5));
	}
	// ---- WATERLINE (stream water): what is under the surface looks nearer to it than it is, and wavers
	v_under = -1.0;
	if (water_y > -50.0) {
		vec3 in_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		v_under = water_y - in_world.y;
		float below = max(v_under, 0.0);
		VERTEX.y += below * 0.24;
		VERTEX.xz += vec2(sin(in_world.y * 46.0 + TIME * 5.1), sin(in_world.y * 39.0 - TIME * 4.3)) * 0.011 * smoothstep(0.0, 0.07, below);
	}
	// ---- end of WATERLINE
}

void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	vec2 bump = texture(normal_tex, UV).xy * 2.0 - 1.0;
	vec4 det = texture(detail_tex, vec3(UV2, v_misc.x)) * 2.0 - 1.0;
	float skin = v_is.x;
	float cloth = v_is.y;
	float hair = v_is.z;
	float eye = v_is.w;
	float ao = orm.r;
#ifdef NAP
	// every hair is a spot of the detail map; the higher the copy, the fewer reach it, and the thinner they are
	float hairs = 0.5 + 0.9 * det.z + 0.5 * det.w;
	if (v_strip.w < 0.5 && hairs < 0.28 + 0.62 * v_reach + 0.55 * wet_all * v_reach) discard;       // (wet_all: RAIN ON PEOPLE, wet hair lies closer)
	ao = max(mix(ao, 1.0, v_reach * 0.7), 0.6);         // the turned-in rim of the cap is baked black
#endif
	tex = mix(tex, GREYED, hair * (1.0 - v_flow.w) * v_own.w * 0.55);
	vec3 base = tex * v_tint * (1.0 + det.z * v_mat.z);
	base = mix(base, GREYED * tint[4].rgb * (0.8 + 0.5 * det.z), skin * v_flow.w * smoothstep(0.50, 0.12, tex.g) * 0.85);
	bump += det.xy * v_mat.y;
	float pores = skin * second * smoothstep(3.2, 1.8, -VERTEX.z);
	bump += det.xy * 0.35 * pores;
#ifdef NAP
	if (v_strip.w > 0.5) {
		// dark at the root and along its edges, lighter towards the tip; no two alike
		float across = min(v_strip.z * v_strip.z, 1.0);           // (a sample beside a thin tip lies outside of it)
		float tone = clamp(v_strip.y, 0.0, 1.0);
		base = v_tint * GREYED * mix(mix(0.38, 0.78, smoothstep(0.35, 0.70, v_tint.r)), 1.0, tone * tone) * (UV.x > 0.5 ? mix(1.0, mix(0.55, 1.45, smoothstep(0.25, 0.70, tone)), smoothstep(0.35, 0.55, v_tint.r)) : 1.0) * (1.0 + 0.55 * det.z) * mix(0.70, 1.08, smoothstep(0.0, 0.45, v_strip.x)) * (1.0 - 0.35 * across);
		ao = mix(0.55, 1.0, smoothstep(0.0, 0.5, v_strip.x)) * (1.0 - 0.30 * across);
		bump = det.xy * 0.9;
	}
#else
	base *= mix(0.62, 1.0, max(1.0 - hair * max(v_flow.w, 0.9) * second, smoothstep(3.0, 8.5, -VERTEX.z)));      // the dark between the strands
#endif
	// ---- folds of the garment
	float worn = 0.0;
	vec2 at_x = dFdx(v_fold.xy);
	vec2 at_y = dFdy(v_fold.xy);
	if (cloth > 0.5 && dot(v_fold.zw, v_fold.zw) > 0.0004) {
		vec3 f = textureGrad(fold_tex, v_fold.xy, at_x, at_y).rgb * 2.0 - 1.0;
		vec2 round_ = v_fold.zw * fold;
		bump += f.x * round_ + f.y * v_misc.y * vec2(round_.y, -round_.x);
		worn = f.z * length(round_);
		base = base * (1.0 + 0.55 * worn) + 0.065 * max(worn, 0.0);        // rubbed pale on the ridges, which only dark dyes show
		ao *= 1.0 + 0.60 * min(worn, 0.0);
	}
	if (skin * v_fold.w > 0.5) {
		paint_face(base, ao, bump, v_fold.xyz, face_a, face_b);
	}
	float rough = mix(orm.g * 0.9, 0.55, hair * 0.7);
	rough = mix(rough, 0.54 - 0.12 * sweat, skin) + det.w * 0.45 * (skin + 0.4 * cloth);
	float gloss = mix(1.0 - 0.35 * cloth, v_own.z * (0.45 + 0.55 * sweat), skin);
	vec3 eye_n = vec3(0.0, 0.0, 1.0);
	float lids = 0.0;
	float wet_eye = 0.0;
	if (eye > 0.5) {
		eye_n = eye_normal(v_fold.xy, gaze);
		float glass;
		float shade;
		if (abs(v_fold.w) > 1.5) {                   // the strip of lashes
			base = vec3(0.022, 0.015, 0.012);
			glass = 0.0;
			shade = 1.0;
			lids = 1.0;
		} else {
			vec4 drawn = paint_eye(v_fold.xy, sign(v_fold.w), v_fold.z, blink, face_a.y, gaze, v_flow.xyz, int(v_flow.w + 0.5), tint[0].rgb, length(fwidth(v_fold.xy)) * 0.6, glass, shade);
			base = drawn.rgb;
			lids = drawn.w;
		}
		rough = mix(0.55, 0.13, glass);
		gloss = mix(0.3, 1.0, glass);
		bump = vec2(0.0);
		ao = shade;
		wet_eye = glass;
	}
	float high = v_own.x;
	// the same for all layers of clothes and without a seam: where on the body, m (skin has only its own map)
	float aside = mix(v_own.z - 0.5, UV2.x / DETAIL_TILES, skin);
	float round_about = aside + 0.35 * (v_own.y - 0.5);
	// ---- water: rain soaks in from the shoulders down, in runs, and lightly wets the rest; the pool takes everything below its line, with a darker seam where it stopped rising. Cloth
	// drinks it and darkens, the darkest least (there is little left to lose); skin and hair carry it.
	float runs = sin(round_about * 31.0) + 0.6 * sin(round_about * 73.0 + 2.0);
	float down_to = 1.85 - 0.9 * wet_all;
	float wet = wet_all * mix(0.25, 1.0, wet_all) + wet_all * smoothstep(-0.018, 0.018, high - down_to + 0.045 * runs + 0.05 * det.w);
	// what looks up takes the rain first: head, shoulders and upper arms are soaked while the rest is only damp
	float far = smoothstep(4.5, 8.0, -VERTEX.z);          // across the court a rival has to stand out from a dark, wet place: the soaking is for the close picture
	wet = max(wet, (1.0 - 0.7 * far) * smoothstep(0.15, 0.55, wet_all) * mix(0.30, 0.82, smoothstep(1.02, 1.36, high + (0.035 + 0.055 * cloth) * runs + 0.10 * det.w)));
	wet = min(wet, 1.0);
	float over = high - wet_line + 0.014 * runs + 0.02 * det.w;
	float pool = smoothstep(0.014, -0.014, over) * step(0.01, wet_line);
	float seam = smoothstep(0.030, 0.004, abs(over + 0.012)) * step(0.01, wet_line) * cloth;
	wet = max(wet, pool) * (1.0 - eye);
	float pale = clamp(dot(base, vec3(0.33)) * 2.2, 0.0, 1.0);
	const float SOAKED = 0.60;            // white linen under water keeps two fifths of its light, never less
	float drunk = mix(0.24, 0.50, clamp(pale * 5.0, 0.0, 1.0)) * mix(1.0, mix(1.55, 0.88, far), pale) * (wet + 0.12 * pool);
	base *= 1.0 - cloth * min(drunk, SOAKED) * (1.0 + 0.12 * seam) - wet * (hair * (0.40 + 0.22 * smoothstep(-0.1, 0.9, sin(aside * 95.0 + 2.2 * sin(high * 60.0)))) + 0.10 * skin);       // (wet hair hangs in clumps)
	base *= mix(vec3(1.0), vec3(0.95, 0.99, 1.03), wet * cloth * pale);
	rough = mix(rough, mix(mix(0.42, 0.56, pale), mix(0.42, 0.26, max(skin, v_flow.w * hair)), skin + hair), wet * 0.9);
#ifdef NAP
	gloss *= mix(1.0, UV.x > 0.5 ? 0.12 : 0.60, v_strip.w);        // curls do not shine
#endif
	gloss *= 1.0 + 0.9 * det.z * pores;
	rough += 0.10 * det.w * pores;
	gloss *= 1.0 + wet * (1.4 * skin + 0.8 * hair + cloth * (1.1 - 0.5 * pale));
	// ---- RAIN ON PEOPLE (stream water): drops that run down in their own time, each with its trail, and sheets of water on whoever comes up out of the pool
	if (wet_all + pour > 0.05 && eye < 0.5) {
		float near_by = smoothstep(8.5, 4.0, -VERTEX.z) * smoothstep(0.15, 0.55, wet_all);
		if (near_by > 0.0) {
			float lane = round_about * 34.0;
			float cell = floor(lane);
			vec2 r = fract(sin(vec2(cell, cell + 17.0)) * vec2(437.58, 917.31));
			float at = fract(lane) - 0.5 + 0.24 * sin(high * 37.0 + r.x * 6.3);
			float f = fract(high * 1.7 + TIME * (0.16 + 0.30 * r.y) + 0.05 * sin(TIME * 2.3 + r.x * 9.0) + r.x);
			float trail = smoothstep(0.0, 0.012, f) * smoothstep(0.30, 0.03, f) * smoothstep(mix(0.20, 0.09, skin), 0.02, abs(at)) * step(mix(0.42, 0.66, skin), r.x);
			float bead = smoothstep(0.034, 0.012, length(vec2(at * 0.10, f - 0.020)));
			bead *= step(0.42, r.x);
			near_by *= 1.0 - skin * (1.0 - smoothstep(1.53, 1.56, high));          // on neck and arms the lanes would close to rings
			trail *= near_by;
			bead *= near_by;
			base *= 1.0 - 0.18 * trail * cloth;
			base += sheen_color * (0.16 * bead + 0.05 * trail);
			bump.x += at * mix(3.0, 1.2, skin) * max(trail, bead);
			rough = mix(rough, 0.16, max(0.8 * trail, bead));
			gloss = mix(gloss, mix(1.8, max(gloss, 1.2), skin), max(0.6 * trail, bead));
		}
		if (pour > 0.01) {
			float w1 = sin(round_about * 41.0 + 1.7 * sin(high * 9.0 + TIME * 8.0)) + 0.7 * sin(round_about * 87.0 - 1.1 * sin(high * 15.0 + TIME * 11.0));
			float w2 = sin(high * 21.0 + TIME * 17.0 + w1 * 1.4);
			float flow = smoothstep(1.55 - 2.6 * pour, 2.1 - 2.2 * pour, w1 + 0.55 * w2 + 0.9 * smoothstep(0.7, 1.45, high));
			base = mix(base, base * 0.75 + sheen_color * (0.10 + 0.14 * smoothstep(0.4, 1.0, w2)), flow * 0.8);
			bump += vec2(w1, w2) * 0.16 * flow;
			rough = mix(rough, 0.10, flow);
			gloss = mix(gloss, 2.2, flow);
		}
	}
	// ---- end of RAIN ON PEOPLE
	// ---- WATERLINE (stream water): the pool takes the red out of what is under it, and where they meet the surface climbs up the leg in a thin light line
	if (water_y > -50.0) {
		float below = smoothstep(-0.003, 0.012, v_under);
		base *= mix(vec3(1.0), vec3(0.42, 0.72, 0.74), below);
		base += vec3(0.0, 0.010, 0.012) * below;
		float line = smoothstep(0.011, 0.003, abs(v_under + 0.004 + 0.004 * runs));
		base = mix(base, vec3(0.62, 0.72, 0.74), line * 0.55);
		gloss *= 1.0 - 0.8 * below;
	}
	// ---- end of WATERLINE
	// ---- dust of the floor where the body pressed on it: shoulder blades, seat, heels, the back of the head; and below the knee. It comes
	// off the floor in patches drawn out along the body, sits on threads and ridges and leaves the hollows; first it takes the colour
	// out of the cloth, then it gives its own (straight over a red it would be pink).
	if (dust + dust_low > 0.02) {
		float lay = smoothstep(-0.10, 0.75, (v_own.y * 2.0 - 1.0) * dust_side);
		float press = 0.30 + 0.70 * max(smoothstep(0.17, 0.03, abs(high - 1.33)), smoothstep(0.17, 0.04, abs(high - 0.90)));
		float powder = max(dust * lay * press, dust_low * 1.2 * smoothstep(0.52, 0.12, high)) * (1.0 - wet) * (1.0 - eye);
		float patch_ = (texture(detail_tex, vec3(round_about * 5.0 + 0.41, high * 1.9 + 0.23, 1.0)).a - 0.5) * 8.0;       // the skin layer's broken sheen, drawn large
		float grain = 0.55 * det.z + 0.9 * worn;
		float on = smoothstep(0.0, 0.62, powder + 0.40 * patch_ + 0.75 * grain - 0.67) * smoothstep(0.05, 0.35, powder);
		on = max(on, powder * (0.20 + 0.45 * grain));
		on *= 1.0 - 0.35 * skin - 0.40 * hair;
		base = mix(base, vec3(dot(base, vec3(0.30, 0.55, 0.15))) * 0.8, on * 0.70);
		base = mix(base, dust_color * (0.80 + 0.25 * det.z), on * 0.44);
		rough = mix(rough, 1.0, on * 0.9);
		gloss *= 1.0 - 0.8 * on;
	}

	bump *= 1.2;
	NORMAL = normalize(TANGENT * bump.x + BINORMAL * bump.y + NORMAL * sqrt(max(1.0 - dot(bump, bump), 0.05)));
	if (eye * face_b.w > 0.5) {
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(head_turn * eye_n, 0.0)).xyz);
	}
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float grazing = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float up = 0.5 + 0.5 * n.y;
	float down = 1.0 - up;
	ALBEDO = base;
	AO = ao;
	AO_LIGHT_AFFECT = 0.10;
	ROUGHNESS = clamp(rough, 0.10, 1.0);
	SPECULAR = clamp(sqrt(v_mat.x * mix(gloss, 0.35, hair) * 6.25), 0.0, 1.0) * (1.0 - 0.75 * wet_eye);       // the eye gets its own small sky below: the engine's lay as a pale veil over the iris
	f_for_light = vec3(det.z, v_mat.x * gloss, ao);

	// ---- what the engine's sun and sky do not know of: the floor, the fires, the sky along the edge
	float facing = 0.5 + 0.5 * dot(n, near_dir);
	vec3 e = base * (fill + lift * (0.4 + 0.6 * up) + floor_light * down * (0.4 + 0.6 * down) + v_near * facing * facing);
	e += sheen_color * (base * 0.8 + 0.03) * (1.0 - wet_eye) * grazing * grazing * grazing * sheen * up * v_mat.w * 4.0;
	e += cloth * (sheen_color * up + near_color * facing * 0.5) * 0.030 * grazing * sqrt(grazing) * (1.0 - 0.6 * wet);        // the nap of the cloth gives dark clothes their form
	if (portrait.w > 0.0) {
		float key = clamp(dot(n, portrait.xyz) * 0.85 + 0.15, 0.0, 1.0);
		float away = portrait_shade * (1.0 - smoothstep(0.05, 0.75, key));
		ALBEDO *= 1.0 - 0.65 * away;
		e *= 1.0 - away;          // and the far side falls off: a face lit from everywhere has no form
		float behind = smoothstep(-0.10, 0.65, dot(n, normalize(vec3(-portrait.x, 0.35, -portrait.z))));       // the third light parts hair and shoulder from what is behind them
		e += portrait_color * portrait.w * base * (key * key * 0.62 + (1.0 - grazing) * 0.07);
		e += sheen_color * portrait.w * (base * 0.7 + 0.035) * grazing * grazing * (grazing * 1.1 * behind) * (1.0 - 0.65 * skin);
	}
	e *= ao;
	float edge_light = smoothstep(0.30, 0.95, grazing);
	e += v_misc.z * (base * far_lift * (0.55 + 0.45 * up) + rim_color * (base * 0.6 + 0.10) * edge_light * (0.25 + 0.75 * up)) * (0.4 + 0.6 * ao);
	// the sky in a wet eye: one small light high up and one faint one across, whatever the key light does
	if (wet_eye > 0.0) {
		vec3 r = reflect(-VIEW, NORMAL);
		float sky = smoothstep(0.965, 0.985, dot(r, normalize(vec3(-0.42, 0.60, 0.68)))) * 0.9 + smoothstep(0.90, 0.99, dot(r, normalize(vec3(0.55, 0.12, 0.80)))) * 0.10;
		e += (sheen_color * 0.55 + fill * 1.5 + 0.10) * sky * wet_eye * smoothstep(0.25, 0.7, ao);
	}
	EMISSION = e;
}

// GGX with the visibility and Fresnel terms folded into one fit
float highlight(float nh, float lh, float r) {
	float a = r * r;
	float d = nh * nh * (a * a - 1.0) + 1.00001;
	return min(a * a / (d * d * max(0.1, lh * lh) * (a * 4.0 + 2.0)), 24.0);
}

void light() {
	float skin = v_is.x;
	float cloth = v_is.y;
	float hair = v_is.z;
	vec3 sun = LIGHT_COLOR * 0.31831;
	float nl = dot(NORMAL, LIGHT);
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 h = normalize(LIGHT + VIEW);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
	// Light wanders under the skin, red the furthest: the edge of the shade is soft and warm. The shadow map cuts it off where the body
	// turns away from the sun; where the sun does reach this fighter, that much is given back.
	// On pale skin the same red would draw a pink line along every shadow: it wanders less far there.
	float fair = smoothstep(0.12, 0.40, v_tint.g);
	vec3 w = mix(vec3(0.08 * cloth + 0.15 * hair), mix(vec3(0.40, 0.17, 0.10), vec3(0.25, 0.16, 0.12), fair), skin);
	vec3 soft = clamp((nl + w) / (1.0 + w), 0.0, 1.0);
	soft = pow(soft, 1.0 + w);                 // the wrap must not brighten what already faces the light
	float open = LIGHT_IS_DIRECTIONAL ? in_sun : 0.0;
	float turned = open * skin * smoothstep(0.32, -0.05, nl) * f_for_light.z * f_for_light.z * 0.42;
	vec3 given = mix(soft, vec3(dot(soft, vec3(0.25, 0.50, 0.25))), 0.4 + 0.6 * fair);        // ... in no colour of its own
	DIFFUSE_LIGHT += sun * (soft * ATTENUATION + given * max(turned - ATTENUATION, 0.0)) * (1.0 - 0.18 * hair);       // strands shade each other
	// a shadow that falls on skin: a red seam where it begins, and inside it the light that came in beside it, never grey
	DIFFUSE_LIGHT += sun * vec3(1.0, 0.30, 0.16) * (skin * open * clamp(nl, 0.0, 1.0) * (ATTENUATION * (1.0 - ATTENUATION) * 0.55 + (1.0 - ATTENUATION) * 0.11));
	// ears and fingers with the sun behind them
	float back = clamp(dot(VIEW, -LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += sun * vec3(1.0, 0.24, 0.10) * (back * back * back * v_own.w * skin * max(ATTENUATION, open * 0.8) * 0.9);
	// loose fibres catch the light along the edge of the shape
	float edge = 1.0 - nv;
	DIFFUSE_LIGHT += sun * (ATTENUATION * cloth * edge * edge * edge * clamp(nl + 0.35, 0.0, 1.0) * 0.30 * (1.0 - wet_all));
	float lit = clamp(nl, 0.0, 1.0) * ATTENUATION * SPECULAR_AMOUNT;
	if (hair * v_flow.w > 0.5) {
		float jitter = f_for_light.x * 0.10;
		vec3 t1 = normalize(v_flow.xyz + NORMAL * (jitter - 0.05));
		float a1 = dot(t1, h);
		float s1 = pow(max(1.0 - a1 * a1, 0.0), 14.0) * 0.15;
		vec3 s = v_tint * s1;
		if (second > 0.5) {
			vec3 t2 = normalize(v_flow.xyz + NORMAL * (jitter + 0.14));
			float a2 = dot(t2, h);
			s += vec3(pow(max(1.0 - a2 * a2, 0.0), 70.0) * 0.045);
		}
		SPECULAR_LIGHT += sun * s * (f_for_light.y * 21.7) * smoothstep(-0.2, 0.5, nl) * ATTENUATION * SPECULAR_AMOUNT;
	} else {
		float s = highlight(nh, lh, ROUGHNESS);
		if (second * skin > 0.5) {
			s = s * 0.70 + highlight(nh, lh, ROUGHNESS * 0.70) * 0.30;
		}
		SPECULAR_LIGHT += sun * (s * f_for_light.y * (1.0 + 20.0 * pow(1.0 - lh, 5.0)) * lit);
	}
}
