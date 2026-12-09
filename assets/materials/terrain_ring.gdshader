shader_type spatial;
// Anel de área no chão (pontos de captura, locais de expansão). OWNER: world-nav.
// Quad plano; o anel fica em radius_frac da meia-largura. Arco de progresso no sentido horário a partir do topo.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 base_color : source_color = vec4(0.8, 0.82, 0.86, 1.0);
uniform vec4 prog_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float radius_frac = 0.94;
uniform float ring_width = 0.03;
uniform float fill_alpha = 0.07;
uniform float ring_alpha = 0.55;
uniform float contested : hint_range(0.0, 1.0) = 0.0;
uniform float pulse_speed = 0.0;
uniform float dash = 0.0;

varying vec2 uv_c;

void vertex() {
	uv_c = UV * 2.0 - 1.0;
}

void fragment() {
	float r = length(uv_c);
	float ang = fract(atan(uv_c.x, -uv_c.y) / TAU);
	float d = abs(r - radius_frac);
	float ring = 1.0 - smoothstep(ring_width * 0.4, ring_width, d);
	float fill = (1.0 - smoothstep(radius_frac - 0.02, radius_frac, r)) * fill_alpha;
	// borda interna suave do disco (ajuda a ler a área)
	float inner_glow = smoothstep(radius_frac - 0.14, radius_frac, r) * (1.0 - smoothstep(radius_frac - 0.02, radius_frac, r)) * fill_alpha * 1.6;
	vec3 col = base_color.rgb;
	float a = ring * ring_alpha + fill + inner_glow;
	if (dash > 0.5) {
		float seg = step(0.5, fract(ang * 48.0));
		a = ring * ring_alpha * mix(0.25, 1.0, seg) + fill + inner_glow;
	}
	// arco de progresso: mais grosso e brilhante
	float parc = (1.0 - smoothstep(ring_width * 0.9, ring_width * 2.2, d)) * step(ang, progress) * step(0.0001, progress);
	col = mix(col, prog_color.rgb, parc);
	a = max(a, parc * 0.95);
	// disputa: pulso vermelho-laranja
	float pulse = 0.5 + 0.5 * sin(TIME * 8.0);
	col = mix(col, vec3(1.0, 0.35, 0.2), contested * pulse * 0.7 * max(ring, parc));
	if (pulse_speed > 0.0) {
		a *= 0.7 + 0.3 * sin(TIME * pulse_speed);
	}
	ALBEDO = col * 1.2;
	ALPHA = clamp(a, 0.0, 1.0);
}
