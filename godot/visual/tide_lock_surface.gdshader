shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

// Wet-looking but matte composite deck. Stripes follow the wide bypasses,
// remaining legible in the mobile Compatibility renderer without reflections.
varying vec3 world_position;
void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world_position.xz;
	vec2 panel = p / vec2(2.75, 1.75);
	panel.x += 0.5 * mod(floor(panel.y), 2.0);
	vec2 tile = floor(panel);
	float variation = fract(sin(dot(tile, vec2(49.11, 13.37))) * 43758.545);
	vec2 seam_distance = 0.5 - abs(fract(panel) - 0.5);
	vec2 width = max(fwidth(panel), vec2(0.001));
	vec2 body = smoothstep(vec2(0.009) - width * 0.5, vec2(0.009) + width * 0.5, seam_distance);
	vec3 steel = mix(vec3(0.14, 0.225, 0.25), vec3(0.19, 0.28, 0.30), variation * 0.6);
	float lane = smoothstep(4.87, 4.99, abs(p.y));
	vec3 coating = p.y > 0.0 ? vec3(0.108, 0.267, 0.275) : vec3(0.26, 0.247, 0.18);
	steel = mix(steel, coating, lane * 0.47);
	ALBEDO = mix(vec3(0.06, 0.10, 0.12), steel, min(body.x, body.y));
	ROUGHNESS = 0.69;
	METALLIC = 0.09;
}
