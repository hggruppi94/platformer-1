shader_type spatial;

// Ground surfaces (1 Dec 2026, Hayden: "redo the map ... more realistic map surfaces", "I want this game to feel
// mystical"). scripts/world_detail.gd puts this on the big grassy grounds in place of ground_detail.gdshader. It keeps
// the ground's own colour (its material's, times its vertex colours, so each builder's palette and each place's look stay
// the same) and lays real baked surfaces under it (tools/build_prop_surfaces.py batch nineteen), each baked pale so it
// takes that colour:
//   0 turf (short grass), 1 moss_ground (mossy earth), 2 cobble_path, 3 sand, 4 cliff_strata (up steep slopes)
// Which surface a spot gets comes from its colour (near the place's path or sand colour, see path_tint and sand_tint),
// how steep it is, and slow noise (meadow and moss in patches). Where two meet, the one standing higher wins (each
// patch's baked AO stands in for its height), so grass grows up between cobbles rather than fading into them.
// Every patch is read twice, turned and shifted, and the two are mixed by noise, so the repeat doesn't show.
//
// The mystical part, to match the props' style test (Hayden: "I want the terrain to have similar treatment"): faint
// teal threads glowing in the cracks and between the moss, now and then an old carved rune glowing in a path stone or a
// cliff face, a ring of glowing specks in the grass like a fairy ring, a soft moonlit sheen on the ground's edges, and
// in the Void the old twinkling specks (glints). glow_colour and mystic set it per place.

uniform vec4 base : source_color = vec4(1.0);
uniform bool use_vertex = false;
uniform bool vertex_srgb = true;
uniform float metallic = 0.0;
uniform float patches = 1.0;
uniform float glints = 0.0;
uniform vec3 glint_colour = vec3(0.7, 1.0, 1.0);

uniform sampler2DArray albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tiles = vec4(1.2, 2.0, 2.0, 2.0);   // metres one patch covers: turf, moss, cobbles, sand
uniform float strata_tile = 4.0;

uniform int force_layer = -1;                    // a ground that's all one surface (a lawn, a gravel path): its index
uniform vec3 path_tint = vec3(-1.0);             // the place's path colour (-1: none)
uniform vec3 sand_tint = vec3(-1.0);             // the place's sand colour (-1: none)
uniform float moss_amount = 0.2;                // how much of the grass is mossy earth instead
uniform float texture_gain = 1.25;               // the patches are baked pale: this brings them back to the old brightness

uniform vec3 glow_colour : source_color = vec3(0.45, 0.95, 0.85);
uniform float mystic = 1.0;                      // 0: no glowing threads or fairy rings

varying vec3 wpos;
varying vec3 wnorm;
varying vec3 vcol;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vcol = COLOR.rgb;
	// The same as a StandardMaterial3D with vertex_color_is_srgb (see ground_detail.gdshader)
	if (use_vertex && vertex_srgb && !OUTPUT_IS_SRGB) {
		vcol = mix(pow((vcol + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), vcol * (1.0 / 12.92),
			lessThan(vcol, vec3(0.04045)));
	}
}

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// An old carved rune in a square cell (uv 0..1): a few straight strokes picked by the seed from a ring and a cross of
// lines, so each rune is different. 1 on a stroke, 0 off it.
float seg(vec2 p, vec2 a, vec2 b, float w) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return 1.0 - smoothstep(w * 0.5, w, length(pa - ba * h));
}

float rune(vec2 uv, float seed) {
	vec2 pts[6] = vec2[](vec2(0.5, 0.12), vec2(0.82, 0.32), vec2(0.82, 0.7), vec2(0.5, 0.88), vec2(0.18, 0.7),
		vec2(0.18, 0.32));
	float v = 0.0;
	for (int k = 0; k < 6; k++) {
		float pick = fract(seed * (7.13 + float(k) * 3.7));
		if (pick > 0.45) {
			v = max(v, seg(uv, pts[k], pts[(k + 1 + int(pick * 3.0)) % 6], 0.06));
		}
	}
	v = max(v, seg(uv, vec2(0.5, 0.12), vec2(0.5, 0.88), 0.06) * step(0.5, fract(seed * 19.1)));
	v = max(v, (1.0 - smoothstep(0.04, 0.07, abs(length(uv - 0.5) - 0.22))) * step(0.6, fract(seed * 5.3)));
	return v;
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 4; k++) {
		v += vnoise(p) * a;
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v / 0.9375;
}

// One surface read from above, twice (turned and shifted the second time) and mixed by slow noise so it doesn't
// repeat. Gives colour, the tangent-space normal and ORM.
void read_top(int layer, vec2 p, float tile, float mixer, out vec3 a, out vec3 n, out vec3 o) {
	vec2 uv1 = p / tile;
	vec2 uv2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * uv1 * 0.87 + vec2(0.37, 0.71);
	vec3 a1 = texture(albedo_tex, vec3(uv1, float(layer))).rgb;
	vec3 a2 = texture(albedo_tex, vec3(uv2, float(layer))).rgb;
	vec3 n1 = texture(normal_tex, vec3(uv1, float(layer))).rgb * 2.0 - 1.0;
	vec3 n2 = texture(normal_tex, vec3(uv2, float(layer))).rgb * 2.0 - 1.0;
	// the second read is turned: turn its normal back the same way
	n2.xy = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * n2.xy;
	vec3 o1 = texture(orm_tex, vec3(uv1, float(layer))).rgb;
	vec3 o2 = texture(orm_tex, vec3(uv2, float(layer))).rgb;
	a = mix(a1, a2, mixer);
	n = normalize(mix(n1, n2, mixer));
	o = mix(o1, o2, mixer);
}

void fragment() {
	vec3 c = base.rgb;
	if (use_vertex) {
		c *= vcol;
	}
	float dist = length(VERTEX);
	vec2 p = wpos.xz;
	vec3 N = normalize(wnorm);
	float slope = 1.0 - clamp(N.y, 0.0, 1.0);

	// Which surface goes where
	vec4 w = vec4(1.0, 0.0, 0.0, 0.0);               // turf, moss, cobbles, sand
	if (force_layer >= 0) {
		w = vec4(float(force_layer == 0), float(force_layer == 1), float(force_layer == 2), float(force_layer == 3));
	} else {
		float m = smoothstep(0.55 - moss_amount * 0.5, 0.75 - moss_amount * 0.5, fbm(p * 0.045 + vec2(3.0, 8.0)));
		w = vec4(1.0 - m, m, 0.0, 0.0);
		if (use_vertex && path_tint.r >= 0.0) {
			float d = distance(vcol, path_tint);
			w = mix(w, vec4(0.0, 0.0, 1.0, 0.0), 1.0 - smoothstep(0.06, 0.16, d));
		}
		if (use_vertex && sand_tint.r >= 0.0) {
			float d = distance(vcol, sand_tint);
			w = mix(w, vec4(0.0, 0.0, 0.0, 1.0), 1.0 - smoothstep(0.08, 0.2, d));
		}
	}
	float cliff = smoothstep(0.35, 0.6, slope + (vnoise(p * 0.4) - 0.5) * 0.12);

	// Read the surfaces that are there (others skipped)
	float mixer = smoothstep(0.3, 0.7, fbm(p * 0.11 + vec2(41.0, 5.0)));
	vec3 albedo = vec3(0.0);
	vec3 tn = vec3(0.0);
	vec3 orm = vec3(0.0);
	float best = -1.0;
	vec4 hw = vec4(0.0);
	vec3 la[4];
	vec3 ln[4];
	vec3 lo[4];
	for (int k = 0; k < 4; k++) {
		la[k] = vec3(0.8);
		ln[k] = vec3(0.0, 0.0, 1.0);
		lo[k] = vec3(1.0, 0.9, 0.0);
		if (w[k] > 0.01 && cliff < 0.99) {
			read_top(k, p, tiles[k], mixer, la[k], ln[k], lo[k]);
		}
		hw[k] = w[k] > 0.01 ? w[k] + lo[k].r * 0.6 : -10.0;   // height blending: the higher one shows
		best = max(best, hw[k]);
	}
	float total = 0.0;
	for (int k = 0; k < 4; k++) {
		float b = max(hw[k] - best + 0.25, 0.0);
		albedo += la[k] * b;
		tn += ln[k] * b;
		orm += lo[k] * b;
		total += b;
	}
	albedo /= max(total, 0.0001);
	tn = normalize(tn);
	orm /= max(total, 0.0001);
	// From above: the patch's x along the world's x, its y along the world's z (whiteout blend onto the ground's normal)
	vec3 tnY = vec3(tn.xy + N.xz, abs(tn.z) * N.y);
	vec3 n_world = normalize(tnY.xzy);

	// Steep ground: cliff strata read from the two sides (triplanar without the top), so the bands run level
	if (cliff > 0.01) {
		vec3 bw = abs(N);
		bw.y = 0.0;
		bw = pow(bw, vec3(4.0));
		bw /= max(bw.x + bw.z, 0.0001);
		vec2 uvx = vec2(wpos.z, wpos.y) / strata_tile;
		vec2 uvz = vec2(wpos.x, wpos.y) / strata_tile;
		vec3 ax = texture(albedo_tex, vec3(uvx, 4.0)).rgb;
		vec3 az = texture(albedo_tex, vec3(uvz, 4.0)).rgb;
		vec3 nx = texture(normal_tex, vec3(uvx, 4.0)).rgb * 2.0 - 1.0;
		vec3 nz = texture(normal_tex, vec3(uvz, 4.0)).rgb * 2.0 - 1.0;
		vec3 ox = texture(orm_tex, vec3(uvx, 4.0)).rgb;
		vec3 oz = texture(orm_tex, vec3(uvz, 4.0)).rgb;
		nx = vec3(nx.xy + N.zy, abs(nx.z) * N.x);
		nz = vec3(nz.xy + N.xy, abs(nz.z) * N.z);
		vec3 cn = normalize(nx.zyx * bw.x + nz.xyz * bw.z);
		albedo = mix(albedo, ax * bw.x + az * bw.z, cliff);
		orm = mix(orm, ox * bw.x + oz * bw.z, cliff);
		n_world = normalize(mix(n_world, cn, cliff));
	}

	// Big soft patches from afar, as before
	float big = fbm(p * 0.03);
	float hue = fbm(p * 0.017 + vec2(31.0, 7.0));
	vec3 col = c * mix(1.0, 0.82 + 0.34 * big, patches);
	col = mix(col, col * vec3(0.9, 0.98, 1.12), smoothstep(0.55, 0.8, hue) * 0.7 * patches);
	col = mix(col, col * vec3(1.08, 1.04, 0.86), smoothstep(0.45, 0.2, hue) * 0.5 * patches);

	ALBEDO = clamp(col * albedo * texture_gain, vec3(0.0), vec3(1.0));
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.4;
	// A soft moonlit sheen at grazing angles, stronger on stone than on grass
	RIM = mystic > 0.0 ? 0.25 + 0.35 * (w.z + cliff) : 0.0;
	RIM_TINT = 0.6;
	ROUGHNESS = orm.g;
	METALLIC = metallic;
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	vec3 glow = vec3(0.0);
	float near = 1.0 - smoothstep(25.0, 70.0, dist);
	if (mystic > 0.0) {
		// Glowing threads deep in the cracks and between the moss, in slow wandering veins that breathe
		// thin threads: where wandering noise crosses its middle, broken into runs by a second, slower noise
		float vn = abs(fbm(p * 0.22 + vec2(TIME * 0.006, 0.0)) - 0.5);
		float vein = (1.0 - smoothstep(0.004, 0.022, vn)) * smoothstep(0.42, 0.6, fbm(p * 0.05 + vec2(13.0, 2.0)));
		float crease = mix(1.0, smoothstep(0.7, 0.3, orm.r), 0.6);
		float breathe = 0.7 + 0.3 * sin(TIME * 0.6 + p.x * 0.05 + p.y * 0.03);
		float where = (0.35 * w.x + w.y + w.z * 0.7 + w.w * 0.3 + cliff) * vein * crease;
		glow += glow_colour * where * breathe * 1.3;
		// Now and then an old rune carved into a path stone or a cliff face, glowing faintly
		vec2 ruv = (cliff > 0.5 ? vec2(wpos.x + wpos.z, wpos.y) : p) / 2.2;
		vec2 rcell = floor(ruv);
		float rr = hash(rcell + 77.0);
		if (rr > 0.9 && (w.z > 0.5 || cliff > 0.5)) {
			float g = rune(fract(ruv) * 1.3 - 0.15, rr * 13.0);
			glow += glow_colour * g * (0.9 + 0.3 * sin(TIME * 0.8 + rr * 30.0)) * 1.4;
			ALBEDO *= 1.0 - g * 0.5;
		}
		// Now and then a fairy ring in the grass: a circle of glowing specks
		vec2 cell = floor(p / 36.0);
		float r = hash(cell + 13.0);
		if (r > 0.6 && w.x > 0.4 && cliff < 0.2) {
			vec2 mid = (cell + 0.3 + 0.4 * vec2(hash(cell + 2.0), hash(cell + 6.0))) * 36.0;
			float rad = 1.6 + 1.4 * hash(cell + 9.0);
			vec2 d = p - mid;
			float ring = 1.0 - smoothstep(0.0, 0.25, abs(length(d) - rad));
			float ang = atan(d.y, d.x) * (6.0 + floor(r * 8.0)) / 6.2832;
			float speck = 1.0 - smoothstep(0.08, 0.22, length(vec2(fract(ang) - 0.5, (length(d) - rad) * 1.5)));
			float twinkle = 0.6 + 0.4 * sin(TIME * 1.7 + floor(ang) * 2.1);
			glow += glow_colour * ring * speck * twinkle * 2.2;
		}
		glow *= mystic * mix(0.35, 1.0, near);
	}

	// The Void's ground twinkles here and there (as ground_detail.gdshader)
	if (glints > 0.0) {
		vec2 gg = p * 1.3;
		vec2 gc = floor(gg);
		float gr = hash(gc + 41.0);
		vec2 go = (vec2(hash(gc + 5.0), hash(gc + 9.0)) - 0.5) * 0.6;
		float spot = step(0.9, gr) * (1.0 - smoothstep(0.02, 0.06, length(fract(gg) - 0.5 - go)));
		float beat = pow(0.5 + 0.5 * sin(TIME * (1.0 + gr * 2.0) + gr * 40.0), 6.0);
		glow += glint_colour * spot * beat * near * glints * 2.0;
	}
	EMISSION = glow;
}
