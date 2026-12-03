shader_type canvas_item;

// A transparent wash on the glass and the doorway above the fixed room painting.
void fragment() {
	vec2 lamp = (UV - vec2(0.052, 0.31)) / vec2(0.14, 0.28);
	float glow = 0.053 * exp(-2.2 * dot(lamp, lamp)) * (0.65 + 0.35 * sin(TIME * 0.71));
	vec2 glass = (UV - vec2(0.40, 0.11)) / vec2(0.12, 0.16);
	float night = 0.031 * exp(-2.0 * dot(glass, glass)) * (0.65 + 0.35 * sin(TIME * 0.32));
	float top = 0.78 * (1.0 - smoothstep(0.055, 0.145, UV.y));
	float alpha = glow + night + top;
	vec3 rgb = vec3(0.98, 0.68, 0.34) * glow + vec3(0.53, 0.72, 0.87) * night + vec3(0.025, 0.045, 0.06) * top;
	COLOR = vec4(rgb / max(alpha, 0.0001), alpha * COLOR.a);
}
