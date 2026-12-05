shader_type canvas_item;

float hash(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

// A few grains of dust drift through the desk lamp's cone. Using pixels for
// distances keeps the grains round within the fixed illustrated composition.
float motes(vec2 pixel, float time) {
	vec2 current = pixel + vec2(-0.95 * time, 2.8 * time);
	current.x += 2.5 * sin(current.y * 0.030 + time * 0.27);
	vec2 cell = floor(current / 18.0);
	vec2 offset = vec2(hash(cell + 1.0), hash(cell + 2.0)) * 0.72 + 0.14;
	float distance_to_grain = length((fract(current / 18.0) - offset) * 18.0);
	float flash = 0.5 + 0.5 * sin(time * 0.8 + hash(cell) * 24.0);
	return (1.0 - smoothstep(0.25, 1.45, distance_to_grain)) * flash * step(0.47, hash(cell));
}

void fragment() {
	vec2 lamp = (UV - vec2(0.052, 0.31)) / vec2(0.14, 0.28);
	float glow = 0.053 * exp(-2.2 * dot(lamp, lamp)) * (0.65 + 0.35 * sin(TIME * 0.71));
	vec2 glass = (UV - vec2(0.40, 0.11)) / vec2(0.12, 0.16);
	float night = 0.031 * exp(-2.0 * dot(glass, glass)) * (0.65 + 0.35 * sin(TIME * 0.32));
	float top = 0.78 * (1.0 - smoothstep(0.055, 0.145, UV.y));

	vec2 pixel = UV * vec2(1280.0, 720.0);
	vec2 shade = pixel - vec2(1227.0, 215.0);
	float along = dot(shade, vec2(-0.276, 0.961));
	float across = dot(shade, vec2(0.961, 0.276));
	float width = 28.0 + max(along, 0.0) * 0.46;
	float cone = smoothstep(0.0, 8.0, along) * (1.0 - smoothstep(88.0, 161.0, along))
		* (1.0 - smoothstep(0.45, 1.0, abs(across) / width));
	float dust = cone * (0.043 + 0.78 * motes(pixel, TIME));
	float alpha = glow + night + top + dust;
	vec3 rgb = vec3(0.98, 0.68, 0.34) * glow + vec3(0.53, 0.72, 0.87) * night
		+ vec3(0.025, 0.045, 0.06) * top + vec3(1.0, 0.74, 0.42) * dust;
	COLOR = vec4(rgb / max(alpha, 0.0001), alpha * COLOR.a);
}
