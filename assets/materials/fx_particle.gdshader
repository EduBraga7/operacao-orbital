// Partículas aditivas (MultiMesh): billboard redondo ou "estria" alinhada à velocidade.
// Transform da instância: origem = posição, escala X = tamanho. INSTANCE_CUSTOM: xyz = direção (mundo), w = alongamento.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

varying vec4 v_col;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 rt = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 ax = rt;
	vec3 ay = up;
	float st = INSTANCE_CUSTOM.w;
	if (st > 1.001) {
		vec3 dir = INSTANCE_CUSTOM.xyz;
		vec2 d2 = vec2(dot(dir, rt), dot(dir, up));
		float l = length(d2);
		if (l > 0.0001) {
			d2 /= l;
			ax = rt * d2.x + up * d2.y;
			ay = -rt * d2.y + up * d2.x;
		}
		ax *= st;
	}
	vec3 wp = center + (ax * VERTEX.x + ay * VERTEX.y) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
	v_col = COLOR;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = clamp(length(p), 0.0, 1.0);
	float soft = 1.0 - d;
	float a = soft * soft;
	float hot = soft * soft * soft * soft;
	ALBEDO = mix(v_col.rgb, vec3(1.0), hot * 0.55) * 1.25;
	ALPHA = clamp(v_col.a * a * 1.35, 0.0, 1.0);
}
