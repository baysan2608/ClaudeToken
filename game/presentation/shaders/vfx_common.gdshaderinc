// Shared helpers for the Fourfold VFX shaders (shader include).
// Noise volume contract (see VfxTextures.noise_volume): RGBA = smooth fbm at 4 frequencies (low -> grain).

// Triangle-wave coordinate remap: continuous (mirrored) tiling instead of hard repeat seams.
vec3 vfx_mirror(vec3 x) {
	vec3 f = fract(x * 0.5) * 2.0;
	return 1.0 - abs(f - 1.0);
}

vec2 vfx_mirror2(vec2 x) {
	vec2 f = fract(x * 0.5) * 2.0;
	return 1.0 - abs(f - 1.0);
}

// Smooth (C1) trilinear sampling coordinates: removes the visible texel-grid creases that plain
// bilinear/trilinear filtering leaves in derivative-based bump maps. n = texture size in texels.
vec3 vfx_smooth_uvw(vec3 uvw, float n) {
	vec3 t = uvw * n - 0.5;
	vec3 i = floor(t);
	vec3 f = t - i;
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return (i + f + 0.5) / n;
}

float vfx_hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

vec3 vfx_hash31(float p) {
	vec3 p3 = fract(vec3(p) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xxy + p3.yzz) * p3.zyx);
}

// The scene's exposure undone (set for every effect material by VfxMaterials.set_exposure): what shines by itself keeps its colour in the
// dark theme, which is exposed longer.
uniform float expo = 1.0;

// Colour of glowing matter (linear). The tone mapper (AgX) turns anything much brighter than 1 to peach, so heat is told by HUE, not by
// intensity: 0 black, 0.15 first dull red, 0.3 cherry, 0.45 red, 0.6 orange, 0.8 bright orange, 0.9 amber, 1 pale yellow.
// Callers must not multiply this by more than about 1.2.
vec3 vfx_blackbody(float t) {
	t = clamp(t, 0.0, 1.0);
	vec3 c = vec3(0.045, 0.0015, 0.0) * smoothstep(0.0, 0.15, t);
	c = mix(c, vec3(0.22, 0.008, 0.0), smoothstep(0.12, 0.30, t));
	c = mix(c, vec3(0.52, 0.024, 0.0), smoothstep(0.28, 0.45, t));
	c = mix(c, vec3(0.88, 0.080, 0.0), smoothstep(0.42, 0.62, t));
	c = mix(c, vec3(1.12, 0.215, 0.004), smoothstep(0.60, 0.80, t));
	c = mix(c, vec3(1.25, 0.52, 0.030), smoothstep(0.78, 0.91, t));
	c = mix(c, vec3(1.70, 1.10, 0.200), smoothstep(0.90, 1.0, t));
	return c * expo;
}

// Surface-gradient bump mapping from a scalar height (derivative based, no tangents needed).
// view_pos / n are view-space; strength is in "height per metre" units.
vec3 vfx_bump(vec3 view_pos, vec3 n, float h, float strength) {
	vec3 dpdx = dFdx(view_pos);
	vec3 dpdy = dFdy(view_pos);
	float dhdx = dFdx(h);
	float dhdy = dFdy(h);
	vec3 r1 = cross(dpdy, n);
	vec3 r2 = cross(n, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dhdx * r1 + dhdy * r2);
	return normalize(abs(det) * n - strength * grad);
}

vec3 vfx_hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

vec2 vfx_hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

// Analytic 3D Voronoi. Returns (F1 distance, F2 - F1 edge distance proxy, nearest cell id 0..1,
// symmetric edge id 0..1 that is identical on both sides of a cell border) and the analytic
// gradient of (F2 - F1) in `grad` (used for derivative-free bump mapping).
// 27 cell evaluations, pure ALU. Cell size = 1.0 in input units.
vec4 vfx_voronoi3(vec3 p, out vec3 grad) {
	vec3 ip = floor(p);
	vec3 fp = p - ip;
	float f1 = 9.0;
	float f2 = 9.0;
	float id1 = 0.0;
	float id2 = 0.0;
	vec3 v1 = vec3(0.0);
	vec3 v2 = vec3(0.0);
	for (int k = -1; k <= 1; k++) {
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec3 g = vec3(float(i), float(j), float(k));
				vec3 h = vfx_hash33(ip + g);
				vec3 d = g + 0.5 + (h - 0.5) * 0.92 - fp;
				float dd = dot(d, d);
				if (dd < f1) {
					f2 = f1;
					id2 = id1;
					v2 = v1;
					f1 = dd;
					id1 = h.x;
					v1 = d;
				} else if (dd < f2) {
					f2 = dd;
					id2 = h.x;
					v2 = d;
				}
			}
		}
	}
	f1 = sqrt(f1);
	f2 = sqrt(f2);
	// d = feature - p  =>  grad F = -d / |d|
	grad = v1 / max(f1, 1e-4) - v2 / max(f2, 1e-4);
	return vec4(f1, f2 - f1, id1, fract((id1 + id2) * 7.31 + id1 * id2 * 13.7));
}

// 2D variant (9 cells) for flat sheets (lava wave, ground).
vec4 vfx_voronoi2(vec2 p, out vec2 grad) {
	vec2 ip = floor(p);
	vec2 fp = p - ip;
	float f1 = 9.0;
	float f2 = 9.0;
	float id1 = 0.0;
	float id2 = 0.0;
	vec2 v1 = vec2(0.0);
	vec2 v2 = vec2(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 h = vfx_hash22(ip + g);
			vec2 d = g + 0.5 + (h - 0.5) * 0.92 - fp;
			float dd = dot(d, d);
			if (dd < f1) {
				f2 = f1;
				id2 = id1;
				v2 = v1;
				f1 = dd;
				id1 = h.x;
				v1 = d;
			} else if (dd < f2) {
				f2 = dd;
				id2 = h.x;
				v2 = d;
			}
		}
	}
	f1 = sqrt(f1);
	f2 = sqrt(f2);
	grad = v1 / max(f1, 1e-4) - v2 / max(f2, 1e-4);
	return vec4(f1, f2 - f1, id1, fract((id1 + id2) * 7.31 + id1 * id2 * 13.7));
}
