// Flames: simulated flipbook puffs (tex/flame_book.png, 8 x 8 frames: R heat, G density, B/A a second take) that
// ignite, roll and burn out into dark smoke within one premultiplied draw, so fire and its smoke never need two layers.
// Instance: col 0 velocity, col 1 (size0, size1, drag), col 2 (gravity, stretch per m/s, smoke amount). COLOR.a = brightness, COLOR.r = core heat.
shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://presentation/shaders/vfx_common.gdshaderinc"
#include "res://presentation/shaders/vfx_field.gdshaderinc"

uniform sampler2D book : filter_linear_mipmap, repeat_disable;

varying vec2 v_uv;
varying vec3 v_frame;     // frame a, frame b, blend
varying vec4 v_k;         // brightness, smoke, variant, fade
varying float v_life;
varying float v_core;

void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	float k = age / INSTANCE_CUSTOM.y;
	if (age < 0.0 || k >= 1.0) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	} else {
		float seed = INSTANCE_CUSTOM.w;
		Flight f = field_drift(MODEL_MATRIX[3].xyz, MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].z, MODEL_MATRIX[2].x, age);
		float w = seed * 40.0 + age * 9.0;
		f.pos += vec3(sin(w), 0.4 * sin(w * 1.3), cos(w * 0.8)) * 0.05 * MODEL_MATRIX[1].y * k * 4.0;
		float size = mix(MODEL_MATRIX[1].x, MODEL_MATRIX[1].y, 1.0 - (1.0 - k) * (1.0 - k));
		vec3 vp = (VIEW_MATRIX * vec4(f.pos, 1.0)).xyz;
		vec3 vv = mat3(VIEW_MATRIX) * f.vel;
		float sp = length(vv.xy);
		float along = smoothstep(0.3, 1.6, sp * step(0.001, MODEL_MATRIX[2].y));
		vec2 up = normalize(mix(vec2(sin((seed - 0.5) * 1.1), cos((seed - 0.5) * 1.1)), vv.xy / max(sp, 0.001), along) + vec2(0.0001, 0.0));
		float st = 1.0 + min(sp * MODEL_MATRIX[2].y, 2.2);
		vec2 c = VERTEX.xy;
		float flip = seed > 0.5 ? -1.0 : 1.0;
		vp.xy += (up * (c.y + 0.12) * st + vec2(up.y, -up.x) * c.x * flip / sqrt(st)) * size * 2.0;
		float fr = 3.0 + 44.0 * pow(k, 0.85);
		float fa = floor(fr);
		v_frame = vec3(fa, min(fa + 1.0, 63.0), fr - fa);
		v_uv = vec2(UV.x, UV.y);
		float near = smoothstep(0.35, 1.2, -vp.z);
		v_k = vec4(COLOR.a, MODEL_MATRIX[2].z, fract(seed * 17.0) > 0.5 ? 1.0 : 0.0, smoothstep(0.0, 0.05, k) * (1.0 - smoothstep(0.70, 1.0, k)) * near);
		v_life = k;
		v_core = COLOR.r;
		VERTEX = vp;
		POSITION = PROJECTION_MATRIX * vec4(vp, 1.0);
	}
}

vec2 cell(float f) {
	vec2 uv = clamp(v_uv, 0.012, 0.988);
	return (uv + vec2(mod(f, 8.0), floor(f / 8.0))) / 8.0;
}

void fragment() {
	vec4 a = texture(book, cell(v_frame.x));
	vec4 b = texture(book, cell(v_frame.y));
	vec4 t = mix(a, b, v_frame.z);
	vec2 hd = v_k.z > 0.5 ? t.ba : t.rg;
	float heat = clamp(hd.x * 1.15, 0.0, 1.0);
	float dens = clamp(hd.y, 0.0, 1.0);
	// Orange is the colour of the flame; only the densest gas of the first moments (the root of a jet) goes yellow-white.
	float T = heat * mix(1.0, 0.70, smoothstep(0.15, 0.8, v_life));
	float core = smoothstep(0.72, 1.0, heat) * (1.0 - smoothstep(0.05, 0.30, v_life)) * v_core;
	vec3 fire = vfx_blackbody(0.30 + 0.30 * T + 0.30 * core) * smoothstep(0.05, 0.50, heat) * (0.45 + 0.85 * T * T + 0.45 * core);
	float soot = dens * v_k.y * smoothstep(0.12, 0.6, v_life);
	float al = clamp(soot * (1.0 - 0.65 * heat) * 0.75 + smoothstep(0.08, 0.5, heat) * 0.40, 0.0, 1.0);
	ALBEDO = (fire * v_k.x + vec3(0.050, 0.044, 0.040) * soot) * v_k.w;
	ALPHA = al * v_k.w;
}
