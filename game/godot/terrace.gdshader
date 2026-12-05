shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D painting : source_color, filter_linear, repeat_disable;
uniform float night_sight : hint_range(0.0, 1.0) = 0.0;

float halo(vec2 uv, vec2 center, vec2 radius) {
	vec2 d = (uv - center) / radius;
	return exp(-dot(d, d));
}

uniform bool project_painting = false;
uniform mat4 projector;
varying vec4 reference_clip;
varying vec3 world_point;
uniform vec3 walker_feet;
uniform bool is_doorway = false;
uniform bool is_tripod = false;
uniform bool at_eyepiece = false;
uniform vec3 leg_depths;
uniform vec3 door_hinge;
uniform vec3 door_tip;
uniform vec3 inner_jamb;
uniform vec3 outer_jamb;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	reference_clip = projector * MODEL_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec2 uv = UV;
	if (project_painting) {
		uv = vec2(0.5) + reference_clip.xy / reference_clip.w * vec2(0.4825, -0.4825);
	}
	vec4 art = texture(painting, uv);
	float bulbs = max(halo(uv, vec2(0.527, 0.655), vec2(0.050, 0.083)),
		halo(uv, vec2(0.307, 0.579), vec2(0.040, 0.066)));
	float spill = halo(uv, vec2(0.53, 0.74), vec2(0.20, 0.21));
	float amber = smoothstep(0.015, 0.26, art.r - art.b);
	float dimmer = clamp(bulbs * 1.65 + spill * 0.46, 0.0, 1.0) * amber;
	vec3 dark_stone = vec3(0.038, 0.052, 0.077) + art.rgb * vec3(0.13, 0.20, 0.29);
	ALBEDO = mix(art.rgb, dark_stone, dimmer * night_sight);
	ALPHA = art.a;
	if (CAMERA_VISIBLE_LAYERS == 2u) {
		vec3 base = world_point;
		float depth_delta = 0.0;
		if (is_doorway) {
			vec2 pixel = (uv - 0.5) * vec2(1280.0, 720.0) / 0.965 + vec2(640.0, 360.0);
			// The shelves in the opening stay behind the walker; only door and stone overlap her.
			float hinge_x = mix(52.0, 46.0, clamp(pixel.y / 656.0, 0.0, 1.0));
			if (pixel.x < hinge_x) { discard; }
			if (pixel.x < 216.0) {
				base = mix(door_hinge, door_tip, clamp((pixel.x - 58.0) / 152.0, 0.0, 1.0));
			} else {
				base = mix(inner_jamb, outer_jamb, clamp((pixel.x - 216.0) / 59.0, 0.0, 1.0));
			}
		} else if (is_tripod) {
			// The back and two spread front legs meet the floor at three distinct depths.
			vec2 print_pos = uv * vec2(1672.0, 941.0);
			float leg = clamp((print_pos.y - 535.0) / 312.0, 0.0, 1.0);
			float offset = print_pos.x - 1280.0;
			float spread = max(15.0, leg * 65.0);
			depth_delta = leg * (offset < -spread ? leg_depths.x :
				(offset > spread ? leg_depths.z : leg_depths.y));
		}
		vec3 horizontal = normalize(vec3(INV_VIEW_MATRIX[2].x, 0.0, INV_VIEW_MATRIX[2].z));
		// At contact the observer leans beyond her feet. The raised eyecup
		// (the last part of the tube painting) passes in front of her cheek.
		bool touching_face = at_eyepiece && UV.x > 0.86;
		if (!touching_face && dot(base - walker_feet, horizontal) + depth_delta <= 0.0) { discard; }
	}
}
