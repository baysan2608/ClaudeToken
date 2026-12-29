// Sun and effect lights for stone, timber and paving: Lambert, plus one cheap highlight where the including shader defines ENV_GLOSS.
// `v_gloss` is the reflectance at normal incidence, set in fragment().
#ifdef ENV_GLOSS
varying mediump float v_gloss;
#endif

#ifdef ENV_SOFT_WALL
varying mediump float v_key;            // how much of the key light comes over the boundary wall, set in fragment()
uniform mediump vec3 key_tint = vec3(1.0);      // what this ground makes of the key light's colour; people keep the light as it is
#endif

void light() {
	mediump float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	mediump vec3 e = LIGHT_COLOR * (nl * 0.31831);
#ifdef ENV_SOFT_WALL
	if (LIGHT_IS_DIRECTIONAL) e *= key_tint * v_key;
#endif
	DIFFUSE_LIGHT += e;
#ifdef ENV_GLOSS
	// GGX with the visibility and Fresnel terms folded into one fit
	mediump vec3 h = normalize(LIGHT + VIEW);
	mediump float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	mediump float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
	mediump float a = ROUGHNESS * ROUGHNESS;
	mediump float d = nh * nh * (a * a - 1.0) + 1.00001;
	SPECULAR_LIGHT += e * (min(a * a / (d * d * max(0.1, lh * lh) * (a * 4.0 + 2.0)), 24.0) * v_gloss * SPECULAR_AMOUNT);
#endif
}
