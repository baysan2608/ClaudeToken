// The ground beyond the walls, seen only over a side of the court that has sunk (Outskirts.ground): slabs along the wall, trodden earth further
// out, and from some way off the painted backdrop itself, read in the direction the pixel lies in, so that it has no edge anywhere.
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_disabled;

#include "env_common.gdshaderinc"
#include "env_light.gdshaderinc"

uniform sampler2D color_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grunge_tex : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform sampler2D vista_tex : source_color, repeat_enable, filter_linear;      // as in env_sky_dome_core
uniform vec2 vista_lat = vec2(-6.0, 30.0);
uniform vec3 vista_tint = vec3(1.0);
uniform float tile_m = 4.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 earth = vec3(0.16, 0.12, 0.085);      // linear
uniform vec2 lane = vec2(20.5, 23.0);              // m from the middle of the court: where the slabs end
uniform vec2 mist = vec2(24.0, 50.0);              // ... and where the backdrop takes over
uniform float wetness = 0.0;

varying vec3 v_way;                      // from the lens to the point
varying vec3 v_at;                       // x, z; m from the middle of the court
varying mediump vec4 v_fog;
varying mediump vec3 v_amb;
varying mediump float v_tone;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_way = w - INV_VIEW_MATRIX[3].xyz;
	v_at = vec3(w.xz, 0.0);
	v_fog = env_air(w, INV_VIEW_MATRIX[3].xyz);
	v_tone = (0.94 + 0.12 * COLOR.a) * (0.35 + 0.65 * COLOR.r);
	v_amb = env_ambient(vec3(0.0, 1.0, 0.0)) * COLOR.r + bounce_color * COLOR.g + shadow_fill;
}

void fragment() {
	mediump vec4 g = texture(grunge_tex, v_at.xy * 0.041);
	float out_m = max(abs(v_at.x), abs(v_at.y));
	mediump vec4 c = texture(color_tex, v_at.xy / tile_m);
	mediump float soil = smoothstep(lane.x, lane.y, out_m + (g.r - 0.5) * 5.0);
	mediump vec3 a = mix(c.rgb * tint, earth * (0.55 + 0.9 * g.b) * (0.7 + 0.6 * c.g), soil) * (0.80 + 0.40 * g.g) * v_tone;
	a *= 1.0 - 0.5 * wetness;
	mediump float far = smoothstep(mist.x, mist.y, length(v_at.xy) * 0.35 + out_m * 0.65 + (g.g - 0.5) * 9.0);
	mediump vec3 e = a * v_amb * v_fog.a + v_fog.rgb;
	if (far > 0.0) {
		vec3 d = normalize(v_way);
		float lat = 57.2958 * d.y * (1.0 + 0.1667 * d.y * d.y);
		vec3 v = textureLod(vista_tex, vec2(atan(d.x, -d.z) * 0.1591549 + 0.5, clamp((vista_lat.y - lat) / (vista_lat.y - vista_lat.x), 0.002, 0.995)), 0.0).rgb;
		e = mix(e, v * (1.0 / 0.62) * vista_tint, far);
	}
	ALBEDO = a * v_fog.a * (1.0 - far);
	ROUGHNESS = 1.0;
	EMISSION = e;
}
