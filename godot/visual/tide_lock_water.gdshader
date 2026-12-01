shader_type spatial;
render_mode unshaded, cull_disabled;

varying vec3 world_position;
void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world_position.xz;
	float swells = sin(p.y * 1.80 + sin(p.x * 0.79) * 0.65);
	float ripple = 0.18 * sin(p.y * 4.55 - p.x * 0.88);
	float fleck = smoothstep(0.93, 1.09, swells + ripple);
	float bank = smoothstep(0.0, 3.4, max(abs(p.x) - 11.05, abs(p.y) - 7.05));
	float fog = smoothstep(18.0, 25.0, length(p));
	vec3 basin = mix(vec3(0.052, 0.112, 0.144), vec3(0.018, 0.053, 0.084), bank);
	ALBEDO = mix(basin + vec3(0.027, 0.065, 0.073) * fleck * (1.0 - fog), vec3(0.058, 0.084, 0.105), fog);
}
