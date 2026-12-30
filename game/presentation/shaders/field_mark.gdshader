// Residue on the ground: cracks, crater, scorch, wet patch, frost, dust ring, electric web, molten splat.
// One MultiMesh of lifted, lit, alpha-blended quads (tex/marks.png, 4 x 4 atlas: R coverage, G aux, BA normal).
// Instance: col 0 = (radius, yaw, grow time s)  col 1 = surface normal  col 2 = (glow life s, lift, fade-out s)
//           INSTANCE_CUSTOM = (birth, life, atlas tile, seed)  COLOR = tint, opacity
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform;

#include "res://presentation/shaders/vfx_common.gdshaderinc"

uniform float now = 0.0;
uniform vec3 ground_tint = vec3(1.0);        // dust and rubble take the colour of the court's floor (ArenaView.ROCK)
uniform sampler2D mark_tex : filter_linear_mipmap_anisotropic, repeat_disable;

varying vec2 v_uv;
varying vec4 v_col;
varying vec4 v_k;       // x alpha envelope, y glow 0..1, z family, w age
varying float v_seed;
varying vec3 v_n;      // kept apart: the engine flips NORMAL on back faces of cull_disabled quads

void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	float life = INSTANCE_CUSTOM.y;
	if (age < 0.0 || age >= life) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	} else {
		float grow = MODEL_MATRIX[0].z;
		float g = grow > 0.001 ? 1.0 - pow(1.0 - clamp(age / grow, 0.0, 1.0), 3.0) : 1.0;
		float rad = MODEL_MATRIX[0].x * mix(0.35, 1.0, g);
		vec3 n = normalize(MODEL_MATRIX[1].xyz);
		vec3 t = normalize(abs(n.y) < 0.9 ? cross(vec3(0.0, 1.0, 0.0), n) : cross(vec3(0.0, 0.0, 1.0), n));
		vec3 b = cross(n, t);
		float yaw = MODEL_MATRIX[0].y;
		vec3 tx = t * cos(yaw) + b * sin(yaw);
		vec3 bx = cross(tx, n);
		vec2 c = VERTEX.xy * 2.0;
		vec3 p = MODEL_MATRIX[3].xyz + (tx * c.x + bx * c.y) * rad + n * MODEL_MATRIX[2].y;
		float tile = INSTANCE_CUSTOM.z;
		v_uv = (vec2(c.x, c.y) * 0.5 + 0.5 + vec2(mod(tile, 4.0), floor(tile * 0.25))) * 0.25;
		v_col = COLOR;
		float fo = max(MODEL_MATRIX[2].z, 0.05);
		v_k = vec4(clamp(age / 0.05, 0.0, 1.0) * (1.0 - smoothstep(life - fo, life, age)),
				MODEL_MATRIX[2].x > 0.01 ? exp(-age / MODEL_MATRIX[2].x) : 0.0, floor(tile * 0.5), age);
		v_seed = INSTANCE_CUSTOM.w;
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		NORMAL = normalize(mat3(VIEW_MATRIX) * n);
		v_n = NORMAL;
		TANGENT = normalize(mat3(VIEW_MATRIX) * tx);
		BINORMAL = normalize(mat3(VIEW_MATRIX) * bx);
		POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	}
}

void fragment() {
	float fam = v_k.z;
	vec2 loc = fract(v_uv * 4.0) * 2.0 - 1.0;
	vec2 uv = v_uv;
	float drift = 1.0;
	if (fam > 4.5 && fam < 5.5) {      // dust thrown out by a weight: an egg, not a circle, and in two or three drifts, never a closed ring
		vec2 side = loc / max(length(loc), 1e-3);
		vec2 most = vec2(cos(v_seed * 43.0), sin(v_seed * 43.0));
		loc *= 1.0 + 0.28 * dot(side, most);
		uv = (floor(v_uv * 4.0) + clamp(loc * 0.5 + 0.5, 0.01, 0.99)) * 0.25;
		drift = smoothstep(0.05, 0.85, -dot(side, most)) + 0.75 * smoothstep(0.35, 0.95, dot(side, vec2(cos(v_seed * 97.0), sin(v_seed * 97.0))))
				+ 0.55 * smoothstep(0.50, 1.0, dot(side, vec2(cos(v_seed * 61.0), sin(v_seed * 61.0))));
	}
	vec4 t = texture(mark_tex, uv);
	vec2 nn = (t.ba - 0.5) * 2.0;
	float env = v_k.x;
	float a = t.r;
	vec3 alb = v_col.rgb;
	if (fam < 1.5 || (fam > 4.5 && fam < 5.5)) {
		alb *= ground_tint;
	}
	float rough = 0.95;
	float spec = 0.2;
	vec3 em = vec3(0.0);
	float bump = 1.0;
	if (fam < 0.5) {              // crack: recessed fractures darker than any floor, crushed pale dust only at the centre
		alb = mix(alb * 0.8, vec3(0.034, 0.030, 0.026), smoothstep(0.0, 0.35, t.g));      // shaded stone, not ink
		a *= mix(0.55, 0.74, t.g);
		em = vfx_blackbody(0.72 * v_k.y) * t.g * 1.1 * step(0.02, v_k.y);
	} else if (fam < 1.5) {       // crater: loose rubble and dust around a shallow bowl of dark earth
		alb = mix(alb, alb * 0.15, smoothstep(0.0, 1.0, t.g));
		a = smoothstep(0.04, 0.80, a);
		bump = 1.15;
	} else if (fam < 2.5) {       // scorch: soot, embers that die within seconds
		alb = vec3(0.013, 0.011, 0.010);
		a = clamp(a * 0.95, 0.0, 1.0);
		float T = pow(v_k.y, 5.0) * (0.35 + 0.65 * t.g);      // out with the flame that made it
		em = vfx_blackbody(T * 0.80) * smoothstep(0.03, 0.3, T) * a * 1.1;
		a = max(a, smoothstep(0.1, 0.5, T) * t.r);
	} else if (fam < 3.5) {       // wet: darkened stone with a film that shines
		alb = vec3(0.010, 0.011, 0.012);
		a *= mix(0.42, 0.66, t.g);
		rough = 0.10;
		spec = 0.75;
	} else if (fam < 4.5) {       // frost
		alb = mix(v_col.rgb, vec3(0.80, 0.90, 0.96), t.g * 0.6);
		rough = 0.45;
		spec = 0.6;
		a *= 0.62;
	} else if (fam < 5.5) {       // dust ring: pale where it was thrown to, swept bare and dark where the weight came down
		float out_ = smoothstep(0.18, 0.62, length(loc));
		alb *= mix(0.22, 1.0, out_);
		a *= 0.75 * mix(1.0, 0.10 + 0.90 * clamp(drift, 0.0, 1.0), out_);
		rough = 1.0;
		spec = 0.0;
	} else if (fam < 6.5) {       // electric web crawling over water / metal
		float st = floor(v_k.w * 24.0);
		float fl = 0.35 + 0.65 * vfx_hash11(st * 1.7 + v_seed * 31.0);
		float sect = vfx_hash11(floor(atan(v_uv.y * 4.0 - floor(v_uv.y * 4.0) - 0.5, v_uv.x * 4.0 - floor(v_uv.x * 4.0) - 0.5) * 1.6) + st * 3.1 + v_seed * 9.0);
		float on = step(0.35, sect) * fl;
		alb = vec3(0.0);
		em = (vec3(0.80, 0.90, 1.0) * t.r * 2.2 + vec3(0.25, 0.40, 1.0) * t.g * 0.8) * on * v_col.a;
		a = clamp(t.r + t.g * 0.35, 0.0, 1.0) * on;
		rough = 1.0;
		spec = 0.0;
	} else {                      // molten splat that skins over
		float T = v_k.y * mix(0.42, 0.92, t.g) * mix(0.55, 1.0, smoothstep(0.35, 0.95, t.r));
		alb = vec3(0.016, 0.013, 0.012);
		em = vfx_blackbody(max(T * 0.88, 0.66)) * smoothstep(0.22, 0.62, T) * 1.1;      // less of it as it cools, never pure red: that reads as blood
		rough = mix(0.85, 0.35, v_k.y);
		spec = 0.4;
		bump = 1.3;
		a = smoothstep(0.25, 0.6, a);
	}
	NORMAL = normalize(v_n + (TANGENT * nn.x + BINORMAL * nn.y) * bump);
	ALBEDO = alb;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = em;
	ALPHA = clamp(a * v_col.a * env, 0.0, 1.0);
}
