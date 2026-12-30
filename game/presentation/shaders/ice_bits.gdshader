// Small ice of IceFloorFX, one draw: the collar of ice round a foot that is held, and the scratches somebody leaves who slides.
//   COLOR.r of the mesh: 1 the collar, 0 a scratch       INSTANCE_CUSTOM  x what it is (1 collar, 0 scratch), y grown 0..1, z left 0..1, w by chance
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, diffuse_lambert, specular_schlick_ggx, shadows_disabled;

uniform sampler2D ice_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 fill = vec3(0.36, 0.36, 0.46);
uniform float pale = 1.0;
varying vec3 v_k;        // collar, height or way along, left
varying vec3 v_world;

void vertex() {
	float collar = COLOR.r;
	if (abs(collar - INSTANCE_CUSTOM.x) > 0.5) {
		VERTEX = vec3(0.0);
	}
	if (collar > 0.5) {                  // it climbs from the floor
		VERTEX.y *= INSTANCE_CUSTOM.y;
	}
	v_k = vec3(collar, UV.y, INSTANCE_CUSTOM.z);
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (v_k.x > 0.5) {
		vec4 t = texture(ice_tex, (v_world.xz + v_world.yy * vec2(0.7, 1.1)) * 1.9);
		float white = clamp(0.25 + v_k.y * 0.45 + (t.g - 0.4) * 1.1 + t.a * 0.4, 0.0, 1.0);
		ALBEDO = mix(vec3(0.13, 0.30, 0.33), vec3(0.80, 0.88, 0.91) * pale, white);
		EMISSION = fill * ALBEDO * 0.12;
		ROUGHNESS = mix(0.18, 0.7, white);
		ALPHA = mix(0.80, 0.97, white) * v_k.z;
	} else {
		// two blades' worth of torn line, neither straight nor whole, and the snow they threw up lying beside it
		vec4 t = texture(ice_tex, v_world.xz * 1.7);
		vec4 g = texture(ice_tex, v_world.zx * 6.0);
		float x = UV.x * 2.0 - 1.0 + (t.b - 0.5) * 0.30;
		float a = smoothstep(0.075, 0.03, abs(x - 0.42)) * smoothstep(0.42, 0.56, t.b * 0.7 + g.b * 0.4);
		float b = smoothstep(0.075, 0.03, abs(x + 0.40)) * smoothstep(0.36, 0.50, t.r * 0.3 + (1.0 - t.b) * 0.5 + g.g * 0.15);
		float snow = smoothstep(0.62, 0.80, g.b * 0.6 + g.g * 0.5 + 0.12 * smoothstep(0.28, 0.0, abs(x - 0.62))) * smoothstep(1.0, 0.6, abs(x)) * 0.6;
		float ends = smoothstep(0.0, 0.10, UV.y) * smoothstep(1.0, 0.86, UV.y);
		ALBEDO = vec3(0.88, 0.94, 0.97) * pale;
		ROUGHNESS = 0.9;
		ALPHA = max(max(a, b * 0.85), snow) * 0.80 * ends * v_k.z;
	}
}
