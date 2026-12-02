shader_type canvas_item;

// The pause menu's backdrop (scripts/pause_menu.gd): the game behind, blurred, darkened and tinted purple so the
// menu stands out. Nine taps of a smaller copy of the screen (a mipmap) make a soft blur that costs next to nothing.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur = 3.0;                       // which mipmap: higher is blurrier
uniform vec4 tint : source_color = vec4(0.12, 0.05, 0.22, 1.0);
uniform float tint_amount = 0.55;

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * exp2(blur);
	vec3 c = vec3(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			c += textureLod(screen_tex, SCREEN_UV + vec2(float(x), float(y)) * px, blur).rgb;
		}
	}
	c /= 9.0;
	// A little darker at the edges, so the eye goes to the middle
	float vig = smoothstep(0.95, 0.25, distance(SCREEN_UV, vec2(0.5)));
	c = mix(c, tint.rgb, tint_amount) * mix(0.7, 1.0, vig);
	COLOR = vec4(c, 1.0);
}
