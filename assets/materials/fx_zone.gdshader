// Zona persistente no chão (PlaneMesh 2x2 escalado pelo raio): borda brilhante, preenchimento translúcido,
// ondas internas e tracejado giratório. Mistura alfa (legível em terreno claro).
// instance tint: rgb = cor, a = opacidade geral. params: x = preenchimento, y = largura da borda (0..1), z = 1 => mancha de queimado.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

instance uniform vec4 tint = vec4(1.0, 1.0, 1.0, 1.0);
instance uniform vec4 params = vec4(0.16, 0.06, 0.0, 0.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) discard;
	if (params.z > 0.5) {
		// marca de queimado: mancha escura macia
		ALBEDO = tint.rgb;
		ALPHA = clamp(params.x * smoothstep(1.0, 0.25, r) * tint.a, 0.0, 1.0);
	} else {
	float bw = max(params.y, 0.01);
	float edge = smoothstep(1.0 - bw * 2.0, 1.0 - bw, r) * (1.0 - smoothstep(1.0 - bw * 0.3, 1.0, r));
	float ang = atan(p.y, p.x);
	float dash = 0.55 + 0.45 * step(0.0, sin(ang * 16.0 + TIME * 0.8));
	float wave = pow(0.5 + 0.5 * sin(r * 18.0 - TIME * 2.2), 6.0) * 0.5;
	float fill = params.x * (0.55 + 0.45 * r) + wave * params.x * 1.6 * smoothstep(0.0, 0.2, r);
	float a = max(edge * dash, 0.0) * 0.95 + fill * (1.0 - edge * 0.5);
	vec3 col = mix(tint.rgb, vec3(1.0), edge * 0.35);
	ALBEDO = col;
	ALPHA = clamp(a * tint.a, 0.0, 1.0);
	}
}
