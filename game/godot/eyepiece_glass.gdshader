shader_type canvas_item;

uniform sampler2D capture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float defocus : hint_range(0.0, 1.0) = 0.7;

void fragment() {
	vec2 point = UV * 2.0 - 1.0;
	float radius = length(point);
	vec3 galaxy = textureLod(capture, SCREEN_UV, defocus * 6.4).rgb;
	float vignette = 1.0 - 0.36 * smoothstep(0.6, 1.0, radius);
	vec3 lens = galaxy * vignette;
	vec3 housing = vec3(0.035, 0.061, 0.080);
	COLOR = vec4(mix(lens, housing, smoothstep(0.981, 0.987, radius)), 1.0);
}
