// Standing water on the floor: an irregular shallow film. The paving shows through it, darkened; the court's walls and sky mirror in it, more
// the flatter one looks. frozen turns the film into frosted, cracked ice. One quad, premultiplied, no screen read.
shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_back, unshaded, shadows_disabled;

uniform sampler2D flow_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D ice_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 sun_dir = vec3(0.62, 0.62, 0.48);
uniform vec3 sun_color = vec3(1.6, 1.38, 1.12);
// the light of the court (VfxMaterials.set_court)
uniform vec3 sky_top = vec3(0.085, 0.140, 0.330);
uniform vec3 sky_mid = vec3(0.40, 0.37, 0.50);
uniform vec3 sky_low = vec3(1.02, 0.62, 0.40);
uniform vec3 wall_c = vec3(0.45, 0.37, 0.27);      // colour of the court's walls
uniform vec2 court = vec2(16.0, 3.6);              // half its width and the top of its walls, metres
uniform float mirror = 1.0;                         // how bright the mirror may be in this light, so that a pool is not as light as the paving
uniform vec3 fill = vec3(0.36, 0.36, 0.46);
uniform vec4 shore = vec4(-1000.0, -1000.0, 1000.0, 1000.0);     // the film ends here (min x, min z, max x, max z): ledges, walls, the pool
uniform float seed = 0.0;
uniform float fade = 1.0;
uniform float spread = 1.0;          // 0 .. 1 of the time the film takes to cover its place
uniform vec2 ran = vec2(0.0);        // where the water that makes it was going: it covers that side first
uniform float frozen = 0.0;

varying vec3 v_world;
varying float v_scale;
varying vec2 v_c;
const float DAMP = 0.26;             // m of damp stone round the film: soaked, not covered

void vertex() {
	v_scale = length(MODEL_MATRIX[0].xyz) * 0.5;
	VERTEX.xz *= 1.0 + DAMP / max(v_scale, 0.05);        // (the film itself keeps the size it is given)
	v_c = (UV * 2.0 - 1.0) * (1.0 + DAMP / max(v_scale, 0.05));
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 c = v_c;
	float r = length(c);
	float an = atan(c.y, c.x);
	// lobed outline: several soft bays, never an ellipse
	float lobe = 0.080 * sin(an * 2.0 + seed) + 0.070 * sin(an * 3.0 + seed * 2.3) + 0.045 * sin(an * 5.0 - seed * 1.7) + 0.025 * sin(an * 9.0 + seed * 4.0);
	float ahead = dot(c / max(r, 1e-3), ran);
	float covered = 1.0 - pow(1.0 - spread, 2.2 + 1.6 * ahead);                    // runs out fast, then slower and slower, like any spilt water
	float rim = (0.84 + lobe * (1.0 + 1.6 * (1.0 - covered))) * mix(0.35, 1.0, covered);
	float d = (rim - r) * v_scale;                 // metres inside the shore line
	vec2 wp = v_world.xz;
	vec2 out_dir = c / max(r, 1e-3);
	// held back by an edge: the shore runs along it, a hand's breadth away, not quite straight
	vec4 bare = vec4(wp - shore.xy, shore.zw - wp);
	vec4 room = bare - 0.05 - 0.025 * sin(vec4(wp.y, wp.x, wp.y, wp.x) * 9.0 + seed);
	float edge = min(min(room.x, room.y), min(room.z, room.w));
	if (edge < d) {
		d = edge;
		out_dir = edge == room.x ? vec2(-1.0, 0.0) : edge == room.y ? vec2(0.0, -1.0) : edge == room.z ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
	}
	vec4 a = texture(flow_tex, wp * 0.55 + vec2(TIME * 0.030, TIME * 0.018));
	vec4 b = texture(flow_tex, wp * 0.90 - vec2(TIME * 0.022, -TIME * 0.035));
	// damp stone outside the film: it soaks outwards unevenly and has no edge of its own (but ends with the stone)
	float soak = smoothstep(-DAMP * (0.55 + 0.9 * a.b * covered), 0.03, d);
	soak *= 1.0 - smoothstep(0.82, 1.0, 2.0 * max(abs(UV.x - 0.5), abs(UV.y - 0.5)));      // (a small one would show the square it is drawn on)
	float wet = soak * step(0.0, min(min(bare.x, bare.y), min(bare.z, bare.w)));
	float film = smoothstep(0.0, 0.035, d);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float men = 1.0 - smoothstep(0.0, 0.07, d);    // meniscus: the surface curls down at the shore
	vec3 n = normalize(vec3((a.r + b.r - 1.0) * 0.17 + out_dir.x * men * 0.55, 1.0, (a.g + b.g - 1.0) * 0.17 + out_dir.y * men * 0.55));
	float nv = clamp(dot(n, v), 0.0, 1.0);
	float fres = min(0.03 + 0.97 * pow(1.0 - nv, 4.6), 0.40);     // held at half: a film far off is still darker than sunlit paving, and brighter than shaded
	vec3 rf = reflect(-v, n);
	// the mirror: the wall the reflected look meets, sunny or in shade, and the sky above it
	vec3 sky = mix(sky_low, sky_mid, smoothstep(0.10, 0.34, rf.y));
	sky = mix(sky, sky_top, smoothstep(0.30, 0.90, rf.y));
	sky = mix(vec3(dot(sky, vec3(0.2126, 0.7152, 0.0722))), sky, 0.16);     // a thin film over grey stone: all of a blue sky in it would be paint
	vec2 way = (court.x - wp * sign(rf.xz)) / max(abs(rf.xz), vec2(1e-3));
	float up = v_world.y + rf.y * min(way.x, way.y);
	vec2 face = way.x < way.y ? vec2(-sign(rf.x), 0.0) : vec2(0.0, -sign(rf.z));
	vec3 wall = wall_c * (fill + 0.55 * sun_color * max(dot(face, sun_dir.xz), 0.0)) * mix(0.55, 1.0, smoothstep(0.2, court.y, up)) * 0.80;
	sky = mix(wall, sky, smoothstep(-0.55, 0.55, up - court.y)) * mirror;
	float hs = clamp(dot(rf, sun_dir), 0.0, 1.0);
	float glint = pow(hs, 420.0) * 7.0 + pow(hs, 24.0) * 0.10;
	float depth = smoothstep(0.0, 0.45, d);
	float caustic = b.a * a.b * depth;
	vec3 col = sky * 0.70 * fres * film + sun_color * glint * film;
	col += sky_low * smoothstep(0.20, 0.32, a.r + b.r - 1.0) * film * fres * 0.55;       // broken streaks: ripples that catch the bright horizon
	col += fill * vec3(0.10, 0.11, 0.11) * caustic * film;                          // light dancing on the stone below
	col += (sky_mid * 0.5 + sky_low * 0.5) * smoothstep(0.022, 0.0, abs(d - 0.012)) * (0.02 + 0.45 * smoothstep(0.55, 0.80, a.b * 0.5 + b.r * 0.5));      // the bright line where the film curls down
	float dark = wet * 0.41 + film * (0.14 + 0.12 * depth) * (0.75 + 0.5 * a.b);                         // what the wet stone loses, looked at from above
	float al = 1.0 - (1.0 - dark) * (1.0 - fres * film);
	if (frozen > 0.001) {
		vec4 ice = texture(ice_tex, wp * 0.55);
		float fr = smoothstep(1.0 - frozen, 1.2 - frozen, 0.35 + 0.35 * ice.g + (1.0 - depth) * 0.4) * film;
		vec3 ic = mix(vec3(0.20, 0.36, 0.44), vec3(0.72, 0.82, 0.88), clamp(ice.g * 0.55 + ice.a * 0.7 + (1.0 - depth) * 0.4, 0.0, 1.0));
		ic = ic * (fill * 1.1 + 0.30 * sun_color * max(sun_dir.y, 0.2)) + sky * fres * 0.6 + sun_color * pow(hs, 50.0) * 0.8;
		col = mix(col, ic * 0.90, fr);
		al = mix(al, 0.90, fr);
	}
	ALBEDO = col * fade;
	ALPHA = clamp(al, 0.0, 1.0) * fade;
}
