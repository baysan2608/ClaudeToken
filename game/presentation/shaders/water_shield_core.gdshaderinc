// Guarding water: a curved sheet thrown up in front of the fighter. Water climbs from the bottom edge, folds over the rim as
// foam and falls back at the sides; the middle is thin enough to see the opponent through. VERTEX = unit dome patch,
// UV = (-1..1, -1..1) across the sheet.
#include "res://presentation/shaders/water_surface.gdshaderinc"
uniform float flow = 0.0;
uniform float open01 = 1.0;      // spreads out from the centre when raised
uniform float hit01 = 0.0;       // impact ripple phase 0..1 (0 = none)
uniform vec2 hit_at = vec2(0.0);

varying vec2 v_c;

void vertex() {
	vec2 c = UV;
	float o = open01;
	float ripple = sin(c.y * 7.0 - flow * 9.0 + sin(c.x * 4.0 + flow * 2.0)) * 0.018 + sin(c.x * 9.0 + flow * 5.0) * 0.012;
	if (hit01 > 0.0) {
		float d = distance(c, hit_at);
		ripple += sin((d - hit01 * 1.8) * 16.0) * exp(-(d - hit01 * 1.8) * (d - hit01 * 1.8) * 16.0) * 0.10 * (1.0 - hit01);
	}
	VERTEX = VERTEX * vec3(o, o, 1.0) + NORMAL * ripple;
	v_c = c;
}

void fragment() {
	vec3 v = normalize(VIEW);
	vec3 n0 = normalize(NORMAL);
	if (dot(n0, v) < 0.0) {
		n0 = -n0;
	}
	float r = length(v_c);
	vec4 a = texture(flow_tex, vec2(v_c.x * 0.42 + 0.1 * v_c.y * v_c.x, v_c.y * 0.42 - flow * 0.55));
	vec4 b = texture(flow_tex, vec2(v_c.x * 0.70 + 0.4, v_c.y * 0.70 - flow * 0.85));
	float ang = atan(v_c.y, v_c.x);
	float rim_n = 0.075 * sin(ang * 5.0 + flow * 2.0) + 0.05 * sin(ang * 11.0 - flow * 3.1) + 0.05 * (a.b - 0.5);
	float rim = 0.83 + rim_n;
	float inside = 1.0 - smoothstep(rim - 0.02, rim, r);
	// the rim breaks into fingers that thin out before they let go
	inside *= 1.0 - smoothstep(rim - 0.16, rim, r) * smoothstep(0.55, 0.25, a.b) * 0.9;
	vec2 rip = (a.rg + b.rg - 1.0);
	vec3 n = normalize(n0 + vec3(rip * 0.55, 0.0));
	float edge = smoothstep(rim - 0.26, rim - 0.02, r);
	float lace = smoothstep(0.42, 0.90, a.b * 0.75 + b.b * 0.35 + 0.22 * edge);
	float foam = edge * edge * lace * 0.80 + smoothstep(0.84, 0.99, b.b) * 0.16;
	if (hit01 > 0.0) {
		float d = distance(v_c, hit_at);
		foam += exp(-(d - hit01 * 1.8) * (d - hit01 * 1.8) * 49.0) * (1.0 - hit01) * 0.7;
	}
	float thick = 0.10 + 0.50 * edge + 0.14 * a.b;
	vec4 w = water_shade(n, v, SCREEN_UV, thick, 0.045, foam, b.a, normalize(mat3(VIEW_MATRIX) * sun_dir), normalize(VIEW_MATRIX[1].xyz));
	ALBEDO = w.rgb;
	ALPHA = w.a * inside;
}
