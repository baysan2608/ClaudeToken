// Glazed pool tiles. Below the water line the texture is bent by the ripples, tinted by the water depth and lit by moving
// caustics, so the clear surface above needs no screen copy. Above the line (fountain alcove) it is plain wet tile.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

#include "env_common.gdshaderinc"

uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D orm_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform sampler2D ripple_tex : repeat_enable, filter_linear_mipmap;
uniform float tile_m = 1.0;
uniform float water_level = -0.05;
uniform vec3 absorb = vec3(3.4, 1.25, 0.95);          // per metre; exaggerated so 25 cm still reads as depth
uniform vec3 shadow_fill = vec3(0.0);
uniform vec3 caustic_color = vec3(1.0, 0.8, 0.55);
uniform float motion : hint_range(0.0, 1.0) = 1.0;    // 0 on the lowest tier: still water, no second caustic read

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float under = step(v_world.y, water_level - 0.002);
	float depth = max(water_level - v_world.y, 0.0);
	vec3 to_cam = normalize(INV_VIEW_MATRIX[3].xyz - v_world);
	float path = depth / sqrt(1.0 - (1.0 - to_cam.y * to_cam.y) * 0.5625);     // the ray refracts downwards
	vec2 rp = v_world.xz * 0.36;
	vec4 r1 = texture(ripple_tex, rp + vec2(0.021, 0.013) * TIME * motion);
	vec2 bend = (r1.rg - 0.5) * under * motion * min(path, 0.6) * 0.30;
	vec2 uv = (UV + bend) / tile_m;
	vec3 a = texture(albedo_tex, uv).rgb;
	vec3 orm = texture(orm_tex, uv).rgb;
	float ca = 0.18;
	if (motion > 0.0) {
		float c2 = texture(ripple_tex, rp * 1.27 + vec2(-0.017, 0.019) * TIME + 0.4).b;
		ca = min(r1.b, c2) * 2.6 + r1.b * c2 * 1.4;
	}
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = 0.8;
	vec3 trans = exp(-absorb * path * under);
	ALBEDO = a * trans;
	ROUGHNESS = mix(orm.g, 0.6, under);
	SPECULAR = mix(0.5, 0.1, under);
	AO = orm.r * COLOR.r;
	vec3 baked = bounce_color * COLOR.g + shadow_fill * COLOR.r + lamp_color * COLOR.b * COLOR.b * env_flicker(TIME);
	EMISSION = a * trans * (baked + caustic_color * ca * under * smoothstep(0.02, 0.14, depth) * COLOR.r);
}
