shader_type spatial;
// The paint leaving the spray gun's nozzle in the focus view: a soft, streaming cone in the
// loaded colour, thin and bright at the nozzle (+Y) and spreading thinner to the shroud (-Y).
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 paint_color : source_color = vec4(1.0);
uniform float strength = 1.0;
uniform sampler2D grain : repeat_enable, filter_linear;

varying float along;

void vertex() {
	// 0 at the nozzle, 1 where the paint lands.
	along = clamp(0.5 - VERTEX.y, 0.0, 1.0);
}

void fragment() {
	// Two layers of grain streaming away from the nozzle at different speeds read as moving mist.
	float flow = texture(grain, vec2(UV.x * 3.0, along * 1.6 - TIME * 3.1)).r;
	float flow2 = texture(grain, vec2(UV.x * 5.0 + 0.37, along * 2.7 - TIME * 4.6)).r;
	float grainy = clamp(flow * flow2 * 2.2, 0.0, 1.0);
	// Faces seen edge-on (the cone's silhouette) fade out, so it has no hard outline.
	float facing = abs(dot(normalize(NORMAL), VIEW));
	float body = smoothstep(0.05, 0.75, facing);
	float ends = smoothstep(0.0, 0.06, along) * (1.0 - smoothstep(0.82, 1.0, along));
	ALBEDO = paint_color.rgb * mix(0.95, 1.2, grainy);
	ALPHA = clamp(strength * body * ends * mix(0.2, 0.75, grainy) * mix(1.0, 0.45, along), 0.0, 1.0);
}
