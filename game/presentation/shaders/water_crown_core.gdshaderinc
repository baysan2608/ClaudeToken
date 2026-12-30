// Water thrown up by a blow or a fall (vfx/splash_fx.gd): one thin sheet that leaves the place it was struck in all directions, but not equally: it
// runs out in a few fingers, most of all the way the blow went. Every part of it flies like a stone; the sheet between them thins with the square of
// the time, holes open in it, threads are left, and they fall. UV.x = how fast this part left (0 the foot .. 1 the front), UV.y = angle fraction
// (VfxMesh.crown()). The node stands at the place with its Y along the normal; metres and seconds.
#define SHEET
#include "res://presentation/shaders/water_surface.gdshaderinc"
uniform float t = 0.0;                          // s since it was struck
uniform float life = 0.4;
uniform vec3 speed = vec3(1.6, 2.4, 0.0);       // m/s: out along the face, off the face, more along `way`
uniform vec2 way = vec2(0.0, 0.0);              // where the blow went, along the face (node's x, z); zero: nowhere
uniform vec3 down = vec3(0.0, -9.8, 0.0);       // in the node's axes
uniform float seed = 0.0;
uniform float fingers = 4.0;
uniform float full = 0.0;                       // 1: a whole bucket breaks on somebody: white with air, and whole for the first third of its life

uniform float stout = 0.0;                      // 1: thrown up by something heavy that went in: thick, it flies far and tears late
uniform float foot = 0.05;                      // m from the middle to where the sheet leaves the surface

varying vec2 v_c;       // m along the sheet, m round it
varying float v_h;
varying float v_finger;

float finger(float a) {
	return 0.5 + 0.30 * sin(a * fingers + seed + 0.8 * sin(a + seed * 1.7)) + 0.20 * sin(a * (fingers * 2.0 + 1.0) - seed * 2.3 + 0.6 * sin(a * 2.0));
}

vec3 sheet(float h, float a) {
	float f = mix(finger(a), 0.35 + 0.35 * finger(a), stout);
	float along = max(cos(a) * way.x + sin(a) * way.y, 0.0);
	float fast = h * mix(1.0, 0.35 + 1.0 * f, h) * (1.0 + speed.z * along * along);
	float lift = h * mix(1.0, 0.45 + 0.85 * f, h) * (1.0 - 0.35 * along * min(speed.z, 1.0));
	float slow = mix(mix(2.0, 5.0, full), 0.7, stout);
	float drag = (1.0 - exp(-slow * t)) / slow;
	vec3 p = vec3(cos(a) * (foot + speed.x * fast * drag), speed.y * lift * drag, sin(a) * (foot + speed.x * fast * drag));
	p += down * ((0.5 + 0.5 * full) * t * t * h);
	// round whom it struck: what is out to their sides is carried on past them
	vec3 v = down * 0.102;
	vec3 flat_ = p - v * dot(p, v);
	flat_.y = 0.0;
	p.y -= full * 0.85 * dot(flat_, flat_);
	return p;
}

void vertex() {
	float a = UV.y * 6.2831853;
	float h = UV.x;
	vec3 p = sheet(h, a);
	vec3 pa = sheet(h, a + 0.06) - sheet(h, a - 0.06);
	vec3 ph = sheet(min(h + 0.05, 1.0), a) - sheet(max(h - 0.05, 0.0), a) + vec3(0.0, 1e-4, 0.0);
	NORMAL = normalize(cross(pa, ph) + vec3(cos(a), 0.1, sin(a)) * 1e-5);
	VERTEX = p;
	v_c = vec2(h * 0.45, UV.y * 1.9);
	v_h = h;
	v_finger = finger(a);
}

void fragment() {
	vec3 v = normalize(VIEW);
	vec3 n0 = normalize(NORMAL);
	if (dot(n0, v) < 0.0) {
		n0 = -n0;
	}
	float k = t / life;
	vec4 a = texture(tear_tex, vec2(v_c.y, v_c.x * 0.8 - t * 0.3) * 1.5 + seed);
	vec4 b = texture(tear_tex, v_c.yx * 2.7 + seed * 1.7);
	float cut = mix(0.10, 0.02, full) + 0.95 * mix(k, k * k, full) + mix(0.45, 0.30, full) * v_h * v_h * (1.2 - v_finger) + full * (0.34 * v_h * v_h * v_h - 0.06);
	cut = mix(cut, 0.95 * k * k + 0.34 * v_h * v_h * (1.25 - v_finger) - 0.04, stout);
	float left = a.b - cut;
	float al = smoothstep(0.0, fwidth(a.b) + 0.03, left) * smoothstep(0.0, 0.10, v_h + (a.b - 0.5) * 0.10) * (1.0 - smoothstep(0.96, 1.0, v_h));
	if (al < 0.02) {
		discard;
	}
	float rim = 1.0 - smoothstep(0.0, 0.20, left);
	vec3 n = normalize(n0 + vec3((a.rg - 0.5) * 1.5 + (b.rg - 0.5) * 0.7, 0.0));
	float thick = mix(0.010, 0.015 * (0.6 + 0.8 * a.b), full) * (1.0 - 0.7 * k) + 0.006 * rim;
	thick = mix(thick, 0.045 * (0.5 + 0.9 * a.b) * (1.0 - 0.5 * k), stout);
	float foam = mix(0.45, 1.10, full) * rim + 0.40 * smoothstep(0.25, 0.85, b.a) * (1.0 - 0.5 * k) + stout * (0.25 * v_h + 0.25 * k);
	// what has broken on somebody is no body of water any more: full of air, white in streaks that run outwards, with clear windows between them
	foam = max(foam, full * 1.9 * smoothstep(0.34, 0.70, 0.6 * a.b + 0.4 * b.a) * (0.45 + 0.55 * b.a) * (1.0 - 0.35 * k));
	vec4 w = clear_water(n, v, VERTEX, SCREEN_UV, vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]), thick, foam, b.a,
			normalize(mat3(VIEW_MATRIX) * sun_dir), normalize(VIEW_MATRIX[1].xyz));
	ALBEDO = w.rgb;
	ALPHA = w.a * al * (1.0 - smoothstep(0.85, 1.0, k));
}
