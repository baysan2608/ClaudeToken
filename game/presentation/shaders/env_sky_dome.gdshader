// The visible sky: gradient, sun, two drifting cloud decks and the rendered mesa backdrop, in one opaque full-sky draw.
// Drawn on an inward sphere pinned to the far plane, so the camera's clip distance does not matter. 4 texture reads.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, depth_draw_never;

#include "env_sky_common.gdshaderinc"

uniform sampler2D vista_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec2 vista_lat = vec2(-6.0, 30.0);    // elevation range of the strip, degrees
uniform vec3 vista_tint = vec3(1.0);
uniform float exposure = 1.0;

varying vec3 v_dir;

void vertex() {
	v_dir = VERTEX;
	vec4 clip = PROJECTION_MATRIX * vec4((VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz * 50.0, 1.0);
	clip.z = clip.w * 1e-6;   // reversed Z: just in front of the far plane
	POSITION = clip;
}

void fragment() {
	vec3 d = normalize(v_dir);
	vec3 c = env_sky_gradient(d);
	vec4 cl = env_clouds(d, TIME);
	float sd = dot(d, sun_dir);
	float disc = smoothstep(0.99940, 0.99975, sd) * sun_disc;
	c += sun_glow * disc * 5.0;
	c = mix(c, cl.rgb, cl.a * (1.0 - 0.5 * disc));
	float lat = degrees(asin(clamp(d.y, -1.0, 1.0)));
	vec2 uv = vec2(UV.x, (vista_lat.y - lat) / (vista_lat.y - vista_lat.x));
	vec4 v = texture(vista_tex, vec2(uv.x, clamp(uv.y, 0.002, 0.995)));   // the top row is fully transparent
	c = mix(c, v.rgb * (1.0 / 0.62) * vista_tint, v.a);
	ALBEDO = c * exposure;
}
