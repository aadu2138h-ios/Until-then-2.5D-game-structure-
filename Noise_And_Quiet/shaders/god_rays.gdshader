shader_type canvas_item;
render_mode blend_add;

uniform float angle = -0.45;
uniform float position = -0.15;
uniform float spread : hint_range(0.0, 1.0) = 0.55;
uniform float cutoff : hint_range(-1.0, 1.0) = 0.12;
uniform float falloff : hint_range(0.0, 1.0) = 0.48;
uniform float edge_fade : hint_range(0.0, 1.0) = 0.22;
uniform float speed = 0.75;
uniform float ray1_density = 8.0;
uniform float ray2_density = 18.0;
uniform float seed = 5.0;
uniform vec4 color : source_color = vec4(1.0, 0.80, 0.44, 0.28);

float random1(vec2 st) {
	return fract(sin(dot(st.xy, vec2(12.9898, 78.233))) * 43758.5453123);
}

float value_noise(vec2 st) {
	vec2 i = floor(st);
	vec2 f = fract(st);
	float a = random1(i);
	float b = random1(i + vec2(1.0, 0.0));
	float c = random1(i + vec2(0.0, 1.0));
	float d = random1(i + vec2(1.0, 1.0));
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(a, b, u.x) + (c - a) * u.y * (1.0 - u.x) + (d - b) * u.x * u.y;
}

mat2 rotate2d(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, -s), vec2(s, c));
}

void fragment() {
	vec2 transformed_uv = (rotate2d(angle) * (UV - vec2(position, 0.0)));
	float safe_spread = max(0.04, spread);
	float ray_div = clamp((transformed_uv.y + 1.2) * safe_spread, 0.12, 2.5);
	vec2 ray1 = vec2(transformed_uv.x * ray1_density / ray_div + sin(TIME * 0.12 * speed) * 0.35 + seed, 1.0);
	vec2 ray2 = vec2(transformed_uv.x * ray2_density / ray_div + cos(TIME * 0.18 * speed) * 0.45 + seed * 1.7, 1.0);

	float n1 = value_noise(vec2(ray1.x, TIME * speed * 0.25));
	float n2 = value_noise(vec2(ray2.x, -TIME * speed * 0.18));
	float rays = clamp(n1 * 0.65 + n2 * 0.45, 0.0, 1.0);
	rays = smoothstep(clamp(cutoff, 0.0, 0.95), 1.0, rays);

	float dist_falloff = clamp(1.0 - UV.y * (0.45 + falloff * 0.75), 0.0, 1.0);
	float ef = max(0.01, edge_fade);
	float edge_x = smoothstep(0.0, ef, UV.x) * smoothstep(1.0, 1.0 - ef, UV.x);
	float edge_y = smoothstep(0.0, ef * 0.6, UV.y) * smoothstep(1.0, 1.0 - ef, UV.y);

	float beam_alpha = rays * dist_falloff * edge_x * edge_y;
	COLOR = vec4(color.rgb, clamp(beam_alpha, 0.0, 1.0) * color.a);
}
