shader_type spatial;
render_mode cull_disabled, shadows_disabled;

// Fluffy zoysia blades (2 Dec 2026, Hayden: "the uniquely fluffy, cushiony, and lumpy texture"). scripts/grass_shells.gd
// draws a grassy ground mesh a few more times as thin layers ("shells") floating just above it, each a little higher,
// and this shader keeps only the spots on each layer where a blade passes through, so up close the turf stands up as
// real soft fur instead of a flat picture. The blades are taller on the cushions' tops (the same lumps the ground is
// shaded with, scripts/zoysia.gdshaderinc), combed over round each cushion, and lean with the wind's gusts.
//
// We read open-source shell-grass work first (Hayden's rule): Arnklit/ShellFurGodot (MIT: layered shells, blade masks
// from noise, wind and a growth fade), HaruYou27/Godot-MultiMesh-Shell-Texturing (MIT: all the layers in one MultiMesh,
// the instance number telling each one its height) and Ivorforce/godot-grass-shells (MIT). Ideas only, the shader is
// our own. Only near the camera: past fade_end the layers sink into the ground and draw nothing.

uniform vec4 base : source_color = vec4(1.0);
uniform bool use_vertex = false;
uniform bool vertex_srgb = true;
uniform sampler2DArray albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float turf_tile = 1.2;
uniform float texture_gain = 1.25;
uniform int force_layer = -1;
uniform vec3 path_tint = vec3(-1.0);
uniform vec3 sand_tint = vec3(-1.0);
uniform float moss_amount = 0.2;

uniform float shells = 8.0;                      // how many layers grass_shells.gd made
uniform float height = 0.12;                     // metres from the ground to the tallest blade's tip
uniform float density = 26.0;                    // blades per metre each way
uniform float fade_start = 6.0;
uniform float fade_end = 15.0;
uniform float wind = 1.0;
uniform vec2 wind_dir = vec2(0.8, 0.6);

varying vec3 wpos;
varying vec3 wnorm;
varying vec3 vcol;
varying float layer;
varying float grow;

#include "res://scripts/zoysia.gdshaderinc"

void vertex() {
	layer = (float(INSTANCE_ID) + 1.0) / shells;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	grow = 1.0 - smoothstep(fade_start, fade_end, distance(w, CAMERA_POSITION_WORLD));
	VERTEX += NORMAL * height * layer * grow;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vcol = COLOR.rgb;
	if (use_vertex && vertex_srgb && !OUTPUT_IS_SRGB) {
		vcol = mix(pow((vcol + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), vcol * (1.0 / 12.92),
			lessThan(vcol, vec3(0.04045)));
	}
}

void fragment() {
	// Cheapest checks first: too far, too steep, or not turf (paths, sand, mossy patches keep their flat look)
	float dist = distance(wpos, CAMERA_POSITION_WORLD);
	if (grow < 0.02 || dist > fade_end) {
		discard;
	}
	vec3 N = normalize(wnorm);
	vec2 p = wpos.xz;
	float tw = smoothstep(0.75, 0.88, N.y);
	if (force_layer >= 0) {
		tw *= float(force_layer == 0);
	} else {
		tw *= 1.0 - smoothstep(0.55 - moss_amount * 0.5, 0.75 - moss_amount * 0.5, fbm(p * 0.045 + vec2(3.0, 8.0)));
		vec3 c0 = use_vertex ? vcol : vec3(1.0);
		if (use_vertex && path_tint.r >= 0.0) {
			tw *= smoothstep(0.06, 0.16, distance(c0, path_tint));
		}
		if (use_vertex && sand_tint.r >= 0.0) {
			tw *= smoothstep(0.08, 0.2, distance(c0, sand_tint));
		}
	}
	if (tw < 0.5) {
		discard;
	}

	// The cushion under this spot, and which way its blades are combed
	vec2 cid;
	vec2 mid;
	float h = cushion(p, cid, mid);
	float twist = (hash(cid + 11.0) - 0.5) * 2.4;
	vec2 comb = mat2(vec2(cos(twist), sin(twist)), vec2(-sin(twist), cos(twist))) * normalize(-mid + 0.0001);
	vec2 wd = normalize(wind_dir);
	float gust = clamp(fbm(p * 0.07 - wd * TIME * 0.9 * wind) * 1.6 - 0.45, 0.0, 1.0) * wind;
	float sway = sin(TIME * 2.6 * wind + dot(p, wd) * 1.7 + hash(floor(p * 3.0)) * 2.0);
	vec2 lean = comb * 0.9 + wd * (gust * 1.6 + sway * 0.25 * wind);
	// Blades bend more the higher up they are (the layer squared), so the bottom stays rooted
	vec2 q = (p - lean * layer * layer * height * 1.4) * density;
	vec2 cell = floor(q);
	vec2 f = fract(q) - 0.5 - (vec2(hash(cell + 1.7), hash(cell + 9.1)) - 0.5) * 0.5;
	float tall = (0.45 + 0.55 * hash(cell)) * (0.68 + 0.32 * h) * tw * grow;
	float thick = 0.5 * (1.0 - layer / max(tall, 0.001));
	// Each tuft is narrower across than along the way it's combed, so it reads as blades lying over, not dots
	vec2 ld = normalize(lean + 0.0001);
	vec2 fl = vec2(dot(f, ld), dot(f, vec2(-ld.y, ld.x)) * 1.9);
	if (layer > tall || length(fl) > thick) {
		discard;
	}

	// The ground's own colour at this spot (as ground_surface.gdshader works it out), darker down among the blades
	vec3 c = base.rgb;
	if (use_vertex) {
		c *= vcol;
	}
	vec3 turf = texture(albedo_tex, vec3(p / turf_tile, 0.0)).rgb;
	c *= mix(1.0, 0.82 + 0.34 * fbm(p * 0.03), 1.0) * turf * texture_gain;
	float up = layer / max(tall, 0.001);
	// The same cushion shading and sheen as the ground under it, so the lumps still show through the fur
	vec2 look = normalize((CAMERA_POSITION_WORLD - wpos).xz + 0.0001);
	float sheen = dot(normalize(lean), -look);
	c *= mix(0.78, 1.1, h) * (1.0 + sheen * 0.16 + gust * 0.12);
	c *= mix(0.7, 1.12, up);
	c = mix(c, c * vec3(1.08, 1.06, 0.88), up * up * 0.6);
	ALBEDO = clamp(c * (1.0 + gust * 0.1), vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.8;
	AO = mix(0.6, 1.0, up);
	AO_LIGHT_AFFECT = 0.4;
	// Light comes through thin blades a little (back lighting), which is what makes a lawn glow soft in low sun
	BACKLIGHT = vec3(0.25) * up;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(N + vec3(lean.x, 0.0, lean.y) * 0.35), 0.0)).xyz);
}
