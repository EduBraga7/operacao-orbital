// Brilho aditivo individual (billboard): clarão, orbe de plasma, bolha de escudo.
// instance tint: rgb = cor (pode passar de 1), a = opacidade. params: x = dureza, y = anel (0 = cheio, 1 = bolha oca).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

instance uniform vec4 tint = vec4(1.0, 1.0, 1.0, 1.0);
instance uniform vec4 params = vec4(1.0, 0.0, 0.0, 0.0);

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 wp = center + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = clamp(length(p), 0.0, 1.0);
	float soft = 1.0 - d;
	float filled = pow(soft, 1.0 + params.x * 1.5);
	float rim = smoothstep(0.55, 0.92, d) * (1.0 - smoothstep(0.92, 1.0, d));
	float a = mix(filled, rim * 0.9 + filled * 0.12, params.y);
	float hot = pow(soft, 4.0) * (1.0 - params.y);
	ALBEDO = mix(tint.rgb, vec3(1.0), hot * 0.6) * 1.3;
	ALPHA = clamp(a * tint.a, 0.0, 1.0);
}
