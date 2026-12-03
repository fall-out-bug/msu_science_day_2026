shader_type canvas_item;

void fragment() {
	// This part of the room illustration contains the balcony and distant dome.
	vec2 crop = vec2(0.274, 0.0) + UV * vec2(0.212, 0.276);
	float edge = smoothstep(0.0, 0.18, UV.x) * (1.0 - smoothstep(0.78, 1.0, UV.x));
	edge *= smoothstep(0.0, 0.13, UV.y) * (1.0 - smoothstep(0.63, 1.0, UV.y));
	vec3 night = texture(TEXTURE, crop).rgb * vec3(0.72, 0.85, 0.96);
	COLOR = vec4(night, edge * 0.76);
}
