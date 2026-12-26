// Flame licks: pointed tongues that rise, tear and burn out into soot inside one premultiplied sprite, so fire and its smoke never need
// two layers. Same gas, same colour script as the jet body (fire_jet.gdshader).
// Instance: col 0 velocity, col 1 (size0, size1, drag), col 2 (gravity, stretch per m/s, smoke amount). COLOR.a = brightness, COLOR.r = core heat.
shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://presentation/shaders/vfx_common.gdshaderinc"
#include "res://presentation/shaders/vfx_field.gdshaderinc"

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec2 v_uv;
varying vec4 v_k;         // brightness, smoke, seed, fade
varying vec3 v_life;      // life 0..1, age s, core heat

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
		float st = 1.10 + min(sp * MODEL_MATRIX[2].y * 0.6, 1.1);
		vec2 c = VERTEX.xy;
		float flip = seed > 0.5 ? -1.0 : 1.0;
		vp.xy += (up * (c.y + 0.12) * st + vec2(up.y, -up.x) * c.x * flip / sqrt(st)) * size * 2.0;
		v_uv = vec2(c.x * 2.0, c.y + 0.5);
		float near = smoothstep(1.4, 3.4, -vp.z);        // a lick that flies past the lens must not fill the picture
		v_k = vec4(COLOR.a, MODEL_MATRIX[2].z, seed, smoothstep(0.0, 0.05, k) * (1.0 - smoothstep(0.80, 1.0, k)) * near);
		v_life = vec3(k, age, COLOR.r);
		VERTEX = vp;
		POSITION = PROJECTION_MATRIX * vec4(vp, 1.0);
	}
}

void fragment() {
	float y = v_uv.y;
	float s = v_k.z * 13.0;
	// a leaf of gas: round at the foot, drawn out to a point that whips from side to side
	float x = v_uv.x + 0.30 * y * y * sin(y * 4.2 - v_life.y * 11.0 + s);
	float half_w = mix(0.74, 0.06, pow(y, 1.25)) * sqrt(smoothstep(-0.02, 0.30, y));
	float thick = clamp(1.0 - abs(x) / max(half_w, 0.02), 0.0, 1.0);
	thick = pow(thick, 0.65) * (1.0 - smoothstep(0.80, 1.0, y));
	float a = texture(noise_tex, vec2(x * 0.30 + s, y * 0.34 - v_life.y * 1.25)).r;
	float b = texture(noise_tex, vec2(x * 0.80 - s, y * 0.75 - v_life.y * 2.10)).r;
	float gas = a * 0.58 + b * 0.42;
	float late = smoothstep(0.50, 1.0, v_life.x);
	float eat = mix(0.06, 0.45, smoothstep(0.15, 1.0, v_life.x)) + 0.20 * y;
	eat += late * (0.55 * y + 0.55 * smoothstep(0.75, 0.15, thick));       // the end comes from the tip and the sides inwards: no leaf shape is left over
	float m = thick * 0.95 + (gas - 0.50) * 2.0 - eat;
	float cover = smoothstep(0.0, 0.45, m);          // a wide ramp: gas thins out, it has no cut edge
	float heat = smoothstep(0.02, 0.85, m) * mix(1.0, 0.66, y) * mix(1.0, 0.42, smoothstep(0.35, 0.95, v_life.x));      // dies by getting darker, not by falling to pieces
	heat *= mix(0.55, 1.0, smoothstep(0.36, 0.62, b * 0.65 + a * 0.35));       // folds in the gas, as in the jet: never one even orange
	float core = smoothstep(0.55, 0.95, heat) * (1.0 - smoothstep(0.45, 0.75, v_life.x)) * v_life.z;
	vec3 fire = vfx_blackbody(0.36 + 0.42 * smoothstep(0.0, 0.90, heat) + 0.18 * core);
	float ash = smoothstep(0.48, 0.85, v_life.x);           // the last third is a wisp of smoke with an ember in it
	fire = mix(fire, vec3(0.120, 0.034, 0.016) * expo, late * (1.0 - 0.5 * heat));      // dark red-brown first,
	fire = mix(fire, vec3(0.050, 0.038, 0.032) * expo, ash * (1.0 - 0.6 * heat));       // then soot
	cover *= 1.0 - 0.35 * ash;
	float soot = smoothstep(0.0, 0.50, thick * 0.9 + (gas - 0.5) - 0.12) * v_k.y * smoothstep(0.20, 0.55, v_life.x) * 0.60 * (1.0 - cover);
	ALBEDO = (fire * cover * 0.92 * v_k.x + vec3(0.050, 0.038, 0.032) * expo * soot) * v_k.w;
	ALPHA = clamp(cover * 0.92 + soot, 0.0, 1.0) * v_k.w;
}
