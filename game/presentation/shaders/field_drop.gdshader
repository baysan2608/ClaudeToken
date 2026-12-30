// Droplets: impostor ellipsoids stretched along their flight, opaque-looking with a real highlight.
// kind 0 water (sky-lit, bright rim, sun glint), 1 molten drip (orange core under a dark skin that closes with age).
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

#include "res://presentation/shaders/vfx_common.gdshaderinc"
#include "res://presentation/shaders/vfx_field.gdshaderinc"

uniform vec3 sun_dir = vec3(0.4, 0.6, 0.6);
uniform vec3 sun_color = vec3(1.5, 1.25, 1.0);
uniform vec3 sky_color = vec3(0.34, 0.38, 0.44);

varying vec2 v_uv;
varying vec4 v_col;
varying vec3 v_sun;
varying vec2 v_dir;
varying vec2 v_k;

void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	float life = INSTANCE_CUSTOM.y;
	vec3 p0 = MODEL_MATRIX[3].xyz;
	vec3 v0 = MODEL_MATRIX[0].xyz;
	float g = max(MODEL_MATRIX[2].x, 0.5);
	float floor_y = MODEL_MATRIX[2].y;
	Flight f = field_drift(p0, v0, max(MODEL_MATRIX[1].z, 0.02), g, max(age, 0.0));
	if (age < 0.0 || age >= life || f.pos.y < floor_y - 0.01) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	} else {
		float k = age / life;
		float size = mix(MODEL_MATRIX[1].x, MODEL_MATRIX[1].y, k);
		vec3 vp = (VIEW_MATRIX * vec4(f.pos, 1.0)).xyz;
		vec3 vv = mat3(VIEW_MATRIX) * f.vel;
		vec2 d = vv.xy;
		float sp = length(d);
		d = sp > 0.05 ? d / sp : vec2(0.0, 1.0);
		float wob = 0.12 * sin(INSTANCE_CUSTOM.w * 60.0 + age * 24.0);
		float px = -vp.z * 0.0014;
		float w = max(size * (1.0 - min(sp * 0.045, 0.35)) * (1.0 + wob), px);
		float l = max(size * (1.0 + min(sp * 0.18, 1.35)) * (1.0 - wob), px);
		if (INSTANCE_CUSTOM.z > 0.1 && INSTANCE_CUSTOM.z < 0.5) {       // a string of water, as it leaves a sleeve or a hem
			l = max(size * (2.2 + min(sp * 1.6, 6.0)), px);
			w = max(size * 0.42, px);
		}
		if (INSTANCE_CUSTOM.z > 0.5) {
			l *= 1.0 + min(sp * 0.22, 1.5);      // melt strings out as it falls
			w *= 0.72;
		}
		vec2 c = VERTEX.xy * 2.0;
		vp.xy += d * c.y * l + vec2(-d.y, d.x) * c.x * w;
		v_uv = c;
		v_dir = d;
		v_col = COLOR;
		v_col.a *= clamp(size / px, 0.3, 1.0) * (1.0 - smoothstep(0.8, 1.0, k));
		v_k = vec2(k, INSTANCE_CUSTOM.z);
		v_sun = normalize(mat3(VIEW_MATRIX) * sun_dir);
		VERTEX = vp;
		POSITION = PROJECTION_MATRIX * vec4(vp, 1.0);
	}
}

void fragment() {
	float r2 = dot(v_uv, v_uv);
	float z = sqrt(max(1.0 - r2, 0.0));
	vec2 xy = v_dir * v_uv.y + vec2(-v_dir.y, v_dir.x) * v_uv.x;
	vec3 n = normalize(vec3(xy, z + 0.05));
	float edge = 1.0 - smoothstep(0.80, 1.0, r2);
	if (v_k.y > 0.5) {
		float skin = smoothstep(0.15, 0.9, v_k.x) * (0.4 + 0.6 * z);
		float taper = mix(0.55, 1.0, smoothstep(1.0, -0.6, v_uv.y));
		edge = 1.0 - smoothstep(0.80 * taper, taper, v_uv.x * v_uv.x / (taper * taper) + v_uv.y * v_uv.y);
		// What cools goes under a dark skin from the edge inwards and keeps its orange at the core. A drop that only got colder as a whole
		// went through pure red, and on the floor that is blood.
		float T = mix(0.84, 0.70, v_k.x) * (0.80 + 0.20 * z);
		float hot = smoothstep(0.0, 0.45, z - skin * 1.05 + 0.10);
		ALBEDO = mix(vec3(0.030, 0.025, 0.023) * (0.6 + 0.8 * max(n.y, 0.0)), vfx_blackbody(T) * v_col.rgb * 1.15, hot);
		ALPHA = edge * v_col.a;
	} else {
		// A clear drop turns what is behind it upside down: light from the sky sits in its lower half, the floor in its upper one, and the whole
		// is dark towards its edge. No bright ring: that is a soap bubble.
		vec3 h = normalize(v_sun + vec3(0.0, 0.0, 1.0));
		float glint = pow(max(dot(n, h), 0.0), 90.0) * 5.0 + pow(max(dot(n, normalize(vec3(-v_sun.xy, 0.9))), 0.0), 14.0) * 0.45;
		float low = smoothstep(0.35, -0.75, n.y);
		vec3 c = sky_color * mix(0.42, 1.7, low * low) * mix(0.55, 1.0, z) * v_col.rgb + sun_color * glint;
		ALBEDO = c;
		ALPHA = clamp(edge * v_col.a * (0.22 + 0.36 * low + 0.18 * (1.0 - z) + glint), 0.0, 1.0);
	}
}
