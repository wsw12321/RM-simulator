shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

// Dry sealed aggregate and restrained matte court surfacing. All detail is
// static and painted: the floor mesh, walls and scoring Areas are unchanged.
uniform vec2 half_extent = vec2(11.0, 7.0);
uniform vec4 asphalt : source_color = vec4(0.085, 0.113, 0.118, 1.0);
uniform vec4 field : source_color = vec4(0.157, 0.186, 0.179, 1.0);
uniform vec4 runout : source_color = vec4(0.116, 0.139, 0.128, 1.0);
uniform vec4 inset_ink : source_color = vec4(0.252, 0.274, 0.231, 1.0);

varying vec3 arena_pos;
void vertex() {
	arena_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Line width is in world units. Derivatives soften its coverage, not its
// geometry, when the detailed material is shown at a shallow angle or zoomed out.
float dash(float distance_to_mark, float half_width, float aa) {
	return 1.0 - smoothstep(half_width - aa, half_width + aa, distance_to_mark);
}

void fragment() {
	vec2 p = arena_pos.xz;
	vec2 d = max(fwidth(p) * 0.5, vec2(0.001));
	vec2 inset = half_extent - abs(p);
	float boundary = min(inset.x, inset.y);
	float boundary_aa = max(d.x, d.y);
	float top = smoothstep(0.0, 0.04, arena_pos.y + 0.04);
	// Broad sealed center run, quieter shoulders; give the slabs one quiet
	// grain direction rather than the original checkerboard at every meter.
	float central = 1.0 - smoothstep(2.57, 2.91, abs(p.y));
	float shoulder = smoothstep(0.49, 0.61, boundary);
	vec3 coat = mix(asphalt.rgb, mix(runout.rgb, field.rgb, central), shoulder);
	vec2 slabs = p / vec2(3.18, 2.36) + vec2(0.24, 0.07);
	vec2 row = floor(slabs);
	slabs.x += 0.5 * mod(row.y, 2.0);
	vec2 seams = abs(fract(slabs) - 0.5);
	vec2 width = d / vec2(3.18, 2.36);
	vec2 breaks = smoothstep(vec2(0.488) - width, vec2(0.488) + width, seams);
	float grain = fract(dot(floor(slabs), vec2(0.291, 0.467)));
	coat *= 0.97 + grain * 0.06 - max(breaks.x, breaks.y) * 0.13;
	// Inlaid expansion rails use interrupted, darkened strips. They don't
	// compete with the existing brighter start bays and score circles.
	float interruption = smoothstep(0.09 - d.x, 0.09 + d.x, abs(fract(p.x * 0.32 + 0.5) - 0.5));
	float shoulder_line = dash(abs(abs(p.y) - 3.03), 0.036, d.y) * interruption;
	float edge_line = dash(abs(boundary - 0.42), 0.040, boundary_aa);
	coat = mix(coat, inset_ink.rgb, max(shoulder_line * 0.56, edge_line * 0.74));
	ALBEDO = mix(asphalt.rgb * 0.78, coat, top);
	ROUGHNESS = 0.90;
	METALLIC = 0.03;
}
