// Trees of the open land (WildThings): bark and twig cards on one sheet, as env_foliage reads them (COLOR.a how open to the sky, UV2.x sway, UV2.y
// tint, below 0 bark). INSTANCE_CUSTOM: how burnt, its mesh, a tone of its own, whether it burns. Burnt trees lose their leaves card by card.
shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled, specular_disabled, alpha_to_coverage;

#include "wild_common.gdshaderinc"
#include "env_push.gdshaderinc"
#include "env_wind.gdshaderinc"

uniform sampler2D albedo_tex : source_color, repeat_disable, filter_linear_mipmap;
uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 through = vec3(0.0);
uniform float wind = 1.0;
uniform vec2 fades = vec2(0.0, 9000.0);      // m from the lens at which this level of detail comes and goes
uniform vec4 storm = vec4(0.0);              // x, z, reach, how strong: a storm that walks (GreatFx)

varying mediump vec4 v_air;
varying mediump vec3 v_gi;
varying mediump vec3 v_tint;
varying mediump vec4 v_glow;
varying mediump float v_there;
varying mediump float v_burnt;
varying highp vec3 v_at;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = distance(foot.xz, eye.xz);
	v_there = smoothstep(fades.x - 3.0, fades.x + 0.5, d) * (1.0 - smoothstep(fades.y - 0.5, fades.y + 3.0, d));
	if (fades.x <= 0.0) v_there = 1.0 - smoothstep(fades.y - 0.5, fades.y + 3.0, d);
	float leaf = step(0.0, UV2.y);
	float lot = fract(UV2.y * 57.31 + 0.13);
	v_burnt = INSTANCE_CUSTOM.x;
	float gone = leaf * step(lot, v_burnt * 1.15 - 0.05);
	float up = MODEL_MATRIX[1].y / length(MODEL_MATRIX[1].xyz);      // 1: it stands
	float t = TIME * (0.9 + 0.6 * wind);
	float gust = env_gust(foot, TIME);
	float s = sin(t * 1.3 + w.x * 0.7 + w.z * 0.9) * 0.6 + sin(t * 2.9 + w.x * 2.1 + w.y * 1.3) * 0.4;
	float quick = sin(t * 6.1 + w.x * 5.3 + w.y * 4.1) * sin(t * 3.7 + w.z * 4.7 + w.y * 2.3);
	vec3 off = (vec3(0.8, 0.12, -0.35) * s * 0.035 + vec3(0.3, 0.5, 0.4) * quick * 0.03 * gust) * UV2.x * (0.45 + 0.9 * gust);
	float limb = min(UV2.x * 2.2, 1.0);
	off += limb * limb * vec3(WIND.x, -0.12, WIND.y) * (0.55 * gust + 0.25 * sin(t * 0.75 + dot(foot.xz, vec2(0.13, 0.17)))) * 0.13;
	float tall = max(w.y - foot.y, 0.0);
	off.xz += WIND * tall * tall * 0.0011 * (0.3 + gust + 0.3 * sin(t * 0.9 + foot.x));
	vec3 drift;
	vec4 thrown = env_pushed(w, drift);
	off += thrown.xyz * (UV2.x * 0.5 + tall * tall * 0.010);
	if (storm.w > 0.0) {      // they lean into it and are shaken
		vec2 to = storm.xy - foot.xz;
		float r = length(to);
		float k = storm.w * (1.0 - smoothstep(0.2 * storm.z, storm.z * 1.7, r));
		vec2 n = to / max(r, 1.0);
		vec2 round_ = vec2(n.y, -n.x);
		off.xz += (round_ * 0.7 + n * 0.5) * k * tall * tall * 0.020 * (1.0 + 0.22 * sin(t * 7.0 + foot.x * 3.0));
		off += vec3(quick, s, -quick) * k * UV2.x * 0.30;
	}
	off *= up > 0.9 ? 1.0 : UV2.x;
	VERTEX += transpose(mat3(MODEL_MATRIX)) * off / dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	VERTEX = mix(VERTEX, vec3(0.0, 1.0, 0.0), gone);
	w += off;
	v_at = w;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	if (fades.x <= 0.0) v_there *= smoothstep(0.7, 3.0, distance(w, cam));      // what hangs right before the lens gives way
	v_air = wild_air(w, cam);
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float open_sky = COLOR.a;
	float behind = clamp(dot(normalize(w - cam), sun_dir) * 0.5 + 0.5, 0.0, 1.0);
	float own = 0.86 + 0.28 * INSTANCE_CUSTOM.z;
	v_tint = mix(vec3(1.0), mix(vec3(0.86, 0.98, 0.92), vec3(1.20, 1.06, 0.84), clamp(UV2.y, 0.0, 1.0)) * mix(vec3(0.94, 1.0, 0.94), vec3(1.10, 1.0, 0.82), INSTANCE_CUSTOM.z), leaf)
		* mix(0.55, 1.10, open_sky) * own;
	v_tint *= mix(vec3(1.0), vec3(0.10, 0.09, 0.085), (1.0 - leaf) * smoothstep(0.1, 0.8, v_burnt));
	v_tint *= mix(vec3(1.0), vec3(0.42, 0.26, 0.14), leaf * smoothstep(0.0, 0.5, v_burnt));
	v_gi = wild_ambient(n) * open_sky + shadow_fill + bounce_color * 0.10 * max(-n.y, 0.0);
	v_gi += vec3(2.6, 0.55, 0.08) * INSTANCE_CUSTOM.w * smoothstep(0.75, 1.0, sin(t * 5.0 + w.x * 7.0 + w.y * 9.0) * 0.5 + 0.5) * (1.0 - v_burnt) * 1.2;
	v_glow = vec4(through * behind * behind * behind * open_sky * leaf, mix(0.35, 1.0, open_sky));
}

void fragment() {
	if (v_there < 0.99) {
		float lot = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		if (fades.x > 0.0 && distance(v_at.xz, eye.xz) < fades.x + 1.0 ? lot < 1.0 - v_there : lot > v_there) discard;
	}
	mediump vec4 c = texture(albedo_tex, UV, -0.6);
	vec2 px = fwidth(UV) * vec2(textureSize(albedo_tex, 0));
	mediump float lod = max(0.0, 0.5 * log2(max(dot(px, px) * 0.5, 1e-6)));
	mediump float alpha = clamp(c.a * (1.0 + 0.07 * lod), 0.0, 1.0);
	mediump float let_through = c.b * 1.6;
	c.b = min(c.r, c.g) * 0.62;
	mediump vec3 a = mix(c.rgb, vec3(dot(c.rgb, vec3(0.30, 0.59, 0.11))), 0.22) * v_tint;
	ALBEDO = a * v_air.a;
	ALPHA = clamp((alpha - 0.42) / max(fwidth(alpha), 0.06) + 0.5, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	ROUGHNESS = 1.0;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	EMISSION = a * (v_gi + v_glow.rgb * let_through) * v_air.a + v_air.rgb;
}

void light() {
	mediump float nl = clamp((dot(NORMAL, LIGHT) + 0.45) * 0.4756, 0.0, 1.0) * v_glow.w;
	DIFFUSE_LIGHT += LIGHT_COLOR * (ATTENUATION * 0.31831 * nl);
}
