// Contact flashes: procedural shapes on one quad each. The silhouette carries the meaning, the colour only supports it.
// kind 0 block (dull squashed shock disc, lies across the blow), 1 deflect (single crescent swept to the exit side),
// 2 perfect (a struck ring that breaks into six arcs), 3 hit (jagged star), 4 ring (soft uneven pressure front in a world plane).
// Instance: col 0 direction, col 1.x radius. COLOR = tint, brightness.
shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://presentation/shaders/vfx_field.gdshaderinc"

varying vec2 v_uv;
varying vec4 v_col;
varying vec3 v_k;     // life phase, kind, seed
varying flat float v_seed;     // the same seed, not interpolated: safe to hash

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
		v_seed = INSTANCE_CUSTOM.w;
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
		// a struck rim, not a drawn circle: six uneven arcs of hot matter that thin out and drift apart as they fly
		float sd = v_k.z * 40.0;
		float seg = (an / 6.2831853 + 0.5) * 6.0 + 0.32 * sin(an * 2.0 + sd) + 0.17 * sin(an * 3.0 - sd * 1.7);
		float cell = floor(seg);
		float h1 = field_hash(mod(cell, 6.0) * 0.13 + 0.1, v_seed + 0.37);
		float mid = abs(fract(seg) - 0.5) * 2.0;                         // 0 in the middle of an arc, 1 at a break
		float cut = 1.0 - mix(-0.16, 0.45 + 0.35 * h1, smoothstep(0.08, 1.0, k));
		float arc = 1.0 - smoothstep(cut - 0.16, cut + 0.02, mid);
		float a = 0.30 + (0.40 + 0.16 * h1) * e;
		float rough = sin(an * 23.0 + sd) * 0.4 + sin(an * 41.0 - sd * 2.0) * 0.3 + sin(an * 9.0 + sd * 3.0) * 0.5;
		float thick = (0.014 + 0.036 * (0.5 + 0.5 * sin(an * 5.0 + sd)) * (0.6 + 0.4 * h1)) * (1.0 - mid * 0.7) * (1.0 - k * 0.55);
		float rr = r - a - rough * 0.006;
		light = (1.0 - smoothstep(thick * 0.35, thick + 0.010, abs(rr))) * arc * (0.45 + 0.75 * h1 + 0.25 * rough);
		light += smoothstep(0.10, 0.0, abs(rr)) * arc * 0.10;
		// splinters: hair-thin sparks leaving the rim along its normal
		float si = floor((an / 6.2831853 + 0.5) * 34.0);
		float sf = abs(fract((an / 6.2831853 + 0.5) * 34.0) - 0.5) * 2.0;
		float sh = field_hash(si * 0.031, v_seed + 0.71);
		float r0 = a + 0.02 + 0.10 * e * sh;
		float r1 = r0 + 0.05 + 0.17 * sh * (1.0 - k);
		light += step(0.62, sh) * (1.0 - smoothstep(0.0, 0.16, sf)) * smoothstep(r0 - 0.01, r0 + 0.01, r) * (1.0 - smoothstep(r0, r1, r)) * 1.3;
		light += exp(-r * r * 60.0) * exp(-k * 9.0) * 1.6;
		light *= 1.0 - smoothstep(0.25, 1.0, k);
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
		light = fall * (0.30 + 0.25 * sin(an * 3.0 + v_k.z * 30.0)) * (1.0 - k);
		body = light * 0.4;
	}
	ALBEDO = v_col.rgb * v_col.a * light;
	ALPHA = clamp(body, 0.0, 1.0);
}
