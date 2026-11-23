shader_type spatial;
// Marks a part that takes a click: gpu_paint.gd lays it over the spray gun's cup and knob as their
// material_overlay. A soft added glow, brighter toward the part's silhouette, that breathes
// gently; `strength` 0 is invisible, and a press flashes it above 1.
render_mode unshaded, blend_add, depth_draw_never, cull_back;

uniform vec4 glow_color : source_color = vec4(1.0, 0.8, 0.36, 1.0);
uniform float strength = 0.0;

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float breath = 0.82 + 0.18 * sin(TIME * 4.0);
	ALBEDO = glow_color.rgb * (0.08 + 0.8 * rim) * strength * breath;
}
