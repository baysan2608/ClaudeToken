// What the Quiet Hour shows (FindsView): pictures on floors, walls and water, a line of bronze, water that runs again, wind one can see.
// open: 0 only what gives it away .. 1 as it stays. glow: the moment it opens. hint: somebody is near and it is still closed.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, ambient_light_disabled, fog_disabled, specular_disabled;

#include "env_common.gdshaderinc"
#include "env_light.gdshaderinc"

const int LINE = 0;
const int TILE = 1;
const int MOSAIC = 2;
const int FRESCO = 3;                      // painted on a wall
const int WORDS = 4;                       // light on water
const int PAN = 5;                         // ring that fills with what lies on the step: `each`
const int HUM = 6;                         // wind over a stump: `each`
const int RUN = 7;                         // water out of the sluice
const int CAST = 8;                        // the mould in the iron plate
const int BIRD = 9;
const int GATE = 10;                       // the light between two leaves, and where it falls

uniform int mode = 0;
uniform sampler2D sheet_tex : source_color, repeat_disable, filter_linear_mipmap;
uniform sampler2D flow_tex : hint_default_white, repeat_enable, filter_linear_mipmap;      // RUN: water_ripple, CAST: grunge
uniform vec4 cell = vec4(0.0, 0.0, 1.0, 1.0);      // where on the sheet: corner, size
uniform float open = 0.0;
uniform float hint = 0.0;
uniform float glow = 0.0;
uniform float under = 0.0;                 // MOSAIC: m of clear ice above the picture
uniform float line_m = 34.0;               // LINE
uniform float molten = 0.0;                // CAST
uniform vec4 each = vec4(0.0);             // one value for each piece; COLOR.r * 4 says which

varying vec3 v_way;
varying vec3 v_at;
varying mediump vec4 v_fog;
varying mediump vec3 v_amb;
varying mediump float v_mine;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_at = w;
	v_way = w - INV_VIEW_MATRIX[3].xyz;
	v_fog = env_fog(w, INV_VIEW_MATRIX[3].xyz);
	v_amb = env_ambient(normalize(mat3(MODEL_MATRIX) * NORMAL)) + shadow_fill + bounce_color * 0.10;
	v_mine = each[int(clamp(COLOR.r * 4.0, 0.0, 3.0))];
}

void fragment() {
	mediump vec3 a = vec3(0.0);
	mediump vec3 e = vec3(0.0);
	mediump float k = 0.0;
	float t = TIME;
	if (mode == LINE) {
		float at = UV.y * line_m;
		float edge = 1.0 - smoothstep(0.55, 1.0, abs(UV.x * 2.0 - 1.0));
		float worn = 0.62 + 0.22 * sin(at * 3.1 + sin(at * 1.3) * 2.0);
		float ran = 1.0 - smoothstep(open * line_m - 0.6, open * line_m + 0.001, at);
		a = mix(vec3(0.070, 0.054, 0.036), vec3(0.42, 0.25, 0.10), ran);
		k = edge * mix(worn, 0.95, ran);
		float head = exp(-abs(at - open * line_m) * 1.1) * glow;
		float ember = ran * (0.12 + 0.10 * sin(at * 1.7 - t * 1.6)) * (0.35 + 0.65 * glow);
		e = vec3(1.0, 0.36, 0.09) * (head * 5.0 + ember) * edge;
	} else if (mode == TILE || mode == MOSAIC) {
		vec2 u = UV;
		if (under > 0.0) {                     // the picture lies deeper than the pane it is drawn on
			vec3 d = normalize(v_way);
			u += d.xz / max(-d.y, 0.25) * under * 0.75 / vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz));
		}
		mediump vec4 c = texture(sheet_tex, cell.xy + clamp(u, 0.004, 0.996) * cell.zw);
		vec2 q = abs(u - 0.5) * 2.0;
		a = mix(c.rgb * vec3(0.55, 0.60, 0.52), c.rgb, open);
		if (mode == TILE) {
			// closed: one stone that lies a little deeper than the others, damp, with a dark joint all round
			float far = max(q.x, q.y);
			float inside = 1.0 - smoothstep(0.93, 0.98, far);
			a = mix(vec3(0.020, 0.017, 0.013), a * vec3(0.74, 0.80, 0.86), open);
			k = inside * mix(0.30 + 0.60 * smoothstep(0.80, 0.90, far), 1.0, open);
		} else {
			k = (1.0 - smoothstep(0.94, 0.99, length(q))) * mix(0.16 + 0.55 * c.a, 1.0, open);
		}
		if (under > 0.0) { k *= 0.90; a *= vec3(0.82, 0.95, 1.0); }
		float wink = pow(0.5 + 0.5 * sin(t * 1.3 + (u.x + u.y) * 9.0), 8.0);
		e = vec3(1.0, 0.72, 0.30) * c.a * (0.25 * glow + wink * (0.30 * hint + 0.05 * open)) * v_amb * 2.0;
	} else if (mode == FRESCO) {
		mediump vec4 c = texture(sheet_tex, cell.xy + UV * cell.zw);
		a = c.rgb;
		k = c.a * mix(0.13 + 0.12 * hint, 0.92, open);
		float bolt = smoothstep(0.80, 0.95, min(c.r, c.g)) * open;
		e = c.rgb * k * glow * (0.85 + 0.15 * sin(t * 9.0)) * 1.6 + vec3(0.65, 0.82, 1.0) * bolt * (0.35 + 2.0 * glow + 0.12 * sin(t * 2.3 + v_at.x));
	} else if (mode == WORDS) {
		vec2 u = UV + 0.0045 * vec2(sin(v_at.x * 5.0 + t * 1.1) + sin(v_at.z * 7.0 - t * 0.9), sin(v_at.z * 6.0 + t * 1.3) * 1.6);
		mediump vec4 c = texture(sheet_tex, cell.xy + u * cell.zw);
		k = c.a * (0.95 * open + 0.14 * hint) * smoothstep(0.0, 1.0, open * 2.4 - UV.x * 1.4 + hint);
		float letter = smoothstep(0.35, 0.75, c.a);      // round each letter the water is darker
		e = c.rgb * k * letter * (1.5 + 1.2 * glow) * (v_amb * 1.6 + 0.15);
	} else if (mode == PAN) {
		float r = length(UV * 2.0 - 1.0);
		float ring = smoothstep(0.80, 0.84, r) * (1.0 - smoothstep(0.93, 0.97, r));
		float cup = smoothstep(0.30, 0.33, r) * (1.0 - smoothstep(0.37, 0.40, r));
		float fill = max(v_mine, open);
		float turn = atan(UV.y - 0.5, UV.x - 0.5) * 0.15915 + 0.5;
		a = mix(vec3(0.115, 0.100, 0.066), vec3(0.46, 0.29, 0.11), step(turn, fill));
		k = max(ring, cup) * 0.92;
		e = vec3(1.0, 0.62, 0.22) * ring * step(turn, fill) * (0.10 + 0.9 * glow) * step(0.001, fill);
	} else if (mode == HUM) {
		float x = UV.x * 2.0 - 1.0;
		float up = 1.0 - UV.y;
		float sway = 0.32 * up * sin(up * 7.0 - t * 5.0 + COLOR.r * 20.0) + 0.10 * sin(up * 17.0 - t * 9.0);
		float off = x - sway;
		float bands = exp(-off * off * 60.0 / (0.6 + 2.0 * up)) + 0.5 * exp(-(off - 0.34) * (off - 0.34) * 90.0) * (1.0 - up) + 0.4 * exp(-(off + 0.38) * (off + 0.38) * 90.0) * (1.0 - up);
		k = bands * smoothstep(0.0, 0.10, up) * (1.0 - smoothstep(0.35, 1.0, up)) * (0.42 * v_mine + 0.10 * open + 0.08 * hint);
		e = vec3(0.80, 0.95, 1.0) * k * (v_amb + 0.12 + glow);
		k *= 0.4;
	} else if (mode == RUN) {
		float fall = 1.0 - smoothstep(0.62, 0.72, UV.y);      // over the sill and down the wall; then thin on the paving
		float down = mix(v_at.z * 0.5, v_at.y, fall);
		float streak = smoothstep(0.30, 0.62, texture(flow_tex, vec2(v_at.x * 0.9, down * 0.11 + t * 0.19)).b * 0.6 + texture(flow_tex, vec2(v_at.x * 2.3 + 0.4, down * 0.24 + t * 0.42)).g * 0.4);
		float run = texture(flow_tex, vec2(v_at.x * 0.6, down * 0.35 - t * 0.30 * (1.0 - fall) + t * 0.7 * fall)).r;
		float side = smoothstep(0.0, 0.06, UV.x) * (1.0 - smoothstep(0.94, 1.0, UV.x)) * (1.0 - smoothstep(0.80, 1.0, UV.y + 0.05 * sin(UV.x * 21.0)));
		a = mix(vec3(0.035, 0.075, 0.072), vec3(0.42, 0.55, 0.56), fall * streak * (0.35 + 0.5 * run));
		k = side * smoothstep(UV.y - 0.02, UV.y + 0.02, open * 1.05) * mix(0.42 + 0.10 * run, 0.80, fall) * step(0.001, open);
		e = vec3(0.10, 0.16, 0.17) * v_amb * run * streak * k;
	} else if (mode == CAST) {
		mediump vec4 c = texture(sheet_tex, cell.xy + UV * cell.zw);
		float r = length(UV * 2.0 - 1.0);
		mediump vec2 g = texture(flow_tex, UV * 0.42 + 0.31).rg * 0.6 + texture(flow_tex, UV * 1.1).gr * 0.4;      // coals of the kilns, here a skin that tears
		float crust = smoothstep(0.38, 0.62, g.x + 0.22 * (molten - 0.6) + 0.05 * sin(t * 1.1 + g.y * 14.0));
		float ridge = smoothstep(0.60, 0.95, c.a);
		a = mix(vec3(0.012, 0.010, 0.010) + 0.05 * ridge * vec3(1.0, 0.7, 0.4), c.rgb * 1.25, open);
		k = 1.0 - smoothstep(0.915, 0.945, r);
		float hot = molten * (0.22 + 0.78 * crust);
		e = mix(vec3(0.16, 0.010, 0.001), vec3(0.92, 0.19, 0.018), hot * hot) * hot + vec3(1.0, 0.45, 0.12) * ridge * (0.9 * glow + 0.05 * hint * (0.5 + 0.5 * sin(t * 2.0)));
	} else if (mode == GATE) {
		float x = abs(UV.x * 2.0 - 1.0);
		vec3 day = vec3(1.0, 0.80, 0.52) * (amb_c * 1.6 + 0.55);
		if (COLOR.r < 0.2) {
			float arch = 1.0 - smoothstep(0.97, 1.0, length(vec2(x, max(0.0, 0.46 - UV.y) / 0.46)));
			float gap = 1.0 - smoothstep(open - 0.03, open, x);
			k = arch * gap * step(0.001, open);
			float way = smoothstep(0.60, 0.66, UV.y);                                   // a path runs out under an evening sky
			float side = smoothstep(0.06, 0.16, x - 0.30 * max(UV.y - 0.60, 0.0));
			vec3 air = mix(vec3(0.80, 0.46, 0.20), vec3(1.0, 0.72, 0.40), smoothstep(0.15, 0.62, UV.y));
			vec3 path = mix(vec3(0.62, 0.42, 0.24), vec3(0.24, 0.17, 0.10), side);
			e = mix(air, path, way) * k * (0.52 + 0.20 * amb_c);
		} else {
			float w = open * mix(0.68, 1.0, UV.y);
			k = (1.0 - smoothstep(w * 0.80, w + 0.02, x)) * (1.0 - UV.y) * (1.0 - UV.y) * open * 1.3;
			e = day * k * 0.8;
			a = vec3(0.0);
			k *= 0.2;
		}
	} else {
		float beat = abs(UV.x - 0.5) * 2.0;
		vec2 u = UV + vec2(0.0, 0.030 * beat * beat * sin(t * 2.2));
		mediump vec4 c = texture(sheet_tex, cell.xy + clamp(u, 0.003, 0.997) * cell.zw);
		float spark = 0.62 + 0.38 * sin(t * 7.0 + UV.x * 91.0 + UV.y * 57.0);
		float shown = clamp(glow + 0.16 * open, 0.0, 1.0);
		e = c.rgb * c.a * spark * shown * 2.4;
		k = c.a * shown * 0.3;
	}
	ALBEDO = a * v_fog.a;
	EMISSION = a * v_amb * v_fog.a + e * v_fog.a / max(k, 0.05) + v_fog.rgb;      // `e` as it is to arrive, whatever the cover
	ROUGHNESS = 1.0;
	ALPHA = clamp(k, 0.0, 1.0);
}
