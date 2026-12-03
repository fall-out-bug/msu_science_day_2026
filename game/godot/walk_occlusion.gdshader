shader_type canvas_item;

// The room plate records the projected base of each painted near surface. On the
// terrace the survey camera renders a live silhouette of just the nearer fragments.
uniform sampler2D occlusion : filter_linear, repeat_disable;
uniform bool room_plate = true;
uniform float foot_y;
varying vec2 plate_uv;

void vertex() {
	plate_uv = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy / vec2(1280.0, 720.0);
}

void fragment() {
	vec4 surface = texture(occlusion, plate_uv);
	float coverage = surface.a;
	if (room_plate) {
		coverage *= smoothstep(-0.75, 0.75, surface.r * 800.0 - foot_y);
	}
	COLOR.a *= 1.0 - coverage;
}
