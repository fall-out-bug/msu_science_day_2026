shader_type canvas_item;

// The room illustration already includes Nika. Move her shoulders very slightly
// within the painted silhouette, so that fixed furnishings stay still.
varying float opacity;

void vertex() {
	opacity = COLOR.a;
}

void fragment() {
	vec2 uv = UV;
	vec2 shoulder = (uv - vec2(0.658, 0.32)) / vec2(0.117, 0.228);
	float breath = exp(-3.0 * dot(shoulder, shoulder)) * sin(TIME * 1.24);
	uv.y += 0.0026 * breath;
	vec3 art = texture(TEXTURE, uv).rgb;
	vec2 lamp = (uv - vec2(0.052, 0.31)) / vec2(0.14, 0.28);
	float glow = exp(-2.2 * dot(lamp, lamp)) * (0.5 + 0.5 * sin(TIME * 0.71));
	vec2 glass = (uv - vec2(0.40, 0.11)) / vec2(0.12, 0.16);
	float night = exp(-2.0 * dot(glass, glass)) * sin(TIME * 0.32);
	vec2 sill = (uv - vec2(0.368, 0.62)) / vec2(0.105, 0.23);
	float threshold = exp(-2.0 * dot(sill, sill));
	art *= 1.0 + vec3(0.11, 0.055, 0.014) * glow + night * 0.045;
	art += vec3(0.015, 0.039, 0.07) * threshold;
	float top = 1.0 - smoothstep(0.055, 0.145, uv.y);
	art = mix(art, vec3(0.025, 0.045, 0.06), 0.78 * top);
	COLOR = vec4(art, opacity);
}
