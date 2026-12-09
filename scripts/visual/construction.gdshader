shader_type spatial;
// Aparência de construção: holograma/andaime que "cresce" de baixo para cima, tingido pela cor do time,
// e vai se solidificando com o progresso. Parâmetros por instância => UM material compartilhado.
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

instance uniform float progress = 0.0;
instance uniform float y_min = 0.0;
instance uniform float y_max = 6.0;
instance uniform vec4 team_color : source_color = vec4(0.3, 0.8, 1.0, 1.0);
instance uniform vec4 base_color : source_color = vec4(0.6, 0.6, 0.6, 1.0);

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float h = clamp((v_world.y - y_min) / max(y_max - y_min, 0.01), 0.0, 1.0);
	float front = progress * 1.06;
	if (h > front) {
		discard;
	}
	float edge = smoothstep(front - 0.08, front, h) * step(progress, 0.995);
	float scan = 0.5 + 0.5 * sin(v_world.y * 9.0 - TIME * 3.5);
	vec3 g = abs(fract(v_world * 1.2) - 0.5);
	float grid = 1.0 - smoothstep(0.0, 0.06, min(g.x, min(g.y, g.z)));
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float solid = smoothstep(0.45, 0.98, progress);
	vec3 holo = team_color.rgb;
	ALBEDO = mix(holo * 0.25, base_color.rgb, solid);
	EMISSION = holo * (0.35 + 0.5 * scan + 0.9 * grid + 1.2 * fres) * (1.0 - solid) + holo * edge * 3.0;
	ALPHA = mix(clamp(0.22 + 0.25 * scan + 0.35 * grid + 0.4 * fres, 0.0, 0.85), 1.0, solid);
	ROUGHNESS = 0.5;
	METALLIC = 0.2 * solid;
}
