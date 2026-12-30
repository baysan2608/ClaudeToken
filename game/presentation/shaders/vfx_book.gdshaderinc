// Reads the books of baked gas (tex/gas_*.png, written by vfx/bake/bake_gas.py; their numbers: vfx/gas_books.gd). Include after vfx_common.gdshaderinc.
//
// A book is a sheet of cells, one per moment. Each cell also holds the way its gas goes until the next moment, so a card can glide: this moment is
// pushed forward along that way, the next one pulled back, and the two are mixed. No step shows, however slowly time runs.
// Cost: 3 reads per pixel (the way, this moment, the next one). No loops, no branches on pixels.
//
//   at       place on the card, 0..1, y down (UV of a quad)
//   moment   0 .. moments - 1, with a fraction (GasBooks.moment)
//   first    number of the cell with moment 0 of this view, variant or loop (GasBooks.first)
//   last     moments - 1 for gas that ends; for a loop the number of moments (the last glides back into the first)
//   grid     columns, rows
//   reach    cells per moment at full scale of the motion (GasBooks.reach)
//   warp     a push in cells from the caller's own noise, or vec2(0.0)
//   dx, dy   dFdx(at), dFdy(at), taken by the caller outside of any branch
//
// No `mediump` on parameters of functions: Godot 4.7.2 cannot read such a shader when it prepares it for Vulkan ("SPIR-V Parsing error") and leaves it as it is.

// One cell. The footprint comes from the card, not from the jumping cell address, so no line shows between cells; the clamp keeps smaller
// mip levels inside the cell too.
vec4 book_read(sampler2D book, vec2 at, float cell, vec2 grid, vec2 dx, vec2 dy) {
	vec2 corner = vec2(mod(cell, grid.x), floor((cell + 0.5) / grid.x));
	return textureGrad(book, (corner + clamp(at, 0.012, 0.988)) / grid, dx / grid, dy / grid);
}

// Fire (gas_jet, gas_ball): x = heat, y = cover.
mediump vec2 book_glide(sampler2D book, vec2 at, float moment, float first, float last, bool loops, vec2 grid, float reach, vec2 warp, vec2 dx, vec2 dy) {
	float i = min(floor(moment), last - 1.0);
	float f = clamp(moment - i, 0.0, 1.0);
	float j = loops ? mod(i + 1.0, last) : i + 1.0;
	vec2 way = (book_read(book, at, first + i, grid, dx, dy).ba * 2.0 - 1.0) * reach;
	mediump vec2 a = book_read(book, at + warp - way * f, first + i, grid, dx, dy).rg;
	mediump vec2 b = book_read(book, at + warp + way * (1.0 - f), first + j, grid, dx, dy).rg;
	// heat counts by how much gas carries it: an empty place must not cool the other moment
	mediump float cover = mix(a.y, b.y, f);
	return vec2(mix(a.x * a.y, b.x * b.y, f) / max(cover, 0.004), cover);
}

// Steam and smoke (gas_wisp with gas_wisp_motion): x = light from the right, y = from above, z = from the left, w = cover.
mediump vec4 book_glide_steam(sampler2D book, sampler2D motion, vec2 at, float moment, float first, float last, vec2 grid, float reach, vec2 warp, vec2 dx, vec2 dy) {
	float i = min(floor(moment), last - 1.0);
	float f = clamp(moment - i, 0.0, 1.0);
	vec2 way = (book_read(motion, at, first + i, grid, dx, dy).rg * 2.0 - 1.0) * reach;
	mediump vec4 a = book_read(book, at + warp - way * f, first + i, grid, dx, dy);
	mediump vec4 b = book_read(book, at + warp + way * (1.0 - f), first + i + 1.0, grid, dx, dy);
	mediump float cover = mix(a.a, b.a, f);
	return vec4(mix(a.rgb * a.a, b.rgb * b.a, f) / max(cover, 0.004), cover);
}

// What fire looks like, premultiplied (blend_premul_alpha): ALBEDO = rgb, ALPHA = a. Hot gas shines and hides little, cooled gas is soot and hides.
// fade 0..1 = how much of the flame is there at all.
mediump vec4 book_flame(vec2 gas, float fade) {
	// compression and the glide even the folds out: this makes the cool ones dark again
	mediump float heat = max(gas.x - 0.80 * max(0.86 - gas.x, 0.0), 0.0);
	// thin gas is frayed, and shines without hiding what is behind it: a pane of orange glass is what gives painted fire away
	mediump float a = gas.y * smoothstep(0.06, 0.62, gas.y);
	// gas that no longer burns turns to soot before it could turn red: what is left of the glow is short and deep orange
	mediump float burns = smoothstep(0.30, 0.56, heat);
	a *= mix(0.80, 1.0, burns) * fade;
	mediump vec3 soot = vec3(0.022, 0.016, 0.012) * expo;
	mediump vec3 c = mix(soot, vfx_blackbody(0.21 + 0.79 * heat), burns);
	return vec4(c * a, a * mix(0.72, 0.94, burns) * (0.40 + 0.60 * a));
}

// Light on steam or smoke. gas = book_glide_steam; sun_card = the way to the light in the card's own axes (x right, y up, z toward the eye), length 1;
// sun, sky = their colours. Light from behind shines through thin gas. The result is not yet multiplied by cover.
mediump vec3 book_lit(vec4 gas, vec3 sun_card, vec3 sun, vec3 sky) {
	mediump float side = sun_card.x > 0.0 ? gas.x : gas.z;
	mediump float front = 0.5 + 0.5 * gas.y;
	mediump float through = mix(1.15, 0.35, gas.w);
	vec3 w = sun_card * sun_card;
	mediump float up = sun_card.y > 0.0 ? gas.y : 0.35 * gas.y;
	return sun * (side * w.x + up * w.y + (sun_card.z > 0.0 ? front : through) * w.z) + sky * (0.35 + 0.65 * gas.y);
}

// Gas thins out in front of the fighter the player watches. For the vertex shader: where a corner lies beside him as the lens sees it (1 = the edge of his
// outline), and how far in front of him it is (0 behind .. 1). focus = his chest, w = 1 if there is one.
vec3 gas_watch(vec3 view_pos, vec4 focus, mat4 view) {
	if (focus.w < 0.5) {
		return vec3(9.0, 9.0, 0.0);
	}
	vec3 at = (view * vec4(focus.xyz, 1.0)).xyz;
	vec2 beside = view_pos.xy / max(-view_pos.z, 0.1) * -at.z - at.xy;
	return vec3(beside / vec2(0.42, 1.05), smoothstep(-0.1, 0.4, view_pos.z - at.z));
}

// For the pixel: 0 clear of him .. 1 right in front of him.
mediump float gas_before(vec3 watch) {
	return (1.0 - smoothstep(0.75, 1.35, length(watch.xy))) * watch.z;
}

// Fire in front of the player himself is torn into tongues, not made thinner: gas half seen through looks like orange glass. n = noise 0..1, before = gas_before.
mediump float gas_torn(float n, float before) {
	return mix(1.0, smoothstep(0.52, 0.66, n) * 0.85, before);
}
