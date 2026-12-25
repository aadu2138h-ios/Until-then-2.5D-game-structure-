shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;

uniform float curb_y : hint_range(0.0, 1.0) = 0.84;
uniform float reflection_strength : hint_range(0.0, 1.0) = 0.45;
uniform float wave_amp : hint_range(0.0, 0.03) = 0.004;
uniform float wave_freq : hint_range(1.0, 80.0) = 28.0;
uniform vec4 puddle_tint : source_color = vec4(0.95, 0.72, 0.45, 0.22);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float smooth_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void fragment() {
	if (SCREEN_UV.y < curb_y) {
		COLOR = vec4(0.0);
	} else {
		float dy = SCREEN_UV.y - curb_y;
		float wave = sin(dy * wave_freq * 6.28318 + TIME * 2.4 + UV.x * 16.0) * wave_amp;
		wave += cos(UV.y * wave_freq * 3.1 + TIME * 1.7) * (wave_amp * 0.45);

		vec2 refl_uv = vec2(
			clamp(SCREEN_UV.x + wave, 0.0, 1.0),
			clamp(curb_y - dy * 1.12, 0.0, 1.0)
		);
		vec3 refl_col = texture(screen_texture, refl_uv).rgb;

		// Organic elongated horizontal puddle patches along lower road
		float n_coarse = smooth_noise(vec2(UV.x * 7.5 + 1.3, UV.y * 3.4));
		float n_detail = smooth_noise(vec2(UV.x * 19.0 + 4.1, UV.y * 8.5));
		float puddle_field = n_coarse * 0.72 + n_detail * 0.28;
		float puddle_mask = smoothstep(0.42, 0.64, puddle_field);
		float edge_fade = smoothstep(0.0, 0.08, UV.y) * smoothstep(1.0, 0.88, UV.y);
		puddle_mask *= edge_fade;

		// Subtle specular ripple sheen on water surface
		float shimmer = smoothstep(0.65, 0.98, sin(UV.x * 42.0 + dy * 110.0 + TIME * 2.2) * 0.5 + 0.5);
		vec3 water_col = mix(refl_col * 0.88, puddle_tint.rgb, clamp(puddle_tint.a + shimmer * 0.10, 0.0, 0.65));

		float alpha = clamp(puddle_mask * reflection_strength, 0.0, 0.90);
		COLOR = vec4(water_col, alpha);
	}
}
