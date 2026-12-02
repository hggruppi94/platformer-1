shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// The Moon Tarn's ice (scripts/quarter_land.gd): dark deep water seen through clear ice in the middle, frost
// creeping in from the shore, cracks that glow faintly teal like the props' rune cracks, and a moonlit sheen.
// The edge fades out so the ice melts into the frosty ground instead of ending in a hard ring.

uniform float radius = 14.5;
uniform vec3 deep : source_color = vec3(0.05, 0.09, 0.22);
uniform vec3 clear_ice : source_color = vec3(0.28, 0.42, 0.72);
uniform vec3 frost : source_color = vec3(0.78, 0.86, 1.0);
uniform vec3 glow : source_color = vec3(0.35, 1.0, 0.9);
uniform float mystic = 1.0;

varying vec2 wpos;
varying vec2 lpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	lpos = VERTEX.xz;
}

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash2(i).x, b = hash2(i + vec2(1, 0)).x, c = hash2(i + vec2(0, 1)).x, d = hash2(i + vec2(1, 1)).x;
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Distance to the nearest cell edge: thin lines where the ice has cracked
float cracks(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	float d1 = 8.0, d2 = 8.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y));
		vec2 o = hash2(i + g);
		float d = length(g + o - f);
		if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
	}
	return d2 - d1;
}

void fragment() {
	float r = length(lpos) / radius;
	float n = noise(wpos * 0.35) * 0.6 + noise(wpos * 1.3) * 0.4;
	// Frost: thick at the shore, in drifts across the middle
	float rim = smoothstep(0.55, 0.95, r + (n - 0.5) * 0.35);
	float drift = smoothstep(0.62, 0.8, noise(wpos * 0.18 + 3.0)) * 0.5;
	float fr = clamp(rim + drift, 0.0, 1.0);
	vec3 col = mix(deep, clear_ice, smoothstep(0.0, 0.9, r) * 0.8 + n * 0.2);
	col = mix(col, frost, fr * 0.85);
	// Two sizes of cracks, the big ones glowing
	vec2 wob = wpos + vec2(noise(wpos * 0.7), noise(wpos * 0.7 + 7.0)) * 1.2;
	float big = 1.0 - smoothstep(0.0, 0.045, cracks(wob * 0.22));
	float small = 1.0 - smoothstep(0.0, 0.03, cracks(wob * 0.8));
	col = mix(col, frost * 1.1, small * 0.35 * (1.0 - fr));
	col = mix(col, vec3(0.9, 0.97, 1.0), big * 0.5);
	float pulse = 0.75 + 0.25 * sin(TIME * 0.8 + n * 6.0);
	EMISSION = glow * (big * 0.9 * pulse + small * 0.12) * mystic * (1.0 - fr * 0.6);
	// A few sparkles of frost catching the moon
	float sp = step(0.985, hash2(floor(wpos * 6.0)).x) * fr;
	EMISSION += vec3(0.8, 0.9, 1.0) * sp * (0.5 + 0.5 * sin(TIME * 3.0 + hash2(floor(wpos * 6.0)).y * 20.0));
	ALBEDO = col;
	ROUGHNESS = mix(0.06, 0.7, fr);
	METALLIC = 0.15;
	SPECULAR = 0.8;
	RIM = 0.5;
	RIM_TINT = 0.6;
	ALPHA = 1.0 - smoothstep(0.88, 1.0, r);
}
