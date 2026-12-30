// Banners, pennants and awnings: canvas that sways from its fixed edge (UV2.x = freedom), is thrown about by a gust, a blast or a wall coming
// down (env_push), and glows a little when back-lit. Beyond the walls UV2.y is how much ochre is in the dye, COLOR.a how far a fold turns to the light.
shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled, specular_disabled;

#include "env_common.gdshaderinc"
#include "env_push.gdshaderinc"
#include "env_wind.gdshaderinc"

uniform sampler2D albedo_tex : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform float sway = 1.0;          // 0 stops the vertex motion
uniform float wind = 1.0;
uniform float far = 0.0;           // 1: beyond the walls, COLOR.g / .b are the baked key lights (build_far.py), not bounce and lamps
uniform float key_b = 0.0;
uniform float through = 0.38;      // share of the light that passes the weave

const float BACK = 0.05;           // tools/blender_env/check_fit.py holds the banners to this

varying mediump vec4 v_fog;
varying mediump vec3 v_gi;
varying mediump float v_key;
varying mediump float v_age;
varying mediump vec3 v_dye;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float f = UV2.x * sway;
	float ph = w.x * 1.3 + w.z * 1.7;
	float t = TIME * (0.8 + 0.5 * wind);
	float gust = 0.30 + 0.85 * max(env_gust(w, TIME), weather.z);      // the same wave that bends the trees (env_foliage)
	float s = (sin(t * 1.9 + ph + w.y * 2.3) * 0.6 + sin(t * 3.1 + ph * 1.7 - w.y * 3.4) * 0.3) * gust;
	// cloth normals point away from the pole or wall behind: blowing outwards is free, inwards the cloth stops after BACK metres
	vec3 lean = vec3(0.9, 0.0, -0.4) * f * f * 0.010 * gust * wind;
	float into = dot(lean, NORMAL);
	float push = s * f * 0.036 * wind + abs(into);
	// a push throws it outwards; one that comes from in front is thrown back by the wall, so either way the cloth lifts, falls against it and lifts again
	vec3 drift;
	vec4 thrown = env_pushed(w, drift) * f;
	float against = dot(thrown.xyz, NORMAL);
	push += abs(against) * (0.35 + 0.65 * f) * 1.45 + thrown.w * sin(push_clock * 15.0 + w.y * 4.0 + ph * 2.0) * 0.045;
	lean += (thrown.xyz - NORMAL * against) * 0.45;
	push += env_shaken(w) * f * 0.03;            // a blow in the ground goes up its pole
	push = 0.5 * (push - BACK + sqrt((push + BACK) * (push + BACK) + 0.0009)) + 0.5 * (BACK - sqrt(BACK * BACK + 0.0009));
	VERTEX += NORMAL * push + (lean - NORMAL * into);
	VERTEX.y += abs(against) * f * 0.25;
	float shade = 0.92 + 0.08 * clamp(s * f + against * 1.6, -1.0, 1.0);
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_gi = shade * (env_ambient(n) * COLOR.r + (bounce_color * COLOR.g + lamp_color * COLOR.b * COLOR.b * env_flicker(TIME)) * (1.0 - far) + shadow_fill * far);
	v_key = mix(1.0, mix(COLOR.g, COLOR.b, key_b), far);
	v_age = COLOR.a * 0.12 * (1.0 - far);      // no two have hung there equally long
	v_dye = mix(vec3(1.0), mix(vec3(1.0), vec3(1.0, 0.82, 0.56), UV2.y) * (0.40 + COLOR.a), far);
	v_fog = env_fog(w, INV_VIEW_MATRIX[3].xyz);
}

void fragment() {
	mediump vec3 a = texture(albedo_tex, UV).rgb;
	a = mix(a, vec3(dot(a, vec3(0.33, 0.56, 0.11))) * vec3(1.02, 0.98, 0.88) + 0.012, v_age) * v_dye;
	ALBEDO = a * v_fog.a;
	ROUGHNESS = 1.0;
	EMISSION = a * v_gi * v_fog.a + v_fog.rgb;
}

void light() {      // lit on the side that faces the sun, glowing a little on the other
	mediump float nl = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += LIGHT_COLOR * (v_key * ATTENUATION * 0.31831 * (max(nl, 0.0) + through * max(-nl, 0.0)));
}
