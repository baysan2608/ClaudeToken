// Sample D: baked water. Every vertex knows how fast the water was there, so 20 baked frames a second play smooth at any frame rate.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_opaque, cull_back, shadows_disabled;
//VARIANT
#include "res://shaders/water_look.gdshaderinc"
uniform float into = 0.0;        // seconds since this baked frame
varying vec3 vp; varying float th; varying float sp;
void vertex() {
	VERTEX += CUSTOM0.xyz * into + vec3(0.0, -4.9 * into * into, 0.0);
	th = CUSTOM0.w; sp = length(CUSTOM0.xyz);
	vp = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 v = normalize(-vp); vec3 n = normalize(NORMAL);
	float thin = smoothstep(60.0, 14.0, th);
	ALBEDO = water_look(n, v, vp, clamp(th * 0.0010, 0.006, 0.14), thin * smoothstep(2.0, 6.0, sp) * 0.55, SCREEN_UV, VIEW_MATRIX, INV_VIEW_MATRIX);
}
