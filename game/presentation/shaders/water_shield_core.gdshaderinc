// Guarding water: a curved sheet thrown up in front of the fighter, falling in two or three heavy folds inside an unbroken lip of
// foam; the middle is thin enough to see the opponent through. VERTEX = unit dome patch,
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
	float facing = dot(n0, v);
	float r = length(v_c);
	// water falls: everything slides down the sheet. Two or three heavy folds wander slowly, finer ripples run faster on them.
	float drift = texture(flow_tex, vec2(v_c.x * 0.16 + 0.2, v_c.y * 0.09 + flow * 0.13)).r - 0.5;
	float ph = v_c.x * 5.0 + drift * 5.0 + 0.7 * sin(flow * 0.8);
	float fold = sin(ph) * 0.7 + sin(ph * 1.9 + 1.3) * 0.3;
	float slope = cos(ph) * 0.7 + cos(ph * 1.9 + 1.3) * 0.57;
	vec4 a = texture(flow_tex, vec2(v_c.x * 0.50, v_c.y * 0.20 + flow * 0.42));
	vec4 b = texture(flow_tex, vec2(v_c.x * 0.85 + 0.4, v_c.y * 0.30 + flow * 0.62));
	vec2 rip = (a.rg + b.rg - 1.0);
	// up in view space, so the folds light correctly from any side
	vec3 across = normalize(cross(VIEW_MATRIX[1].xyz, n0) + vec3(1e-4, 0.0, 0.0));
	vec3 n = normalize(n0 + across * (slope * 0.28 + rip.x * 0.20) + VIEW_MATRIX[1].xyz * rip.y * 0.10);
	// rim: one unbroken lip of foam, a little uneven, shedding downward at the sides
	float ang = atan(v_c.y, v_c.x);
	float rim = 0.93 + 0.030 * sin(ang * 3.0 + flow * 1.3) + 0.022 * sin(ang * 7.0 - flow * 2.1) + 0.02 * (a.b - 0.5);
	float inside = 1.0 - smoothstep(rim - 0.035, rim + 0.01, r);
	float lip = smoothstep(rim - 0.20, rim - 0.05, r);
	float foam = lip * (0.52 + 0.42 * b.b) + smoothstep(0.72, 1.0, fold) * smoothstep(0.30, 0.85, a.b * 0.7 + b.b * 0.4) * 0.34;
	if (hit01 > 0.0) {
		float d = distance(v_c, hit_at);
		foam += exp(-(d - hit01 * 1.8) * (d - hit01 * 1.8) * 49.0) * (1.0 - hit01) * 0.7;
	}
	float thick = 0.20 + 0.16 * (fold * 0.5 + 0.5) + 0.34 * lip;
	vec3 sun_v = normalize(mat3(VIEW_MATRIX) * sun_dir);
	vec4 w = water_shade(n, v, SCREEN_UV, thick, 0.016, clamp(foam, 0.0, 0.92), b.a * 0.7, sun_v, normalize(VIEW_MATRIX[1].xyz));
	// clear blue of the element, carried by the folds: reads as a guard from behind without hiding the opponent
	float lit = 0.40 + 0.60 * clamp(dot(n, sun_v) * 0.5 + 0.5, 0.0, 1.0);
	vec3 blue = vec3(0.075, 0.37, 0.62) * lit * (0.62 + 0.38 * fold);
	ALBEDO = mix(w.rgb, blue * sun_color * 0.75, (0.36 + 0.18 * fold) * (1.0 - clamp(foam, 0.0, 1.0)));
	// seen edge-on the two halves of the bowl overlap: let the grazing parts go instead of stacking them into a hard band
	ALPHA = clamp(w.a * inside * mix(0.30, 1.0, smoothstep(0.08, 0.50, facing)) * mix(0.90, 1.0, lip), 0.0, 1.0);
}
