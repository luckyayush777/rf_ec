shader_type spatial;
// The fan shroud's own plastic with fresh spray paint over it (gpu_paint.gd). The mask holds coat
// thickness on the same six-face box projection as the dust overlay (gpu_cleaning.gd): a light
// pass lands as speckled droplets over the old colour, a full coat as smooth enamel in its finish
// (gloss or matte). A full coat sprayed over becomes the base colour and roughness.
// With no paint it matches the imported "Fan plastic" material (cull disabled, plain colour).
render_mode cull_disabled;

uniform vec4 base_color : source_color = vec4(0.94, 0.87, 0.74, 1.0);
uniform float base_roughness = 0.47;
uniform float base_metallic = 0.02;
uniform vec4 paint_color : source_color = vec4(0.78, 0.23, 0.18, 1.0);
// The coat's finish once it builds up: low for gloss, high for matte.
uniform float paint_roughness = 0.16;
uniform sampler2D paint_map : filter_linear, repeat_disable;
uniform sampler2D speckle : filter_linear_mipmap, repeat_enable;
uniform vec3 paint_min;
uniform vec3 paint_size;
// World units per mesh-local unit, so droplets keep one physical size on every part.
uniform float unit_scale = 0.25;

varying vec3 paint_position;
varying vec3 paint_normal;

void vertex() {
	paint_position = VERTEX;
	paint_normal = NORMAL;
}

void fragment() {
	vec3 p = clamp((paint_position - paint_min) / paint_size, vec3(0.0), vec3(1.0));
	// The mask face comes from the triangle's own flat normal, as gpu_paint.gd chose it when it
	// drew the triangle into the mask. The smoothed vertex normal only says which way is out: on
	// the shroud's rounded rim it leans toward another face, whose part of the mask is unpainted.
	vec3 facet = cross(dFdx(paint_position), dFdy(paint_position));
	if (dot(facet, paint_normal) < 0.0) facet = -facet;
	if (dot(facet, facet) <= 0.0) facet = paint_normal;
	vec3 n = abs(facet);
	float face;
	vec2 q;
	vec2 w;
	if (n.x > n.y && n.x > n.z) {
		face = facet.x < 0.0 ? 1.0 : 0.0;
		q = p.zy;
		w = paint_position.zy;
	} else if (n.y > n.z) {
		face = facet.y < 0.0 ? 3.0 : 2.0;
		q = p.xz;
		w = paint_position.xz;
	} else {
		face = facet.z < 0.0 ? 5.0 : 4.0;
		q = p.xy;
		w = paint_position.xy;
	}
	w *= unit_scale;
	vec2 tile = clamp(q * 62.0, vec2(0.0), vec2(62.0));
	vec2 texel = tile + vec2(1.0) + vec2(mod(face, 3.0), floor(face / 3.0)) * 64.0;
	float coat = texture(paint_map, texel / vec2(192.0, 128.0)).r;
	float grain = texture(speckle, w * 60.0).r;
	// Droplets land first as specks, then merge into a film as the coat builds.
	float specks = smoothstep(grain * 0.8, grain * 0.8 + 0.18, coat * 1.25);
	float cover = clamp(max(specks, smoothstep(0.7, 0.95, coat)), 0.0, 1.0);
	ALBEDO = mix(base_color.rgb, paint_color.rgb, cover);
	// Thin specks keep the base's sheen; the coat takes its own finish as it closes up.
	ROUGHNESS = mix(base_roughness, paint_roughness, cover * smoothstep(0.55, 1.0, coat));
	METALLIC = base_metallic;
}
