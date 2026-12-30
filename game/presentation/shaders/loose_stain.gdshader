// What a jar leaves where it stood or broke (LooseField): it only darkens, so it needs no light of its own.
//   INSTANCE_CUSTOM.x: 0 the clean ring in the dust under it, 1 water that runs out; .y: how far it has run (0..1), .z: any number
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled, cull_back;
uniform sampler2D grunge_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
varying mediump vec3 v_own;
varying vec2 v_at;

void vertex() {
	v_own = INSTANCE_CUSTOM.xyz;
	v_at = UV * 2.0 - 1.0;
}

void fragment() {
	float g = texture(grunge_tex, v_at * 0.11 + v_own.z).r;
	float r = length(v_at);
	float k;
	if (v_own.x < 0.5) {
		k = 0.42 * (1.0 - smoothstep(0.04, 0.14, abs(r - 0.80) + 0.10 * (g - 0.5))) + 0.16 * (1.0 - smoothstep(0.55, 0.80, r));
	} else {
		float h = texture(grunge_tex, v_at * 0.043 - v_own.z).r;      // the long bays of its rim; the short ones come from g
		k = 0.36 * (1.0 - smoothstep(0.66, 0.80, (r + (h - 0.5) * 0.45 + (g - 0.5) * 0.12) / max(v_own.y, 0.05))) * (1.0 - smoothstep(0.86, 0.99, r));
	}
	ALBEDO = vec3(0.0);
	ALPHA = k;
}
