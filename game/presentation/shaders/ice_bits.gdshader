// Small ice of IceFloorFX, one draw: the crown of ice round a foot that is held, and the scratches somebody leaves who slides.
//   COLOR.r of the mesh: 1 the crown, 0 a scratch       INSTANCE_CUSTOM  x what it is (1 crown, 0 scratch), y grown 0..1, z left 0..1, w by chance
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, diffuse_lambert, specular_schlick_ggx, shadows_disabled;

uniform sampler2D ice_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 fill = vec3(0.36, 0.36, 0.46);
varying vec3 v_k;        // crown, height or way along, left
varying vec2 v_uv;

void vertex() {
	float crown = COLOR.r;
	if (abs(crown - INSTANCE_CUSTOM.x) > 0.5) {
		VERTEX = vec3(0.0);
	}
	if (crown > 0.5) {
		VERTEX.y *= INSTANCE_CUSTOM.y;
		VERTEX.xz *= 0.6 + 0.4 * INSTANCE_CUSTOM.y;
	}
	v_k = vec3(crown, UV.y, INSTANCE_CUSTOM.z);
	v_uv = UV + INSTANCE_CUSTOM.w;
}

void fragment() {
	vec4 t = texture(ice_tex, v_uv * vec2(0.8, 0.5));
	if (v_k.x > 0.5) {
		ALBEDO = mix(vec3(0.24, 0.50, 0.58), vec3(0.80, 0.91, 0.96), clamp(v_k.y * 0.75 + t.g * 0.5 - 0.1, 0.0, 1.0));
		EMISSION = fill * vec3(0.10, 0.17, 0.20);
		ROUGHNESS = 0.25;
		ALPHA = 0.94 * v_k.z;
	} else {
		float x = abs(UV.x * 2.0 - 1.0);
		float two = smoothstep(0.34, 0.10, abs(x - 0.62)) * smoothstep(0.0, 0.12, UV.y) * smoothstep(1.0, 0.7, UV.y);
		ALBEDO = vec3(0.90, 0.96, 1.0);
		ROUGHNESS = 0.8;
		ALPHA = two * (0.18 + 0.75 * t.g) * v_k.z;
	}
}
