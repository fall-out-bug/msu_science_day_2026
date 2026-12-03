shader_type canvas_item;

uniform vec2 gaze = vec2(0.0);
uniform float night_sight : hint_range(0.0, 1.0) = 0.0;

float halo(vec2 uv, vec2 center, vec2 radius) {
	vec2 dist = (uv - center) / radius;
	return exp(-dot(dist, dist));
}

float noise_at(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

varying float opacity;

void vertex() {
	opacity = COLOR.a;
}

void fragment() {
	// Distant sky moves less than the rail at our feet.
	float near_plane = smoothstep(0.22, 0.9, UV.y);
	vec2 uv = (UV - 0.5) * 0.965 + 0.5 + gaze * vec2(0.015, 0.009) * mix(0.44, 1.0, near_plane);
	vec3 art = texture(TEXTURE, uv).rgb;
	float lamp = halo(uv, vec2(0.527, 0.655), vec2(0.050, 0.083));
	float other = halo(uv, vec2(0.307, 0.579), vec2(0.040, 0.066));
	float spill = halo(uv, vec2(0.53, 0.74), vec2(0.20, 0.21));
	float light = max(lamp, other);
	float amber = smoothstep(0.015, 0.26, art.r - art.b);
	float dimmer = clamp(light * 1.65 + spill * 0.46, 0.0, 1.0) * amber;
	vec3 unlit_stone = vec3(0.038, 0.052, 0.077) + art * vec3(0.13, 0.20, 0.29);
	art = mix(art, unlit_stone, dimmer * night_sight);
	art += vec3(0.045, 0.025, 0.006) * light * (1.0 - night_sight);
	float open_sky = smoothstep(0.255, 0.32, uv.x) * (1.0 - smoothstep(0.19, 0.265, uv.y));
	vec2 tile = uv * vec2(84.0, 47.25);
	vec2 id = floor(tile);
	float seed = noise_at(id);
	vec2 dot_pos = 0.17 + vec2(noise_at(id + 19.0), noise_at(id + 72.0)) * 0.66;
	float r = length(fract(tile) - dot_pos);
	float star = (1.0 - smoothstep(0.017, 0.090, r)) * step(0.83, seed);
	art += vec3(0.66, 0.77, 0.89) * star * open_sky * night_sight;
	// Someone passes a shaded window in the far observatory.
	float window = halo(uv, vec2(0.353, 0.383), vec2(0.0025, 0.0040));
	float passing = smoothstep(0.68, 0.99, sin(TIME * 0.37 - 1.45));
	art += vec3(0.44, 0.24, 0.085) * window * passing;
	COLOR = vec4(art, opacity);
}
