shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

// Broad aggregate bypass strips on a darker wet-steel deck. Copper/verdigris
// stay desaturated; the brighter existing arrows and objective rings still win.
uniform vec2 half_extent = vec2(11.0, 7.0);
uniform vec4 deep_steel : source_color = vec4(0.094, 0.142, 0.163, 1.0);
uniform vec4 steel : source_color = vec4(0.146, 0.222, 0.235, 1.0);
uniform vec4 copper_lane : source_color = vec4(0.264, 0.231, 0.155, 1.0);
uniform vec4 teal_lane : source_color = vec4(0.127, 0.258, 0.249, 1.0);
uniform vec4 rail_inlay : source_color = vec4(0.242, 0.307, 0.286, 1.0);

varying vec3 arena_pos;
void vertex() {
	arena_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float rail(float mark, float half_width, float aa) {
	return 1.0 - smoothstep(half_width - aa, half_width + aa, mark);
}

void fragment() {
	vec2 p = arena_pos.xz;
	vec2 d = max(fwidth(p) * 0.5, vec2(0.001));
	vec2 inset = half_extent - abs(p);
	float bypass_center = half_extent.y - 1.20; // tide_lock_paint.gd
	float left_line = abs(p.y) - (bypass_center - 0.71);
	float right_line = (bypass_center + 0.72) - abs(p.y);
	float corridor = smoothstep(-d.y, d.y, min(left_line, right_line));
	float bank = smoothstep(0.31, 0.54, min(inset.x, inset.y));
	float top = smoothstep(0.0, 0.04, arena_pos.y + 0.04);
	vec2 panels = p / vec2(2.75, 1.75) + vec2(0.06, 0.05);
	panels.x += 0.5 * mod(floor(panels.y), 2.0);
	vec2 seams = abs(fract(panels) - 0.5);
	vec2 width = d / vec2(2.75, 1.75);
	vec2 breaks = smoothstep(vec2(0.488) - width, vec2(0.488) + width, seams);
	float topside = fract(dot(floor(panels), vec2(0.291, 0.467)));
	vec3 bank_tone = (p.y < 0.0 ? copper_lane.rgb : teal_lane.rgb);
	vec3 deck = mix(deep_steel.rgb, mix(steel.rgb, bank_tone, corridor * 0.92), bank);
	deck *= 0.94 + topside * 0.13 - max(breaks.x, breaks.y) * (0.18 - corridor * 0.09);
	// Twin printed edges communicate the walkable bypass as a band, not a
	// laser-glow boundary. Alpha blending and shadow tricks are unnecessary.
	float trace = rail(abs(left_line), 0.051, d.y) * bank * smoothstep(0.56, 0.72, inset.x);
	deck = mix(deck, rail_inlay.rgb, trace * 0.62);
	ALBEDO = mix(deep_steel.rgb * 0.73, deck, top);
	ROUGHNESS = 0.82 + (1.0 - corridor) * 0.09;
	METALLIC = 0.06;
}
