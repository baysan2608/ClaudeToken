// Crackling aim line: a thin camera-facing ribbon from p_from to p_to (world space) with quantised
// electric jitter that calms down as the charge completes, plus a corona at the source: a hot dot from which short arcs
// snap outward, more and longer as the charge fills. That corona is the warning before a strike, so it is never scaled down.
// Mesh: line vertices UV = (side 0/1, along 0..1), COLOR.a = 0; glow quad vertices COLOR.a = 1 with
// UV = corner (0/1, 0/1). Premultiplied: a dark blue sheath keeps it readable on sunlit stone. One draw call.
shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, fog_disabled;

uniform vec3 p_from = vec3(0.0);
uniform vec3 p_to = vec3(0.0, 0.0, -3.0);
uniform float charge : hint_range(0.0, 1.0) = 0.0;
uniform float intensity = 1.0;
uniform float expo = 1.0;            // see vfx_common.gdshaderinc
uniform vec3 core_color = vec3(0.86, 0.94, 1.0);
uniform vec3 halo_color = vec3(0.10, 0.20, 1.0);

varying float v_across;
varying float v_s;
varying float v_glow;
varying vec2 v_corner;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void vertex() {
	vec3 dir = p_to - p_from;
	float len = max(length(dir), 1e-4);
	dir /= len;
	v_glow = COLOR.a;
	if (COLOR.a > 0.5) {
		vec2 c = UV * 2.0 - 1.0;
		float size = 0.16 + 0.24 * charge;
		vec3 wp = p_from + (INV_VIEW_MATRIX[0].xyz * c.x + INV_VIEW_MATRIX[1].xyz * c.y) * size;
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
		v_corner = c;
		v_across = 0.0;
		v_s = 0.0;
	} else {
		float s = UV.y;
		vec3 center = p_from + dir * len * s;
		vec3 to_cam = CAMERA_POSITION_WORLD - center;
		vec3 side = cross(dir, to_cam);
		side = side / max(length(side), 1e-5);
		vec3 up2 = cross(dir, side);
		float step_t = floor(TIME * 26.0);
		float env = sin(3.14159 * s);
		float amp = mix(0.12, 0.018, charge);
		float n1 = hash11(floor(s * 22.0) + step_t * 1.7) - 0.5;
		float n2 = hash11(floor(s * 22.0) + step_t * 2.3 + 7.0) - 0.5;
		// interpolate between the stepped noise values to keep the line continuous
		float fs = fract(s * 22.0);
		float m1 = hash11(floor(s * 22.0) + 1.0 + step_t * 1.7) - 0.5;
		float m2 = hash11(floor(s * 22.0) + 1.0 + step_t * 2.3 + 7.0) - 0.5;
		n1 = mix(n1, m1, fs);
		n2 = mix(n2, m2, fs);
		center += (side * n1 + up2 * n2) * 2.0 * amp * env;
		float hw = mix(0.022, 0.050, charge) * (0.5 + 0.5 * env);
		hw = max(hw, length(to_cam) * 0.0028);
		float sd = UV.x * 2.0 - 1.0;
		center += side * sd * hw;
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(center, 1.0);
		v_across = sd;
		v_s = s;
		v_corner = vec2(0.0);
	}
}

void fragment() {
	float step_t = floor(TIME * 26.0);
	if (v_glow > 0.5) {
		float r = length(v_corner);
		float ang = atan(v_corner.y, v_corner.x);
		float dot_c = 1.0 - smoothstep(0.08, 0.22, r);
		float halo = exp(-r * r * 9.0) * (1.0 - smoothstep(0.8, 1.0, r));
		// arcs: five spokes, each redrawn at its own angle and length 26 times a second, bent by a stepped wiggle
		float arcs = 0.0;
		float thick = 0.0;
		for (int i = 0; i < 5; i++) {
			float id = float(i) * 7.3 + step_t;
			float a0 = 6.2831853 * (float(i) / 5.0 + 0.16 * hash11(id));
			float reach = (0.40 + 0.55 * hash11(id + 3.1)) * (0.45 + 0.55 * charge) * step(hash11(id + 9.7), 0.35 + 0.65 * charge);
			float bend = (hash11(floor(r * 7.0) + id * 1.9) - 0.5) * 0.55;
			float da = abs(mod(ang - a0 - bend + 3.14159265, 6.2831853) - 3.14159265) * max(r, 0.05);
			float inside = (1.0 - smoothstep(reach * 0.8, reach, r)) * smoothstep(0.02, 0.10, r);
			arcs = max(arcs, (1.0 - smoothstep(0.012, 0.045, da)) * inside);
			thick = max(thick, (1.0 - smoothstep(0.03, 0.14, da)) * inside);
		}
		float up = 0.55 + 0.45 * charge;
		ALBEDO = (core_color * (dot_c * 2.6 + arcs * 2.2) + halo_color * (halo * 0.9 + thick * 0.8)) * up * intensity * expo;
		ALPHA = clamp(dot_c + arcs * 0.7 + halo * 0.55 + thick * 0.6, 0.0, 0.88) * up;
	} else {
		float x = abs(v_across);
		float core = 1.0 - smoothstep(0.10, 0.36, x);
		float halo = (1.0 - x) * (1.0 - x);
		// travelling crackle dashes
		float dash = 0.55 + 0.45 * hash11(floor(v_s * 60.0) + step_t * 3.1);
		float fade = smoothstep(0.0, 0.08, v_s) * (1.0 - smoothstep(0.88, 1.0, v_s));
		float b = (0.30 + 0.70 * charge) * dash * fade * intensity;
		ALBEDO = (core_color * core * 2.4 + halo_color * halo * 0.8) * b * expo;
		ALPHA = clamp((core * 0.7 + halo * 0.75) * b, 0.0, 0.88);
	}
}
