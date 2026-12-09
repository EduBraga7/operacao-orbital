// Anel/onda plana no chão (PlaneMesh 2x2 escalado pelo raio). Aditivo: ondas de choque, marcadores, telegrafia.
// instance tint: rgb = cor, a = opacidade. params: x = raio interno (0..1), y = preenchimento, z = estilo (0 liso, 1 tracejado, 2 mira), w = velocidade de giro.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

instance uniform vec4 tint = vec4(1.0, 1.0, 1.0, 1.0);
instance uniform vec4 params = vec4(0.85, 0.0, 0.0, 0.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) discard;
	float inner = clamp(params.x, 0.0, 0.99);
	float w = max(1.0 - inner, 0.02);
	float edge = smoothstep(inner - 0.02, inner + w * 0.45, r) * (1.0 - smoothstep(1.0 - w * 0.25, 1.0, r));
	float shape = edge * (0.55 + 0.45 * smoothstep(inner, 1.0, r));
	float ang = atan(p.y, p.x) + TIME * params.w;
	if (params.z > 0.5 && params.z < 1.5) {
		shape *= 0.35 + 0.65 * step(0.0, sin(ang * 12.0));
	} else if (params.z >= 1.5) {
		float tk = step(0.9, abs(cos(ang * 2.0)));
		float zone = smoothstep(inner * 0.4, inner * 0.7, r) * (1.0 - smoothstep(inner * 0.92, inner, r));
		shape = max(shape, tk * zone * 0.9);
	}
	float fill = params.y * (1.0 - r * 0.6);
	float a = max(shape, fill);
	ALBEDO = tint.rgb * 1.3;
	ALPHA = clamp(a * tint.a, 0.0, 1.0);
}
