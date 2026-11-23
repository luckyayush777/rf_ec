shader_type spatial;
// A soft ring that always faces the camera, round a control too small for its glow to read on its
// own (gpu_paint.gd puts one round the spray gun's finish knob). Drawn over everything, so a body
// part in front of the knob cannot hide where to click; `strength` 0 is invisible.
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;

uniform vec4 glow_color : source_color = vec4(1.0, 0.8, 0.36, 1.0);
uniform float strength = 0.0;

void vertex() {
	// Billboarded about the node's origin, keeping its scale.
	float scale = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * scale, INV_VIEW_MATRIX[1] * scale, INV_VIEW_MATRIX[2] * scale, MODEL_MATRIX[3]);
}

void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float ring = smoothstep(0.5, 0.72, r) * (1.0 - smoothstep(0.78, 1.0, r));
	float breath = 0.75 + 0.25 * sin(TIME * 4.0);
	ALBEDO = glow_color.rgb * ring * strength * breath;
}
