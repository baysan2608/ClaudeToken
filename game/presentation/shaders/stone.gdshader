// Rock continuum for loose stones and the guard wall: baked facets (atlas: RG normal, B occlusion, A edge wear) plus tiling
// grain. The same surface heats (hairline fissures light up first on the side facing the heater, then the whole body goes
// incandescent), softens (vertices relax toward a sagging, wobbling blob), and skins over with crust plates again.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

#include "res://presentation/shaders/vfx_common.gdshaderinc"

uniform sampler2D atlas_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D crust_tex : filter_linear_mipmap, repeat_enable;    // R relief, G cover order, B plate tone, A streaks
uniform sampler2D crack_tex : hint_default_white, filter_linear_mipmap, repeat_disable;     // a wall in pieces: m / 0.1 to the nearest crack (break_shapes.py)
uniform vec3 tint : source_color = vec3(0.43, 0.39, 0.337);
uniform vec3 dust_tint : source_color = vec3(0.70, 0.62, 0.50);
uniform float u_seed = 0.0;
uniform float u_heat = 0.0;
uniform float u_melt = 0.0;
uniform float u_crust = 0.0;
uniform float u_dust = 0.35;          // pale dust on up-facing faces
uniform float u_wet = 0.0;
uniform vec3 u_down = vec3(0.0, -1.0, 0.0);      // world down, object space
uniform vec3 u_side = vec3(0.0);                 // direction to the heater / drawing hands, object space
uniform vec3 u_stretch = vec3(0.0);              // object-space elongation from acceleration
uniform float u_time = 0.0;
uniform float u_threat = 0.0;                    // hostile: 0.5 raised, swelling to 1 before the throw, 1 in flight: dark body, warm rim
uniform float u_wall = 0.0;                      // 1 = guard wall mesh (per slab rise delay in COLOR.r), 2 = a shape in pieces (UV2.x: which)
uniform float u_rise = 1.0;
uniform float u_sinks = 0.0;                     // 1 = on its way down: it sets off slowly and settles, and does not drop the way it shot up
uniform float u_damage = 0.0;
uniform vec3 u_scale = vec3(1.0);                // pieces: size of the whole shape; then per piece its centre in the shape,
uniform vec4 u_centre[24];
uniform vec4 u_place[24];                        // ... where that is now, w: how much of the piece is left
uniform vec4 u_turn[24];                         // ... and its turn (quaternion)
uniform float u_open = 0.0;                      // 0 = the pieces still stand together (a crack is dark), 1 = broken faces lie bare
uniform float u_rubble = 0.0;                    // 1 = waste nobody can lift: darker and greyer than a stone
uniform float u_find = 0.0;                      // 1 = a stone to be seen among rubble: paler
uniform vec3 near_color = vec3(0.0);             // fires and lamps as they reach this place (NearLight)
uniform vec3 near_dir = vec3(0.0);               // where they come from (world); shorter than 1 where they stand all round

uniform vec3 shade_sky = vec3(0.0);              // light of the sky in the shade ...
uniform vec3 shade_floor = vec3(0.0);            // ... and of the floor where the sun lies on it (VfxFields.place_light)
uniform vec4 shade_from = vec4(0.0);             // where that floor and the sunlit walls are (world, short where they stand all round), w: how much of the floor near by it is

varying vec3 v_rest;
varying vec3 v_rn;
varying float v_fresh;       // 1 on a face that broke just now: no old skin, no wear

vec3 turned(vec4 q, vec3 v) {
	return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}

vec3 soften(vec3 p, vec3 d, float s) {
	// slow oscillation of the molten body, heavier than water: low frequency, small amplitude
	float w = sin(dot(d, vec3(3.1, 2.3, 1.7)) + u_time * 2.1) * 0.5 + sin(dot(d, vec3(-2.2, 3.7, 2.9)) - u_time * 1.6) * 0.5;
	vec3 blob = d * (0.93 + 0.055 * w);
	vec3 q = mix(p, blob, s * 0.88);
	float h = dot(q, u_down);
	vec3 lat = q - u_down * h;
	// sag: weight gathers at the bottom, the top slumps and flattens
	lat *= 1.0 + s * (0.16 * smoothstep(-0.4, 0.8, h) - 0.10 * smoothstep(0.2, 1.0, -h));
	h = mix(h, h * (h > 0.0 ? 0.92 : 0.80), s);
	vec3 q2 = lat + u_down * h;
	// two slow drips pulling out of the underside
	float d1 = pow(max(dot(d, normalize(u_down + vec3(0.22, 0.05, -0.16))), 0.0), 22.0);
	float d2 = pow(max(dot(d, normalize(u_down + vec3(-0.30, -0.04, 0.24))), 0.0), 34.0);
	q2 += u_down * s * (d1 * 0.30 * (0.6 + 0.4 * sin(u_time * 1.3)) + d2 * 0.24 * (0.6 + 0.4 * sin(u_time * 1.7 + 2.0)));
	return q2 + u_stretch * dot(q2, u_stretch);
}

void vertex() {
	v_rest = VERTEX;
	v_rn = NORMAL;
	v_fresh = 0.0;
	if (u_wall > 1.5) {
		int k = int(UV2.x + 0.5);
		vec4 q = u_turn[k];
		v_fresh = COLOR.b;
		VERTEX = turned(q, (VERTEX - u_centre[k].xyz) * u_scale * u_place[k].w) + u_place[k].xyz;
		NORMAL = turned(q, normalize(NORMAL / u_scale));
		TANGENT = turned(q, normalize(TANGENT * u_scale));
		BINORMAL = turned(q, normalize(BINORMAL * u_scale));
	} else if (u_wall > 0.5) {
		float delay = COLOR.r;
		float t = clamp((u_rise - delay * 0.35) / 0.65, 0.0, 1.0);
		t = mix(1.0 - pow(1.0 - t, 3.0), t * t * (3.0 - 2.0 * t), u_sinks);
		float crumble = u_damage * u_damage * 0.06 * (COLOR.g - 0.5);
		VERTEX.y += (t - 1.0) * 1.18;
		VERTEX.x += crumble * VERTEX.y * 2.0;
		VERTEX.z += crumble * VERTEX.y * 3.0 + (1.0 - t) * 0.05 * (COLOR.g - 0.5);
	} else {
		float pre = smoothstep(0.30, 1.0, u_heat) * 0.26;        // corners round off and the body settles before it lets go
		float s = mix(pre, 1.0, smoothstep(0.02, 1.0, u_melt));
		if (s > 0.001) {
			vec3 d = normalize(VERTEX);
			vec3 tx = TANGENT;
			vec3 bx = cross(NORMAL, TANGENT);
			vec3 p = soften(VERTEX, d, s);
			vec3 pt = soften(normalize(d + tx * 0.08) * length(VERTEX), normalize(d + tx * 0.08), s);
			vec3 pb = soften(normalize(d + bx * 0.08) * length(VERTEX), normalize(d + bx * 0.08), s);
			vec3 sn = cross(pt - p, pb - p);
			sn = dot(sn, d) < 0.0 ? -sn : sn;
			NORMAL = normalize(mix(NORMAL, normalize(sn + d * 1e-5), s));
			TANGENT = normalize(TANGENT - NORMAL * dot(TANGENT, NORMAL));
			BINORMAL = normalize(cross(NORMAL, TANGENT));
			VERTEX = p;
		}
	}
}

vec4 crust_tri(vec3 p, vec3 w) {
	vec4 a = texture(crust_tex, p.zy + 0.13);
	vec4 b = texture(crust_tex, p.xz + 0.37);
	vec4 c = texture(crust_tex, p.xy + 0.71);
	return a * w.x + b * w.y + c * w.z;
}

void fragment() {
	vec4 at = mix(texture(atlas_tex, UV), vec4(0.5, 0.5, 0.92, 0.56), v_fresh);
	float tile = u_wall > 0.5 ? 6.5 : 7.5;
	tile = mix(tile, u_scale.x < 0.9 ? 12.0 * u_scale.x : 6.5, v_fresh);         // a broken face of a small stone: grain of the same size in the hand
	vec4 det = texture(detail_tex, UV * tile + u_seed * 0.17);
	vec4 fine = texture(detail_tex, UV.yx * tile * 3.3 + u_seed * 0.29);         // second octave: holds up when the stone is near the camera
	float soft = smoothstep(0.08, 0.95, u_melt);
	vec2 nb = (at.rg * 2.0 - 1.0) * (1.0 - soft * 0.92);
	vec2 nd = ((det.rg * 2.0 - 1.0) * (0.62 + 0.55 * v_fresh) + (fine.gr * 2.0 - 1.0) * (0.45 + 0.35 * v_fresh)) * (1.0 - soft);
	vec3 nt = normalize(vec3(nb + nd, 1.0));
	vec3 n = normalize(TANGENT * nt.x + BINORMAL * nt.y * -1.0 + NORMAL * nt.z);
	float ao = mix(at.b, 1.0, soft);
	float cav = det.b;
	float edge = smoothstep(0.68, 0.88, at.a) * (1.0 - soft);
	float crev = smoothstep(0.46, 0.25, at.a) * (1.0 - soft);
	// stone body: quiet value steps, tone drift per stone, worn pale edges, dark fractures
	float tone = 0.86 + 0.28 * fract(u_seed * 0.6180);
	float patches = texture(detail_tex, UV * 1.3 + u_seed * 0.31).b;
	vec3 alb = tint * tone * (0.62 + 0.32 * cav + 0.18 * det.a + 0.22 * fine.b) * (0.80 + 0.40 * patches);
	alb = mix(alb, alb * vec3(1.16, 1.02, 0.86), smoothstep(0.35, 0.8, patches) * 0.55);
	alb = mix(alb, vec3(0.62, 0.57, 0.50) * (0.7 + 0.5 * det.a), edge * 0.34);
	alb *= 1.0 - 0.60 * crev;
	alb *= mix(0.45, 1.0, ao);
	float up = (INV_VIEW_MATRIX * vec4(n, 0.0)).y;
	float dust = smoothstep(0.35, 0.95, up) * u_dust * (0.45 + 0.75 * cav) * (1.0 - edge * 0.5);
	alb = mix(alb, dust_tint * 0.80, clamp(dust, 0.0, 0.75));
	float chip = 0.0;
	if (u_wall > 1.5) {
		// Where it broke: bare stone in its own uneven grain, no two facets quite of one tone.
		float grain = texture(detail_tex, UV * 2.3 + 0.41).b;
		alb *= mix(1.0, (0.80 + 0.40 * grain) * mix(0.22, 1.12, u_open), v_fresh);
		// Where a crack runs through the old skin its edges have crumbled: pale, uneven, widest where it was struck hardest. The crack itself is
		// the gap between the pieces, a hair wider here than the corners of the mesh have it.
		float far = texture(crack_tex, UV).r * 0.10;
		float torn = smoothstep(0.30, 0.75, texture(detail_tex, UV * 3.1 + u_seed * 0.23).b * 0.6 + patches * 0.4);
		float wide = u_damage * (0.004 + 0.034 * torn);
		chip = (1.0 - smoothstep(wide * 0.75, wide + 0.002, far)) * (1.0 - v_fresh) * step(0.001, u_damage);
		alb = mix(alb, tint * vec3(1.22, 1.16, 1.06) * tone * (0.62 + 0.5 * fine.b), chip * 0.75);
		float gap = u_damage * (0.0025 + 0.0045 * det.a) * (1.0 - u_open);
		alb *= 1.0 - 0.93 * (1.0 - smoothstep(gap * 0.6, gap + 0.0015, far)) * (1.0 - v_fresh) * step(0.001, u_damage);
		alb *= mix(1.0, 0.72 + 0.28 * smoothstep(0.0, 0.05, far), u_damage * (1.0 - u_open) * (1.0 - v_fresh));
		n = normalize(mix(n, vfx_bump(VERTEX, n, min(far / max(wide, 0.004), 1.0), 0.014), chip * 0.8));
	}
	alb = mix(alb, vec3(dot(alb, vec3(0.3, 0.5, 0.2))) * vec3(0.72, 0.69, 0.66), u_rubble * 0.7);
	alb = mix(alb, alb * 1.35 + dust_tint * 0.10, u_find);
	float rough = mix(0.93, 0.78, edge * (1.0 - chip));
	if (u_damage > 0.0 && u_wall < 1.5) {
		float dk = smoothstep(1.0 - u_damage * 0.26, 1.05 - u_damage * 0.26, texture(crust_tex, UV * 1.6 + 0.2).g);
		alb = mix(alb, vec3(0.018, 0.016, 0.014), dk * 0.92);
	}
	alb *= mix(1.0, 0.5, u_wet);
	rough = mix(rough, 0.35, u_wet);
	alb *= 1.0 - 0.34 * u_threat;            // the danger is a dark stone with a burning edge, whatever is behind it; still a stone, not a hole
	vec3 em = vec3(0.0);
	float spec = 0.35;
	float hot = max(u_heat, u_melt);
	if (hot > 0.004) {
		vec3 rn = normalize(v_rn);
		vec3 rd = normalize(v_rest);
		vec3 w = pow(abs(mix(rn, rd, soft)), vec3(5.0));
		w /= w.x + w.y + w.z;
		vec4 cr = crust_tri(v_rest * mix(0.46, 0.33, soft) + u_seed * 0.071 + vec3(0.0, u_time * 0.010 * soft, 0.0), w);
		float facing = dot(rd, u_side) * 0.5 + 0.5;
		float lim = smoothstep(0.0, 1.0, length(u_side));
		// local temperature: the heater's side leads by up to a third
		float T = clamp(u_heat * (0.80 + 0.20 * u_heat) + lim * (facing - 0.55) * 0.55 * u_heat * (1.3 - u_heat), 0.0, 1.0);
		// solid stage: glow only inside fissures, which widen as it heats; molten stage: rafts of skin on bright rock
		float cover_solid = mix(1.04, 0.72, pow(clamp((T - 0.05) / 0.95, 0.0, 1.0), 0.62));
		float cover_melt = mix(0.56, 0.96, u_crust) - 0.10 * lim * (facing - 0.5);
		// melt pools low and bares itself in places; elsewhere skins have drifted together into one dark raft
		cover_melt += (0.45 * (patches - 0.5) - 0.12 * dot(rd, u_down)) * (1.0 - 0.8 * u_crust);
		float cover = mix(cover_solid, clamp(cover_melt, 0.40, 1.02), soft);
		float e = mix(0.030, 0.045, soft);
		float glow = smoothstep(cover - e, cover + e, cr.g);
		float depth = clamp((cr.g - cover) / max(1.0 - cover, 0.06), 0.0, 1.0);
		// one scale from cherry red through orange to amber; the deepest melt alone goes pale
		float temp_solid = 0.30 + 0.40 * T + 0.12 * depth * T + 0.10 * T * smoothstep(0.85, 1.0, depth);
		float temp_melt = 0.60 + 0.17 * smoothstep(0.0, 0.7, depth) + 0.14 * smoothstep(0.85, 1.0, depth) + 0.08 * (cr.a - 0.5);
		float temp = mix(temp_solid, temp_melt, soft) * mix(1.0, 0.70, u_crust * soft);
		vec3 skin_c = mix(vec3(0.030, 0.025, 0.023), vec3(0.075, 0.062, 0.055), cr.b) * (0.55 + 0.7 * cr.r);
		alb = mix(alb, alb * vec3(0.50, 0.38, 0.32), smoothstep(0.12, 0.85, T) * 0.85);       // baked darker only as fast as the glow takes over
		alb = mix(alb, skin_c, max(soft, u_crust * step(0.02, u_heat)));
		alb *= 1.0 - glow * 0.9;
		em = vfx_blackbody(temp) * glow * smoothstep(0.02, 0.14, hot);
		// heat bleeding through the thin skin beside every fissure
		float halo = smoothstep(cover - 0.40, cover, cr.g) * (1.0 - glow);
		em += vfx_blackbody(0.16 + 0.30 * max(T, soft)) * halo * halo * max(T, soft) * (1.0 - 0.6 * u_crust);
		// incandescence of the body itself: from dull red to full red as it nears the melting point, uneven like a coal
		float body = smoothstep(0.30, 1.0, T) * (1.0 - glow) * (1.0 - 0.80 * u_crust);
		float coal = clamp(0.35 + 0.90 * (cr.b - 0.35) + 0.5 * (patches - 0.5), 0.15, 1.0) * mix(0.70, 1.15, facing);
		em += vfx_blackbody(0.10 + 0.40 * T * coal) * body * mix(0.95, 0.40, soft);
		float rel = mix(cr.r * 0.5 + 0.5, cr.a * 0.22, glow);
		n = normalize(mix(n, vfx_bump(VERTEX, n, rel, 0.028), max(soft, u_crust * 0.7 * step(0.02, u_heat))));
		rough = mix(rough, mix(0.86, 0.46, glow), soft);
		spec *= 1.0 - 0.85 * max(glow, soft);       // melt shines by itself: no sun highlight may bleach it to cream
	}
	if (u_threat > 0.0) {
		// The outline of the lump, not its facets (one of those would light up as a whole and pass for pale stone): an ember edge, narrow on
		// a raised stone, wider and brighter on one that comes. Its hue is no stone's: limestone, sand and lamplight are all yellower.
		vec3 lump = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * v_rest);
		float nv = clamp(dot(normalize(lump + 0.35 * normalize(NORMAL)), normalize(VIEW)), 0.0, 1.0);
		float rim = smoothstep(mix(0.40, 0.48, u_threat), 0.14, nv);
		alb *= 1.0 - 0.45 * u_threat * smoothstep(0.62, 0.36, nv);        // scorched beside the edge: that is what it burns against
		float coals = 0.62 + 0.60 * smoothstep(0.30, 0.70, 0.5 * fine.b + 0.5 * patches);        // uneven like a coal, not a drawn line
		em += mix(vec3(1.0, 0.09, 0.006), vec3(1.0, 0.20, 0.018), rim * coals) * rim * coals * (0.70 + 0.75 * u_threat * u_threat) * expo;
	}
	// Form in the shade: cool from above, warm from below and from the side where the floor lies in the sun; it does not get into cracks and
	// hollows, and worn edges catch it. Beside the sun itself it is next to nothing.
	vec3 wn = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	float low = mix(u_wall > 0.5 ? 1.45 : 1.0, 0.14, smoothstep(0.1, 1.5, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y));
	float side = max(dot(wn.xz, shade_from.xz), 0.0);
	vec3 fill = shade_sky * (0.20 + 1.15 * smoothstep(-0.1, 1.0, wn.y)) + shade_floor * low * (mix(0.22, 1.0, shade_from.w) * (0.55 - 0.45 * wn.y) + 2.6 * side);
	em += alb * fill * (ao * ao * (0.45 + 1.55 * cav) * (1.0 - 0.75 * crev) * (1.0 + 1.1 * edge)) * (1.0 - 0.40 * u_threat);
	float facing = 0.5 + 0.5 * dot((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz, near_dir);
	em += alb * near_color * (0.90 + 0.05 * sin(TIME * 7.3) + 0.03 * sin(TIME * 13.1 + 1.7) + 0.02 * sin(TIME * 23.7 + 0.4))        // flickers with the fighters and the walls
		* facing * facing * (0.8 - 0.35 * u_rubble);
	NORMAL = n;
	ALBEDO = alb;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = em;
}
