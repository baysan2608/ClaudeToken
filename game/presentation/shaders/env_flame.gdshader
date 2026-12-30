// Brazier flame: one upright camera-facing card per fire (MultiMesh), shaped by scrolling noise. No particles.
// Fog is applied here: the engine adds its fog colour to a premultiplied card wherever ALPHA is 0, which draws the whole card as a pale box.
// Premultiplied: the body covers what is behind it, so it stays orange in front of a bright sky; halo and embers only add light.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "env_common.gdshaderinc"

uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform float power = 1.0;
uniform float motion : hint_range(0.0, 1.0) = 1.0;    // 0 drops the embers

uniform vec4 sunk = vec4(0.0);          // how far the north, east, south and west side of the court have sunk (ArenaView._sink_sides) ...
uniform float rim = 1e4;                // ... and how far out a fire has to stand to go with them

varying float v_ph;
varying float v_power;
varying float v_rise;
varying mediump vec4 v_fog;
varying mediump float v_on;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec4 gone = sunk * step(vec4(rim), vec4(-o.z, o.x, o.z, -o.x));
	v_on = 1.0 - max(max(gone.x, gone.y), max(gone.z, gone.w));
	v_ph = o.x * 0.37 + o.z * 0.73;
	// drawn at (ArenaView.burn) it lies over towards the hands, the tip furthest: a pulled flame gets longer and lower
	v_power = INSTANCE_CUSTOM.x;
	v_rise = INSTANCE_CUSTOM.w;
	vec2 lean = INSTANCE_CUSTOM.yz;
	float up = max(VERTEX.y, 0.0) / 1.6;
	vec3 w = o + right * VERTEX.x * s + vec3(lean.x, 0.0, lean.y) * up * s + vec3(0.0, VERTEX.y * s * (1.0 - min(0.28 * length(lean) * up, 0.5)), 0.0);
	v_fog = env_fog(w, INV_VIEW_MATRIX[3].xyz);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}

float hash(float n) {
	return fract(sin(n) * 43758.5453);
}

void fragment() {
	// card space in metres (at scale 1): x across, y up from the embers
	vec2 u = vec2((UV.x * 2.0 - 1.0) * 0.55, (1.0 - UV.y) * 1.70 - 0.10);
	float t = TIME + v_ph * 7.0;
	float n = texture(grunge_tex, vec2(u.x * 0.30 + v_ph, u.y * 0.17 - t * 0.36)).r - 0.5;
	float n2 = texture(grunge_tex, vec2(u.x * 0.85 - v_ph, u.y * 0.34 - t * 0.74)).a - 0.5;
	float hgt = (0.86 + 0.16 * sin(t * 5.1) * sin(t * 3.3 + 1.0)) * mix(0.10, 1.0, v_rise) * mix(0.62, 1.0, min(v_power, 1.0)) * (1.0 + 0.35 * max(v_power - 1.0, 0.0));
	float on = smoothstep(0.0, 0.12, v_power) * smoothstep(0.0, 0.08, v_rise);
	float y = clamp(u.y / hgt, 0.0, 1.0);
	// a bed as wide as the bowl that gathers into one leaning tongue; the noise bends it but never cuts an island loose
	float x = u.x + n * 0.34 * y * (1.2 - y) + n2 * 0.10 * y;
	float w = mix(0.38, 0.25, smoothstep(0.0, 0.35, y)) * pow(1.0 - y, 0.85) * (1.0 + n2 * 0.6 * (1.0 - y));
	float side = abs(sin(x * 15.0 + n * 9.0)) * 0.10 * (1.0 - smoothstep(0.05, 0.35, y));     // small licks along the rim
	float f = clamp(1.0 - abs(x) / max(w + side, 0.004), 0.0, 1.0) * step(0.001, 1.0 - y) * smoothstep(-0.06, 0.03, u.y);
	float body = smoothstep(0.02, 0.30, f);
	float heat = clamp(f * 1.25 * (1.0 - 0.75 * y) + n * 0.25, 0.0, 1.0);
	vec3 c = mix(vec3(0.42, 0.040, 0.002), vec3(0.95, 0.20, 0.008), smoothstep(0.05, 0.42, heat));
	c = mix(c, vec3(1.55, 0.80, 0.10), smoothstep(0.45, 0.85, heat));
	c *= mix(0.55, 1.0, min(v_power, 1.0)) + 0.55 * max(v_power - 1.0, 0.0);
	float a = body * mix(0.97, 0.85, y) * on;
	vec3 col = c * a;
	// halo
	float d = length(vec2(u.x, (u.y - 0.30) * 0.75)) / 0.55;
	col += lamp_color * 0.12 * pow(max(1.0 - d, 0.0), 2.0) * v_power * v_rise;
	// put out: a last red in the coals
	col += vec3(0.34, 0.020, 0.002) * (1.0 - on) * smoothstep(0.34, 0.10, length(vec2(u.x, (u.y + 0.01) * 4.0))) * (0.55 + 0.45 * n2) * (0.8 + 0.2 * sin(t * 1.3));
	// three embers riding the draught
	for (int i = 0; i < 3; i++) {
		float k = float(i);
		float life = t * (0.42 + 0.11 * k) + k * 0.37;
		float id = floor(life); life -= id;
		float r = hash(id * 7.3 + k * 3.1 + v_ph);
		vec2 e = vec2((r - 0.5) * 0.34 + sin(life * 6.0 + r * 9.0) * 0.07 + life * life * 0.12, 0.25 + life * 1.25);
		float spark = 1.0 - smoothstep(0.004, 0.015, length((u - e) * vec2(1.0, 0.7)));
		col += vec3(2.2, 0.75, 0.16) * spark * (1.0 - life) * motion * on * min(v_power, 1.0);
	}
	ALBEDO = (col * power * v_fog.a + v_fog.rgb * a) * v_on;
	ALPHA = a * v_on;
}
