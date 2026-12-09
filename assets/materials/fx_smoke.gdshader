// Fumaça/poeira (MultiMesh, mistura alfa): disco macio com borda irregular. Semente = MODEL_MATRIX[1].x.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

varying vec4 v_col;
varying float v_seed;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 rt = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	float ang = MODEL_MATRIX[1].x * 6.2831;
	float cs = cos(ang);
	float sn = sin(ang);
	vec3 ax = rt * cs + up * sn;
	vec3 ay = -rt * sn + up * cs;
	vec3 wp = center + (ax * VERTEX.x + ay * VERTEX.y) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
	v_col = COLOR;
	v_seed = MODEL_MATRIX[1].x;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float ang = atan(p.y, p.x);
	float lump = 0.82 + 0.18 * sin(ang * 3.0 + v_seed * 20.0) * sin(ang * 5.0 - v_seed * 9.0 + 1.3);
	float a = smoothstep(lump, lump * 0.15, d);
	float shade = 1.0 - 0.28 * (p.y * 0.5 + 0.5);
	ALBEDO = v_col.rgb * shade;
	ALPHA = v_col.a * a;
}
