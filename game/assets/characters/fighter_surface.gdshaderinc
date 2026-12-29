// One surface for the whole fighter, so that everything baked into one atlas is one draw call. Skin, cloth, bandage, hair and eye
// each answer light in their own way (light()); what stuff a vertex is made of, and the rest of what it knows, comes from
// fighter_post_import.gd:
//   COLOR    r slot / 8 (skin, cloth_main, cloth_accent, wraps, hair, eye); g, b: eye: height inside the opening (0 lower lid .. 1 upper)
//            and side of the face; hair: which way it is combed, in the tangent frame (0.5, 0.5: cropped, no way). a is free.
//   UV2      metres on cloth and skin; combed hair: round the crown and away from it
//   CUSTOM0  x, y: place in the fold map; z, w: strength of the folds times the way "round the body" in the tangent frame
//   CUSTOM1  x height / 2 in the rest pose, y the way it faces there (0 back .. 1 front), z sheen of the skin, w how thin it is (ears, fingers)
// 5 texture reads on cloth with folds, 4 elsewhere.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray detail_tex : filter_linear_mipmap, repeat_enable;      // rg normal, b shade, a roughness; linen, skin, gauze, hair
uniform sampler2D fold_tex : filter_linear_mipmap, repeat_enable;              // rg normal, b shade
uniform vec4 tint[6] : source_color;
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
uniform float wet_line = 0.0;              // m, how high the pool has reached
uniform float dust = 0.0;                  // on the side that lay on the floor
uniform float dust_side = -1.0;            // -1 the back .. 1 the front
uniform float dust_low = 0.0;              // below the knee
uniform vec3 dust_color = vec3(0.34, 0.29, 0.23);
// ---- eyes: u and v change of the eye's own map per metre to the side and up, blink 0 open .. 1 shut, gaze in metres on the eyeball
uniform vec4 eye_axes = vec4(0.0);
uniform float blink = 0.0;
uniform vec2 gaze = vec2(0.0);

varying vec3 v_tint;
varying vec4 v_is;            // skin, cloth, hair, eye
varying vec4 v_mat;           // reflectance at normal incidence, strength of the detail's normal and shade, gain of the sky sheen
varying vec4 v_fold;
varying vec4 v_own;           // CUSTOM1, the height in metres
varying vec4 v_flow;          // combing direction in view space, w: 1 combed .. 0 cropped
varying vec3 v_near;
varying vec3 v_misc;          // detail layer, handedness of the tangent frame, far
varying vec3 f_for_light;      // set in fragment(): shade of the strand, reflectance, ambient occlusion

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
	vec2 way = (COLOR.gb * 2.0 - 1.0) * v_is.z;
	float combed = step(0.3, length(way));
	v_flow = vec4(normalize(MODELVIEW_NORMAL_MATRIX * (TANGENT * way.x + BINORMAL * way.y) + vec3(0.0, 1e-4, 0.0)), combed);
	bool cropped = slot == 4 && combed < 0.5;
	v_misc = vec3(cropped ? 1.0 : LAYER[slot], sign(dot(cross(NORMAL, TANGENT), BINORMAL)), smoothstep(6.0, 14.0, -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z));
	UV2 *= cropped ? DETAIL_TILES * 0.8 : DETAIL_TILES;       // cropped curls: the net of the skin layer, drawn larger
	if (cropped) {
		v_mat = vec4(v_mat.x * 0.35, 2.0, 0.9, 0.5);
	}
	if (slot == 5) {
		float side = COLOR.b * 2.0 - 1.0;
		UV -= eye_axes.xy * gaze.x * side + eye_axes.zw * gaze.y;
	}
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
	vec3 base = tex * v_tint * (1.0 + det.z * v_mat.z);
	bump += det.xy * v_mat.y;
	// ---- folds of the garment
	float worn = 0.0;
	vec2 at_x = dFdx(v_fold.xy);
	vec2 at_y = dFdy(v_fold.xy);
	if (dot(v_fold.zw, v_fold.zw) > 0.0004) {
		vec3 f = textureGrad(fold_tex, v_fold.xy, at_x, at_y).rgb * 2.0 - 1.0;
		vec2 round_ = v_fold.zw * fold;
		bump += f.x * round_ + f.y * v_misc.y * vec2(round_.y, -round_.x);
		worn = f.z * length(round_);
		base = base * (1.0 + 0.55 * worn) + 0.065 * max(worn, 0.0);        // rubbed pale on the ridges, which only dark dyes show
		ao *= 1.0 + 0.60 * min(worn, 0.0);
	}
	float rough = mix(orm.g * 0.9, 0.55, hair * 0.7);
	rough = mix(rough, 0.54 - 0.12 * sweat, skin) + det.w * 0.45 * (skin + 0.4 * cloth);
	float gloss = mix(1.0 - 0.35 * cloth, v_own.z * (0.45 + 0.55 * sweat), skin);
	if (eye > 0.5) {
		// The lid sweeps down over the ball: skin above its edge, a dark lash line at it.
		float edge = 1.06 - blink * 1.16;
		float shut = smoothstep(edge - 0.02, edge + 0.02, COLOR.g);
		float lash = shut * (1.0 - smoothstep(edge + 0.05, edge + 0.20, COLOR.g)) * step(0.02, blink);
		base = mix(base, tint[0].rgb * (0.86 - 0.62 * lash), shut);
		rough = mix(0.12, 0.55, shut);
		gloss = mix(1.0, 0.3, shut);
		bump *= 1.0 - shut;
		ao = mix(ao, 1.0, shut * 0.5);
	}
	// ---- water: rain takes shoulders and head first, the pool everything below its line. Cloth drinks it and darkens, the pale less
	// than the coloured and the dark least (there is little left to lose); skin and hair carry it.
	float high = v_own.x;
	float wet = clamp(wet_all * mix(0.70, 1.30, smoothstep(0.6, 1.45, high)), 0.0, 1.0);
	wet = max(wet, smoothstep(0.05, -0.04, high - wet_line + 0.05 * det.w) * step(0.01, wet_line)) * (1.0 - eye);
	float pale = clamp(dot(base, vec3(0.33)) * 2.2, 0.0, 1.0);
	base *= 1.0 - wet * (cloth * mix(0.24, 0.50, clamp(pale * 5.0, 0.0, 1.0)) * mix(1.0, 0.50, pale) + 0.34 * hair + 0.07 * skin);
	rough = mix(rough, mix(mix(0.58, 0.80, pale), mix(0.60, 0.30, max(skin, v_flow.w * hair)), skin + hair), wet * 0.9);
	gloss *= 1.0 + wet * (1.4 * skin + 0.8 * hair + 0.5 * cloth * (1.0 - pale));
	// ---- dust of the floor in smudges where the body pressed on it: shoulder blades, seat, heels, the back of the head; and below the knee
	float lay = smoothstep(-0.10, 0.75, (v_own.y * 2.0 - 1.0) * dust_side);
	float press = 0.35 + 0.65 * max(smoothstep(0.16, 0.03, abs(high - 1.34)), smoothstep(0.17, 0.04, abs(high - 0.90)));
	vec2 q = UV2 * 1.3 + high;
	float smudge = 0.5 + 0.25 * (sin(q.x * 1.9 + 1.7 * sin(q.y * 1.3)) + sin(q.y * 2.7 + 1.9 * sin(q.x * 1.1 + 2.0)));
	smudge += 0.16 * sin(q.x * 6.1 + 2.1 * sin(q.y * 4.3)) * sin(q.y * 5.3 + 1.3 * sin(q.x * 7.7));
	float powder = max(dust * lay * press, dust_low * 1.3 * smoothstep(0.55, 0.15, high));
	powder = smoothstep(0.16, 1.05, powder * (0.25 + 1.0 * smudge + 0.30 * worn + 0.9 * det.z)) * (1.0 - wet) * (1.0 - eye);
	base = mix(base, dust_color, powder * (0.50 - 0.14 * skin - 0.18 * hair));
	rough = mix(rough, 1.0, powder * 0.9);
	gloss *= 1.0 - 0.8 * powder;

	bump *= 1.2;
	NORMAL = normalize(TANGENT * bump.x + BINORMAL * bump.y + NORMAL * sqrt(max(1.0 - dot(bump, bump), 0.05)));
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float grazing = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float up = 0.5 + 0.5 * n.y;
	float down = 1.0 - up;
	ALBEDO = base;
	AO = ao;
	AO_LIGHT_AFFECT = 0.10;
	ROUGHNESS = clamp(rough, 0.10, 1.0);
	SPECULAR = clamp(sqrt(v_mat.x * mix(gloss, 0.35, hair) * 6.25), 0.0, 1.0);
	f_for_light = vec3(det.z, v_mat.x * gloss, ao);

	// ---- what the engine's sun and sky do not know of: the floor, the fires, the sky along the edge
	float facing = 0.5 + 0.5 * dot(n, near_dir);
	vec3 e = base * (fill + lift * (0.4 + 0.6 * up) + floor_light * down * (0.4 + 0.6 * down) + v_near * facing * facing);
	e += sheen_color * (base * 0.8 + 0.03) * grazing * grazing * grazing * sheen * up * v_mat.w * 4.0;
	e += cloth * (sheen_color * up + near_color * facing * 0.5) * 0.030 * grazing * sqrt(grazing) * (1.0 - 0.6 * wet);        // the nap of the cloth gives dark clothes their form
	e *= ao;
	float edge_light = smoothstep(0.30, 0.95, grazing);
	e += v_misc.z * (base * far_lift * (0.55 + 0.45 * up) + rim_color * (base * 0.6 + 0.10) * edge_light * (0.25 + 0.75 * up)) * (0.4 + 0.6 * ao);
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
	vec3 w = mix(vec3(0.08 * cloth + 0.15 * hair), vec3(0.42, 0.17, 0.10), skin);
	vec3 soft = clamp((nl + w) / (1.0 + w), 0.0, 1.0);
	soft = pow(soft, 1.0 + w);                 // the wrap must not brighten what already faces the light
	float open = LIGHT_IS_DIRECTIONAL ? in_sun : 0.0;
	float turned = open * skin * smoothstep(0.32, -0.05, nl) * f_for_light.z * f_for_light.z * 0.42;
	vec3 through = vec3(max(ATTENUATION, turned));
	DIFFUSE_LIGHT += sun * through * soft * (1.0 - 0.18 * hair);       // strands shade each other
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
