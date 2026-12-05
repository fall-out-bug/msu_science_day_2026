shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

uniform float window_answer = 0.0;
uniform float night_sight : hint_range(0.0, 1.0) = 0.0;

float halo(vec2 uv, vec2 center, vec2 radius) {
	vec2 dist = (uv - center) / radius;
	return exp(-dot(dist, dist));
}

float noise_at(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	vec3 glow = vec3(0.0);
	float open_sky = smoothstep(0.255, 0.32, uv.x) * (1.0 - smoothstep(0.19, 0.265, uv.y));
	vec2 tile = uv * vec2(84.0, 47.25);
	vec2 id = floor(tile);
	float seed = noise_at(id);
	vec2 dot_pos = 0.17 + vec2(noise_at(id + 19.0), noise_at(id + 72.0)) * 0.66;
	float r = length(fract(tile) - dot_pos);
	float star = (1.0 - smoothstep(0.017, 0.090, r)) * step(0.83, seed);
	glow += vec3(0.66, 0.77, 0.89) * star * open_sky * night_sight;
	// Someone passes a shaded window in the far observatory.
	float window = halo(uv, vec2(0.353, 0.383), vec2(0.0025, 0.0040));
	float passing = smoothstep(0.68, 0.99, sin(TIME * 0.37 - 1.45));
	glow += vec3(0.44, 0.24, 0.085) * window * passing;
	// Warm light spills from the neighbouring window across the stone reveal.
	float neighbour = halo(uv, vec2(0.364, 0.382), vec2(0.0038, 0.0065));
	float stone = halo(uv, vec2(0.365, 0.383), vec2(0.011, 0.014));
	glow += vec3(0.94, 0.61, 0.22) * (neighbour + 0.20 * stone) * window_answer;
	float opacity = max(glow.r, max(glow.g, glow.b));
	ALBEDO = glow / max(opacity, 0.0001);
	ALPHA = min(opacity, 1.0);
}
