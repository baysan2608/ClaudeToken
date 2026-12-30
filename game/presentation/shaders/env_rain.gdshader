// Rain, a MultiMesh of streaks moved entirely in the vertex shader. Three depths: dense fine rain in the middle, a few long soft drops near the
// lens, what falls through the light of the lamps, and drops that let go of the copings. (The grey sheets far away are air on the walls: env_sheets in env_common.) `run` is how far
// the rain has fallen and been blown (Weather): one wind for all of it, slanted by the gusts. Pale, thin, bright only in front of what is
// dark: it reads as weather and never as a projectile.
// INSTANCE_CUSTOM = (place in its box, kind + its own chance): 0 fine, 1 near, 2 at the lamp that is the instance's origin,
// 3 a joint of the coping that drips (origin: the edge, basis.y.y: how deep it falls)
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;

uniform vec3 box = vec3(19.0, 7.5, 19.0);
uniform vec3 run = vec3(0.0);
uniform vec3 velocity = vec3(1.2, -8.2, -0.5);
uniform vec3 tint = vec3(0.62, 0.68, 0.74);
uniform vec3 warm = vec3(1.0, 0.70, 0.38);
uniform float strength = 0.24;
uniform float stretch = 0.042;       // seconds of fall one streak shows

global uniform vec4 weather;

varying mediump vec4 v_c;
varying mediump float v_soft;

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float kind = floor(c.w);
	float own = fract(c.w);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 ahead = -INV_VIEW_MATRIX[2].xyz;
	float pace = 0.85 + 0.3 * own;
	vec3 vel = velocity * pace;
	bool drip = kind > 2.5;
	vec3 room = kind < 0.5 ? box : (kind < 1.5 ? vec3(3.2, 2.6, 3.2) : vec3(2.4, 2.6, 2.4));
	vec3 lo = kind < 0.5 ? vec3(cam.x, 0.0, cam.z) - vec3(0.5, 0.0, 0.5) * room + ahead * vec3(1.0, 0.0, 1.0) * room * 0.36
		: (kind < 1.5 ? cam + ahead * 1.7 - room * 0.5 : MODEL_MATRIX[3].xyz - room * vec3(0.5, 0.62, 0.5));
	vec3 p = lo + mod(c.xyz * room + run * pace - lo, room);
	if (drip) {
		float fall = sqrt(MODEL_MATRIX[1].y / 4.9);
		float t = fract(TIME / (fall + 0.15 + 1.5 * c.y * c.y) + c.x) * (fall + 0.15 + 1.5 * c.y * c.y);
		p = MODEL_MATRIX[3].xyz - vec3(0.0, 4.9 * t * t, 0.0);
		vec2 e = abs(cam.xz);
		vec2 q0 = abs(p.xz);
		bool gone = max(e.x, e.y) > 15.3 && dot(sign(cam.xz) * step(vec2(15.3), e), sign(p.xz) * step(vec2(15.3), q0)) > 0.5;      // that side of the court has sunk
		vel = vec3(0.0, t > fall || gone ? 0.0 : -max(9.8 * t, 0.9), 0.0);
	}
	float d = distance(p, cam);
	vec3 dir = normalize(vel - vec3(0.0, 1e-4, 0.0));
	bool near = kind > 0.5 && kind < 1.5;
	vec3 across = normalize(cross(dir, p - cam)) * (near ? 0.0055 : 0.0024 + 0.00062 * d);
	vec3 q = p + across * VERTEX.x + dir * VERTEX.y * length(vel) * (near ? 0.030 : stretch) * 0.5;
	float up = normalize(p - cam).y;                   // against the pale sky it is hardly seen
	float a;
	vec3 col = tint;
	if (kind < 0.5) {
		a = strength * smoothstep(1.8, 4.0, d) * mix(1.0, 0.50, smoothstep(4.0, 9.0, d)) * (1.0 - smoothstep(11.0, 16.0, d)) * (0.22 + 1.05 * own * own) * mix(1.0, 0.22, smoothstep(0.0, 0.16, up));
	} else if (near) {
		a = 0.15 * smoothstep(0.55, 1.0, d) * (1.0 - smoothstep(2.4, 3.2, d)) * (0.5 + 0.5 * own);
	} else if (drip) {
		a = vel.y == 0.0 ? 0.0 : 0.42 * smoothstep(1.5, 3.0, d) * (1.0 - 0.5 * smoothstep(12.0, 30.0, d));
	} else {
		float off = distance(p, MODEL_MATRIX[3].xyz);
		a = 0.85 * (1.0 - smoothstep(0.35, 1.35, off)) * smoothstep(3.0, 5.0, d) * (1.0 - smoothstep(20.0, 26.0, d));
		col = warm;
	}
	v_c = vec4(col, a * (1.0 + 0.35 * weather.z));
	v_soft = near ? 1.0 : 0.0;
	POSITION = a < 0.004 ? vec4(0.0, 0.0, 2.0, 1.0) : PROJECTION_MATRIX * VIEW_MATRIX * vec4(q, 1.0);
}

void fragment() {
	mediump vec2 u = abs(UV * 2.0 - 1.0);
	mediump float side = 1.0 - u.x;
	ALBEDO = v_c.rgb;
	ALPHA = v_c.a * mix(side, side * side * (3.0 - 2.0 * side), v_soft) * (1.0 - u.y * u.y);
}
