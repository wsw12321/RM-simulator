shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

// Line widths stay approximately one pixel at a distance instead of shimmering.
uniform vec4 mat_a : source_color = vec4(0.12, 0.17, 0.18, 1.0);
uniform vec4 mat_b : source_color = vec4(0.14, 0.19, 0.20, 1.0);
uniform vec4 seam : source_color = vec4(0.085, 0.12, 0.13, 1.0);
varying vec3 world_position;
void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world_position.xz;
	vec2 tile = floor(p);
	float parity = mod(tile.x + tile.y, 2.0);
	float noise = fract(sin(dot(tile, vec2(12.9898,78.233))) * 43758.5453);
	vec3 coat = mix(mat_a.rgb, mat_b.rgb, parity * 0.76 + noise * 0.18);
	vec2 edge = 0.5 - abs(fract(p) - 0.5);
	vec2 aa = max(fwidth(p), vec2(0.0001));
	vec2 inside = smoothstep(vec2(0.008) - aa * 0.5, vec2(0.008) + aa * 0.5, edge);
	ALBEDO = mix(seam.rgb, coat, min(inside.x, inside.y));
	ROUGHNESS = 0.84;
	METALLIC = 0.05;
}
