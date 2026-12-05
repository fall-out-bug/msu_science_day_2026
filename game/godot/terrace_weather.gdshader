shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

uniform float weather_time = 0.0;

float noise_at(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

float soft_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 blend = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(noise_at(cell), noise_at(cell + vec2(1, 0)), blend.x),
		mix(noise_at(cell + vec2(0, 1)), noise_at(cell + vec2(1)), blend.x), blend.y);
}

// The near wooded ridge silhouettes the drifting bank in the valley beyond.
float valley_mist(vec2 uv) {
	float x = uv.x;
	float ridge = mix(0.387, 0.419, smoothstep(0.35, 0.47, x));
	ridge = mix(ridge, 0.492, smoothstep(0.47, 0.65, x));
	ridge = mix(ridge, 0.513, smoothstep(0.65, 0.79, x));
	ridge = mix(ridge, 0.475, smoothstep(0.81, 0.97, x));
	float behind_ridge = 1.0 - smoothstep(ridge - 0.009, ridge, uv.y);
	float valley = smoothstep(0.405, 0.473, x) * behind_ridge;
	float travel = x - weather_time * 0.012;
	float drift = soft_noise(vec2(travel * 15.0, 2.7));
	float height = 0.401 + 0.048 * smoothstep(0.47, 0.82, x) + (drift - 0.5) * 0.024;
	float band = (uv.y - height) / 0.022;
	float rolls = soft_noise(vec2(travel * 19.0, uv.y * 81.0));
	float wisps = soft_noise(vec2(travel * 47.0, uv.y * 127.0));
	return valley * exp(-band * band) * smoothstep(0.19, 0.79, 0.71 * rolls + 0.29 * wisps);
}

void fragment() {
	ALBEDO = vec3(0.39, 0.48, 0.59);
	ALPHA = valley_mist(UV) * 0.56;
}
