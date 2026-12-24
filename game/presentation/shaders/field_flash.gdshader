// Contact flashes: procedural shapes on one quad each. The silhouette carries the meaning, the colour only supports it.
// kind 0 block (dull squashed shock disc, lies across the blow), 1 deflect (single crescent swept to the exit side),
// 2 perfect (two crisp rings and four rays), 3 hit (jagged star), 4 ring (thin pressure ring in a world plane).
// Instance: col 0 direction, col 1.x radius. COLOR = tint, brightness.
shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://presentation/shaders/vfx_field.gdshaderinc"

varying vec2 v_uv;
varying vec4 v_col;
varying vec3 v_k;     // life phase, kind, seed

void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	float k = age / INSTANCE_CUSTOM.y;
	if (age < 0.0 || k >= 1.0) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	} else {
		float kind = INSTANCE_CUSTOM.z;
		vec3 p = MODEL_MATRIX[3].xyz;
		vec3 d = normalize(MODEL_MATRIX[0].xyz);
		float r = MODEL_MATRIX[1].x;
		vec2 c = VERTEX.xy * 2.0;
		vec3 vp;
		if (kind < 0.5 || kind > 3.5) {
			vec3 t = normalize(cross(abs(d.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0), d));
			vec3 b = cross(d, t);
			// never edge-on: lean the disc a third of the way toward the camera
			vec3 cam = normalize(INV_VIEW_MATRIX[3].xyz - p);
			vec3 n = kind < 0.5 ? normalize(-d * sign(dot(-d, cam) + 0.001) + cam * 0.7) : d;
			t = normalize(cross(abs(n.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0), n));
			b = cross(n, t);
			vp = (VIEW_MATRIX * vec4(p + (t * c.x + b * c.y) * r, 1.0)).xyz;
		} else {
			vp = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
			vec2 u = (mat3(VIEW_MATRIX) * d).xy;
			u = length(u) > 0.08 ? normalize(u) : vec2(0.0, 1.0);
			vp.xy += (u * c.y + vec2(u.y, -u.x) * c.x) * r;
		}
		vp *= 1.0 - 0.30 / max(length(vp), 1.0);     // toward the eye, so a fighter's own arm never hides it
		v_uv = c;
		v_col = COLOR;
		v_k = vec3(k, kind, INSTANCE_CUSTOM.w);
		VERTEX = vp;
		POSITION = PROJECTION_MATRIX * vec4(vp, 1.0);
	}
}

float ringf(float r, float at, float w) {
	float fw = max(fwidth(r), 0.0005);
	return 1.0 - smoothstep(max(w - fw, 0.0), w + fw, abs(r - at));
}

void fragment() {
	float k = v_k.x;
	float r = length(v_uv);
	float an = atan(v_uv.x, v_uv.y);     // 0 = along the direction
	float e = 1.0 - pow(1.0 - k, 3.0);
	float light = 0.0;     // additive energy
	float body = 0.0;      // covering matter
	if (v_k.y < 0.5) {
		float edge = 0.35 + 0.55 * e;
		float disc = smoothstep(edge, edge - 0.10, r) * smoothstep(edge * 0.35, edge, r);
		float notch = 0.65 + 0.35 * sin(an * 7.0 + v_k.z * 40.0) * sin(an * 3.0 + v_k.z * 17.0);
		body = disc * notch * (1.0 - k) * 0.75;
		light = body * 0.55;
	} else if (v_k.y < 1.5) {
		// crescent: thick on the exit side, tapering to nothing behind; it sweeps outward
		vec2 q = v_uv - vec2(0.0, -0.32);
		float qr = length(q);
		float qa = atan(q.x, q.y);
		float span = smoothstep(1.55, 0.2, abs(qa + (0.7 - 1.4 * e)));
		float at = 0.62 + 0.42 * e;
		light = smoothstep(0.16 * span, 0.0, abs(qr - at)) * span * (1.0 - k) * 1.5;
		body = light * 0.35;
	} else if (v_k.y < 2.5) {
		float a = 0.30 + 0.52 * e;
		float broken = 0.55 + 0.45 * sin(an * 5.0 + v_k.z * 30.0) * sin(an * 2.0 - v_k.z * 11.0);   // thick and thin like a struck gong, not a drawn circle
		light = ringf(r, a, 0.010 + 0.016 * broken) * (0.7 + 0.7 * broken);
		light += smoothstep(0.12, 0.0, abs(r - a)) * 0.16;
		// short uneven splinters thrown off the rim (never through the centre: that would read as a crosshair)
		float sp = abs(sin(an * 4.5 + v_k.z * 50.0)) * 0.6 + abs(sin(an * 2.0 + v_k.z * 23.0)) * 0.4;
		sp = sp * sp * sp;
		sp = sp * sp * sp * sp;
		float ray = sp * smoothstep(a - 0.02, a + 0.01, r) * smoothstep(a + 0.02 + 0.30 * sp, a, r);
		light += ray * 1.5;
		light += exp(-r * r * 60.0) * exp(-k * 9.0) * 1.6;
		light *= (1.0 - k) * (1.0 - k * 0.3);
		body = light * 0.30;
	} else if (v_k.y < 3.5) {
		float n = 0.0;
		float s = an * 3.5 + v_k.z * 30.0;
		n = abs(sin(s)) * 0.55 + abs(sin(s * 2.3 + 1.7)) * 0.45;
		float reach = mix(0.16, 1.0, n * n * n * n * n) * (0.55 + 0.45 * e);
		float spike = smoothstep(reach, reach * 0.25, r) * smoothstep(0.55 * k, 0.55 * k + 0.25, r + 0.18 * (1.0 - k));
		light = (spike * spike * 1.25 + exp(-r * r * 40.0) * (1.0 - k)) * (1.0 - k);
		body = light * 0.18;
	} else {
		float a = 0.15 + 0.80 * e;
		float fall = smoothstep(a - 0.30, a, r) * (1.0 - smoothstep(a, a + 0.02, r));
		light = (fall * 0.35 + ringf(r, a, 0.006) * 0.5) * (1.0 - k);
		body = light * 0.4;
	}
	ALBEDO = v_col.rgb * v_col.a * light;
	ALPHA = clamp(body, 0.0, 1.0);
}
