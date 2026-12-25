shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;

uniform float vignette_strength : hint_range(0.0, 2.0) = 0.45;
uniform float crimson_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float grain_amount : hint_range(0.0, 0.25) = 0.025;
uniform float static_amount : hint_range(0.0, 1.0) = 0.0;
uniform float desaturate : hint_range(0.0, 1.0) = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 res = vec2(640.0, 360.0);
	vec2 pix = floor(uv * res);

	// Subtle horizontal static tear when horror static is active
	if (static_amount > 0.001) {
		float line_noise = hash12(vec2(pix.y, floor(TIME * 24.0))) - 0.5;
		float tear_mask = step(0.88 - static_amount * 0.25, hash12(vec2(floor(TIME * 18.0), pix.y * 0.37)));
		uv.x += line_noise * static_amount * 0.028 * tear_mask;
	}

	vec4 tex = texture(screen_texture, clamp(uv, vec2(0.0), vec2(1.0)));
	vec3 col = tex.rgb;

	// Desaturate with a subtle cold slate shadow shift
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 cool_gray = vec3(luma * 0.94, luma * 0.97, luma * 1.04);
	col = mix(col, cool_gray, clamp(desaturate, 0.0, 1.0));

	// Elliptical screen edge distance
	vec2 centered = (SCREEN_UV - vec2(0.5)) * vec2(1.18, 1.0);
	float dist = length(centered) * 1.4142;

	// Dark vignette that tightens inward with anxiety
	float vig_inner = mix(0.58, 0.32, clamp(crimson_intensity, 0.0, 1.0));
	float vig_edge = smoothstep(vig_inner, 1.15, dist);
	float dark_factor = 1.0 - clamp(vig_edge * vignette_strength * 0.72, 0.0, 0.92);
	col *= dark_factor;

	// Bruised-crimson anxiety vignette pulse
	if (crimson_intensity > 0.001) {
		float pulse = 0.85 + 0.15 * sin(TIME * 6.5);
		float crim_edge = smoothstep(0.36, 1.08, dist);
		vec3 crimson_tint = vec3(0.46, 0.03, 0.07);
		col = mix(col, crimson_tint, clamp(crim_edge * crimson_intensity * 0.65 * pulse, 0.0, 0.82));
	}

	// Crisp pixel-snapped film grain
	if (grain_amount > 0.0001) {
		float g = hash12(pix + vec2(floor(TIME * 14.0) * 17.0, floor(TIME * 11.0) * 31.0)) - 0.5;
		col += g * grain_amount;
	}

	// Analog static snow + faint scanlines during horror beats
	if (static_amount > 0.001) {
		float s = hash12(pix + vec2(floor(TIME * 48.0) * 53.0, floor(TIME * 37.0) * 19.0));
		float scan = 0.92 + 0.08 * sin(pix.y * 3.14159 + TIME * 40.0);
		vec3 snow = vec3(s * 0.85, s * 0.90, s);
		col = mix(col * scan, snow, clamp(static_amount * 0.32, 0.0, 0.45));
	}

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
