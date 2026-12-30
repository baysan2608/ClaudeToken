// Dust, steam and smoke: raymarched puff sprites relit by the scene's sun (tex/puff.png: R/G/B = light
// from right / left / top, A = opacity). One alpha layer, unshaded output, no screen or depth read.
// kind 0 dust, 0.25 dust over torn paving, 1 steam, 2 smoke, 3 dust in a whirl (field_whirl), 3.5 its core. Field contract: vfx_field.gdshaderinc.
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

#include "res://presentation/shaders/vfx_field.gdshaderinc"

uniform sampler2D puff_tex : filter_linear_mipmap, repeat_disable;
uniform vec3 sun_dir = vec3(0.4, 0.6, 0.6);          // toward the sun, world space
uniform vec3 sun_color = vec3(1.5, 1.25, 1.0);
uniform vec3 sky_color = vec3(0.34, 0.38, 0.44);
uniform vec4 focus = vec4(0.0);                      // chest of the watched fighter (w = 1): puffs in front of it thin out

varying vec2 v_uv;
varying vec4 v_col;
varying vec3 v_light;      // x right, y up, z toward the camera, in sprite space
varying float v_shade;     // 1: born in the shade of the court
varying vec4 v_fade;       // x erosion, y near fade, z kind, w height over the floor / depth of the fade

void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	float life = INSTANCE_CUSTOM.y;
	float k = age / life;
	if (age < 0.0 || k >= 1.0) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	} else {
		float seed = INSTANCE_CUSTOM.w;
		vec3 p0 = MODEL_MATRIX[3].xyz;
		Flight f = field_drift(p0, MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].z, MODEL_MATRIX[2].x, age);
		bool whirl = INSTANCE_CUSTOM.z > 2.5;
		if (whirl) {
			f.pos = field_whirl(p0, MODEL_MATRIX[0].xyz, MODEL_MATRIX[2].x, MODEL_MATRIX[1].z, MODEL_MATRIX[2].z, age);
			f.vel = (field_whirl(p0, MODEL_MATRIX[0].xyz, MODEL_MATRIX[2].x, MODEL_MATRIX[1].z, MODEL_MATRIX[2].z, age + 0.02) - f.pos) * 50.0;
		}
		// slow curl so neighbouring puffs shear apart instead of scaling in lockstep
		float a1 = seed * 40.0 + age * 1.9;
		f.pos += vec3(sin(a1 + f.pos.y * 2.0), 0.6 * sin(a1 * 0.7 + 2.0), cos(a1 * 0.9 + f.pos.x)) * 0.10 * k * MODEL_MATRIX[1].y;
		float grow = 1.0 - exp(-age * 3.2);
		float size = mix(MODEL_MATRIX[1].x, MODEL_MATRIX[1].y, grow * 0.8 + 0.2 * k);
		bool over = INSTANCE_CUSTOM.z > 0.1 && INSTANCE_CUSTOM.z < 0.4;
		// over a hole its floor is the edge of the slabs that stand up there (GroundBreak.HIGH), until it has drifted past them
		float floor_y = MODEL_MATRIX[2].y + (over ? 0.21 * (1.0 - smoothstep(0.35, 1.0, distance(f.pos.xz, p0.xz))) : 0.0);
		f.pos.y = max(f.pos.y, floor_y + size * 0.16);
		float ang = seed * 6.2831 + (whirl ? 0.0 : MODEL_MATRIX[2].z * age);
		if (INSTANCE_CUSTOM.z > 0.5 && !whirl) {
			ang = (seed - 0.5) * 1.6 + MODEL_MATRIX[2].z * age;   // steam / smoke keep their lit side up
		}
		// the rim of the sprite is empty, and wider the more of it has dissolved: it is cut off, not drawn (a quarter less overdraw)
		float cut = mix(0.88, 0.80, k * k);
		vec2 c = VERTEX.xy * cut;
		float stretch = mod(floor(COLOR.a), 64.0) * 0.02;          // packed by VfxFields._puff_color(): stretch, and how much of the sun is missing
		v_shade = floor(COLOR.a / 64.0) / 7.0;
		if (stretch > 0.0) {
			// torn along its flight: the sprite's x axis follows the velocity
			vec2 vv = (mat3(VIEW_MATRIX) * f.vel).xy;
			float sp = length(vv);
			float st = 1.0 + min(sp * stretch, whirl ? 1.25 : 2.0);
			ang = sp > 0.05 ? atan(vv.y, vv.x) : ang;
			c *= vec2(sqrt(st) * 1.15, 1.0 / sqrt(st));
			c *= mix(1.0, st, 0.35);
		}
		vec2 rc = vec2(c.x * cos(ang) - c.y * sin(ang), c.x * sin(ang) + c.y * cos(ang));
		vec3 vp = (VIEW_MATRIX * vec4(f.pos, 1.0)).xyz;
		float near = smoothstep(0.5, 1.6, -vp.z);
		vp.xy += rc * size * 2.0;
		VERTEX = vp;
		NORMAL = vec3(0.0, 0.0, 1.0);
		vec3 l = normalize(mat3(VIEW_MATRIX) * sun_dir);
		v_light = vec3(l.x * cos(ang) + l.y * sin(ang), -l.x * sin(ang) + l.y * cos(ang), l.z);
		float tile = floor(seed * 3.999);
		v_uv = (0.5 + (UV - 0.5) * cut + vec2(mod(tile, 2.0), floor(tile * 0.5))) * 0.5;
		v_col = COLOR;
		v_col.a = fract(COLOR.a) * smoothstep(0.0, 0.07, k) * (1.0 - smoothstep(whirl ? 0.62 : 0.45, 1.0, k));
		if (whirl) {
			v_col.a *= INSTANCE_CUSTOM.z > 3.25 ? 1.0 : 1.0 - 0.33 * smoothstep(0.35, 0.60, age);     // it has been seen: the fight goes on behind it
		} else if (INSTANCE_CUSTOM.z > 1.5) {
			v_col.a *= 1.0 - smoothstep(0.8, 1.5, f.pos.y - p0.y);                   // smoke thins out as it climbs: no lone puffs in the sky
		} else if (INSTANCE_CUSTOM.z > 0.5 && MODEL_MATRIX[2].y > -900.0) {
			v_col.a *= 1.0 - smoothstep(0.95, 1.65, f.pos.y - MODEL_MATRIX[2].y);    // steam is gone below head height
		}
		if (focus.w > 0.5) {
			vec3 fp = (VIEW_MATRIX * vec4(focus.xyz, 1.0)).xyz;
			// size of the gap between the puff and the silhouette (0.45 x 1.0 m), seen from the camera at the target's depth
			vec2 gap = max(abs(vp.xy / max(-vp.z, 0.1) * -fp.z - fp.xy) - vec2(0.45, 1.0) - size * 0.6 * fp.z / min(vp.z, -0.1), vec2(0.0));
			float front = smoothstep(-0.2, 0.35, vp.z - fp.z);
			v_col.a *= mix(1.0, mix(whirl ? 0.05 : 0.22, 1.0, smoothstep(0.0, whirl ? 0.85 : 0.5, length(gap))), front);
		}
		float wy = (INV_VIEW_MATRIX * vec4(vp, 1.0)).y;
		// per pixel, not per corner: a sprite that reaches through the floor would otherwise be cut by it in a straight line
		v_fade = vec4(whirl ? max(k * 1.35 - 0.35, 0.0) : k, near, whirl || over ? 0.0 : INSTANCE_CUSTOM.z, min((wy - floor_y + 0.01) / (0.06 + size * 0.22), 1.0e3));
		if (over) vp *= 1.0 - min(size * 0.6 / max(length(vp), 0.1), 0.25);      // drawn in front of what stands in it (slabs, a wall): the same picture from nearer by
		POSITION = v_col.a * near < 0.02 ? vec4(0.0, 0.0, 2.0, 1.0) : PROJECTION_MATRIX * vec4(vp, 1.0);      // what nobody sees costs nothing
	}
}

void fragment() {
	vec4 t = texture(puff_tex, v_uv);
	// dissolve from the thin parts inward as the puff ages
	float e = v_fade.x * v_fade.x * 0.62;
	if (v_fade.z < 0.5) {
		// Dust is torn, no ball of wool: a second look at the same puff, turned and larger, eats holes and ragged edges into it.
		vec2 tile = floor(v_uv * 2.0) * 0.5 + 0.25;
		vec2 q = v_uv - tile;
		vec4 t2 = texture(puff_tex, tile + vec2(-q.y, q.x) * 0.62 + vec2(0.035, -0.025));
		e += 0.42 * (1.0 - smoothstep(0.25, 0.75, 0.5 * (t2.r + t2.b)));
	}
	float soft = v_fade.z < 0.5 ? 1.05 : 0.95;           // dust is a haze with a denser heart, not a cauliflower
	float a = smoothstep(e, e + soft, t.a) * (0.45 + 0.55 * t.a);
	vec3 w = v_light;
	float lit = max(w.x, 0.0) * t.r + max(-w.x, 0.0) * t.g + max(w.y, 0.0) * t.b + max(-w.y, 0.0) * (1.0 - t.b) * 0.7;
	lit /= abs(w.x) + abs(w.y) + 0.0001;
	// sun behind the puff: bright thin rims; sun behind the camera: flatter, brighter faces
	float back = max(-w.z, 0.0);
	lit = mix(lit, 0.55 + 0.45 * lit, max(w.z, 0.0) * 0.7) + back * (1.0 - t.a) * 0.55;
	float steam = step(0.5, v_fade.z) * step(v_fade.z, 1.5);
	lit = mix(lit, 0.35 + 0.65 * lit, steam * 0.6);       // steam scatters light deep into its volume
	vec3 c = v_col.rgb * (sun_color * lit * 0.62 * (1.0 - v_shade) + sky_color * (0.65 + 0.55 * t.b) * mix(vec3(1.0), vec3(1.65, 1.42, 1.18), v_shade));      // in the shade sunlit floor near by adds its warmth
	ALBEDO = c;
	ALPHA = clamp(a * v_col.a * v_fade.y * smoothstep(0.0, 1.0, v_fade.w), 0.0, 1.0);
}
