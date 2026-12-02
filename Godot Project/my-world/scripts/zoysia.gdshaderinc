// Shared by scripts/ground_surface.gdshader and scripts/grass_shells.gdshader (2 Dec 2026): the noise and the zoysia
// cushions, so the fluffy blades stand up on exactly the lumps the ground underneath is shaded with.

uniform float lump_size = 0.55;                  // metres across one cushion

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

// The cushions: soft cellular lumps (a smooth Voronoi, so they're round with gentle dips between, never sharp seams),
// warped hard so they come in all shapes, two sizes laid over each other, and a slow swell under them. Gives the height
// (1 on a cushion's top, 0 down in a dip), which cushion it is, and where its middle is.
float cushion(vec2 q, out vec2 cid, out vec2 mid) {
	vec2 s = q / lump_size + (vec2(fbm(q * 0.23), fbm(q * 0.23 + vec2(5.2, 1.3))) - 0.5) * 2.2;
	vec2 i = floor(s);
	vec2 f = fract(s);
	float acc = 0.0;
	float f1 = 8.0;
	cid = i;
	mid = vec2(0.5);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = vec2(float(x), float(y));
			vec2 pt = c + 0.1 + 0.8 * vec2(hash(i + c), hash(i + c + 31.7));
			float d = length(pt - f);
			acc += exp(-7.0 * d);
			if (d < f1) {
				f1 = d;
				cid = i + c;
				mid = pt - f;
			}
		}
	}
	float sm = -log(acc) / 7.0;
	float small = 1.0 - smoothstep(-0.15, 0.75, sm);
	// Bigger, lazier mounds under the small cushions
	float bigm = fbm(q / (lump_size * 3.2) + vec2(7.0, 3.0));
	return clamp(small * 0.65 + smoothstep(0.3, 0.75, bigm) * 0.45, 0.0, 1.0);
}

float cushion_h(vec2 q) {
	vec2 a;
	vec2 b;
	return cushion(q, a, b);
}
