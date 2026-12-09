// Feixe/traçante: malha de fita cruzada ao longo de -Z (v: 0 = início, 1 = ponta). Aditivo.
// instance tint: rgb = cor, a = opacidade. params: x = pulsação, y = gradiente da cauda (>0 = traçante), z = brilho do núcleo.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

instance uniform vec4 tint = vec4(1.0, 1.0, 1.0, 1.0);
instance uniform vec4 params = vec4(0.0, 0.0, 1.0, 0.0);

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float prof = exp(-x * x * 4.5);
	float core = exp(-x * x * 26.0);
	float v = UV.y;
	float ends = smoothstep(0.0, 0.04, v) * (1.0 - smoothstep(0.96, 1.0, v));
	float tail = mix(1.0, pow(clamp(v, 0.0, 1.0), 1.6), clamp(params.y, 0.0, 1.0));
	float pulse = 1.0 + params.x * sin(TIME * 55.0 - v * 22.0);
	float a = (prof * 0.75 + core * 0.6) * ends * tail * pulse;
	vec3 col = mix(tint.rgb, vec3(1.0), core * params.z * 0.7);
	ALBEDO = col * 1.4;
	ALPHA = clamp(a * tint.a, 0.0, 1.0);
}
