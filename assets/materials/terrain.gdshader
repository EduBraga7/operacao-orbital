shader_type spatial;
// Terreno por bioma (OWNER: world-nav). Chão plano com detalhe procedural (ruído fbm, manchas, rachaduras,
// crateras, lava, manchas bioluminescentes), vinheta escura fora da área jogável, linha de energia na borda
// e amostragem da névoa de guerra (uniforms obrigatórios: fog_texture, fog_enabled, map_min, map_size).
render_mode diffuse_burley, specular_schlick_ggx;

// --- Uniforms da névoa (definidos pelo FogOfWar) ---
// R: 0 = inexplorado, ~0.5 = explorado, 1 = visível
uniform sampler2D fog_texture : filter_linear, repeat_disable, hint_default_black;
uniform bool fog_enabled = false;
uniform vec2 map_min = vec2(-100.0, -100.0);
uniform vec2 map_size = vec2(200.0, 200.0);

// --- Bioma (definidos pelo MapBuilder) ---
// 0 desert, 1 ice, 2 volcanic, 3 jungle, 4 lunar
uniform int biome_id = 0;
uniform vec4 col_a : source_color = vec4(0.72, 0.5, 0.3, 1.0);
uniform vec4 col_b : source_color = vec4(0.6, 0.38, 0.24, 1.0);
uniform vec4 col_c : source_color = vec4(0.82, 0.66, 0.46, 1.0);
uniform vec4 col_d : source_color = vec4(0.35, 0.2, 0.14, 1.0);
uniform vec4 col_glow : source_color = vec4(1.0, 0.4, 0.1, 1.0);
uniform vec4 col_edge : source_color = vec4(0.3, 0.8, 1.0, 1.0);
uniform vec4 fog_tint : source_color = vec4(0.4, 0.25, 0.15, 1.0);
uniform float seed_offset = 0.0;
uniform float bump_strength = 1.0;
uniform float edge_fade = 16.0;

varying vec2 world_xz;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 m = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6));
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = m * p;
		a *= 0.5;
	}
	return v / 0.96875;
}

float fbm3(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 m = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6));
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = m * p;
		a *= 0.5;
	}
	return v / 0.875;
}

// Worley: x = distância ao ponto mais próximo, y = ao segundo, z = id aleatório da célula
vec3 voronoi(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	float id = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = hash22(n + g);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = hash12(n + g + 7.7);
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec3(sqrt(d1), sqrt(d2), id);
}

// Crateras: retorna x = forma (>0 aro, <0 bacia), y = máscara de interior
vec2 craters(vec2 q, float density) {
	vec2 cell = floor(q);
	float shape = 0.0;
	float inside = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 c = cell + vec2(float(i), float(j));
			float pres = hash12(c + 3.3);
			if (pres < density) {
				vec2 ctr = c + 0.2 + 0.6 * hash22(c);
				float r = 0.2 + 0.28 * hash12(c + 9.1);
				float d = length(q - ctr) / r;
				float bowl = -(1.0 - smoothstep(0.0, 1.0, d)) * 0.9;
				float rr = (d - 1.02) * 5.0;
				float rim = exp(-rr * rr) * 0.7;
				shape += bowl * step(d, 1.0) + rim;
				inside = max(inside, 1.0 - smoothstep(0.7, 1.0, d));
			}
		}
	}
	return vec2(shape, inside);
}

// Altura aproximada (para a perturbação de normal). Valores em ~metros * bump_strength
float hgt(vec2 p) {
	float h = 0.0;
	if (biome_id == 0) {
		float n2 = fbm3(p * 0.12 + 11.0);
		h = sin(dot(p, vec2(0.8, 0.6)) * 1.7 + n2 * 9.0) * 0.07 + (vnoise(p * 1.5) - 0.5) * 0.05;
	} else if (biome_id == 1) {
		h = (fbm3(p * 0.5) - 0.5) * 0.10;
		vec3 v = voronoi(p * 0.12);
		h -= (1.0 - smoothstep(0.0, 0.05, v.y - v.x)) * 0.06;
	} else if (biome_id == 2) {
		vec3 v = voronoi(p * 0.18);
		h = (fbm3(p * 0.7) - 0.5) * 0.18 - (1.0 - smoothstep(0.0, 0.10, v.y - v.x)) * 0.10;
	} else if (biome_id == 3) {
		h = (fbm3(p * 0.45) - 0.5) * 0.16 + (vnoise(p * 2.2) - 0.5) * 0.04;
	} else {
		vec2 c1 = craters(p * 0.045 + seed_offset, 0.45);
		vec2 c2 = craters(p * 0.11 + seed_offset * 1.7, 0.4);
		h = (c1.x * 1.0 + c2.x * 0.35) * 0.45 + (fbm3(p * 0.9) - 0.5) * 0.08;
	}
	return h;
}

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 wp = world_xz;
	vec2 p = wp + vec2(seed_offset * 13.7, seed_offset * 7.3);
	vec3 alb = col_a.rgb;
	vec3 emis = vec3(0.0);
	float rough = 0.9;
	float spec = 0.25;

	if (biome_id == 0) {
		// DESERTO: areia vermelha com ondulações, manchas ferrugem e placas rachadas
		float n1 = fbm(p * 0.035);
		float n2 = fbm(p * 0.12 + 11.0);
		float n3 = vnoise(p * 1.6);
		vec3 c = mix(col_a.rgb, col_b.rgb, smoothstep(0.38, 0.62, n1));
		c = mix(c, col_c.rgb, smoothstep(0.55, 0.78, n2) * 0.4);
		float rip = sin(dot(p, vec2(0.8, 0.6)) * 1.7 + n2 * 9.0);
		c *= 1.0 + rip * 0.05 * smoothstep(0.25, 0.7, n1);
		vec3 v = voronoi(p * 0.22);
		float crack = 1.0 - smoothstep(0.0, 0.07, v.y - v.x);
		float cmask = smoothstep(0.6, 0.76, fbm(p * 0.05 + 31.0));
		c = mix(c, col_d.rgb, crack * cmask * 0.75);
		c *= 0.93 + n3 * 0.14;
		alb = c;
		rough = 0.93;
		spec = 0.12;
	} else if (biome_id == 1) {
		// GELO: neve com placas de gelo azul brilhante e rachaduras claras
		float icem = smoothstep(0.5, 0.64, fbm(p * 0.045 + 3.0));
		float n1 = fbm(p * 0.03);
		vec3 c = mix(col_a.rgb, col_c.rgb, smoothstep(0.4, 0.7, n1) * 0.5);
		c = mix(c, col_b.rgb, icem);
		vec3 v = voronoi(p * 0.12);
		float cr = 1.0 - smoothstep(0.0, 0.05, v.y - v.x);
		c = mix(c, col_d.rgb, cr * (0.14 + 0.3 * icem));
		c *= 0.94 + 0.12 * fbm3(p * 0.6);
		float sp = step(0.9965, hash12(floor(p * 7.0)));
		emis += col_d.rgb * sp * 0.35;
		alb = c;
		rough = mix(0.8, 0.38, icem);
		spec = mix(0.15, 0.45, icem);
	} else if (biome_id == 2) {
		// VULCÂNICO: basalto escuro com rachaduras de lava incandescente
		vec2 pw = p + 7.0 * vec2(fbm3(p * 0.03), fbm3(p * 0.03 + 5.0));
		float n1 = fbm(p * 0.05);
		vec3 c = mix(col_a.rgb, col_b.rgb, smoothstep(0.3, 0.7, n1));
		c = mix(c, col_c.rgb, smoothstep(0.62, 0.8, fbm(p * 0.09 + 17.0)) * 0.5);
		c *= 0.88 + 0.24 * vnoise(p * 1.4);
		vec3 v = voronoi(pw * 0.065);
		float edge = v.y - v.x;
		float lmask = smoothstep(0.52, 0.7, fbm(p * 0.03 + 9.0));
		float core = (1.0 - smoothstep(0.0, 0.03, edge)) * lmask;
		float halo = (1.0 - smoothstep(0.0, 0.2, edge)) * lmask;
		// rachaduras escuras (sem lava) por toda a rocha
		float dark_cr = 1.0 - smoothstep(0.0, 0.05, edge);
		c *= 1.0 - 0.35 * dark_cr * (1.0 - lmask);
		float flick = 0.8 + 0.25 * sin(TIME * 0.9 + v.z * 25.0 + wp.x * 0.05);
		c = mix(c, col_glow.rgb * 0.2, halo * 0.3);
		emis += col_glow.rgb * (core * 1.6 + halo * 0.2) * flick;
		alb = c;
		rough = mix(0.85, 0.5, core);
		spec = 0.3;
	} else if (biome_id == 3) {
		// SELVA ALIENÍGENA: musgo azul-esverdeado, manchas roxas e pontos bioluminescentes
		float n1 = fbm(p * 0.04);
		float n2 = fbm(p * 0.1 + 21.0);
		vec3 c = mix(col_a.rgb, col_b.rgb, smoothstep(0.35, 0.65, n1));
		c = mix(c, col_c.rgb, smoothstep(0.58, 0.75, n2) * 0.7);
		vec3 v = voronoi(p * 0.2);
		float vein = 1.0 - smoothstep(0.0, 0.06, v.y - v.x);
		c = mix(c, col_d.rgb * 0.5, vein * 0.1);
		c *= 0.92 + 0.16 * vnoise(p * 1.3);
		// pontos luminosos
		vec2 q = p * 0.33;
		vec2 cell = floor(q);
		vec2 f = fract(q);
		float h0 = hash12(cell + 4.0);
		vec2 ctr = 0.2 + 0.6 * hash22(cell + 1.0);
		float rad = 0.06 + 0.12 * hash12(cell + 2.0);
		float cluster = smoothstep(0.52, 0.68, fbm(p * 0.045 + 40.0));
		float spot = (1.0 - smoothstep(rad * 0.4, rad, length(f - ctr))) * step(0.8 - 0.12 * cluster, h0) * (0.12 + 0.88 * cluster);
		float pulse = 0.65 + 0.35 * sin(TIME * 1.4 + h0 * 40.0);
		vec3 spot_col = mix(col_glow.rgb, col_d.rgb, step(0.8, hash12(cell + 6.0)));
		emis += spot_col * spot * pulse * 1.6;
		c = mix(c, spot_col * 0.6, spot * 0.5);
		// halo suave ao redor dos grupos de pontos
		float glowfield = smoothstep(0.55, 0.85, fbm(p * 0.06 + 40.0));
		emis += col_glow.rgb * glowfield * 0.035;
		alb = c;
		rough = 0.8;
		spec = 0.3;
	} else {
		// LUNAR: regolito cinza com crateras
		float n1 = fbm(p * 0.05);
		vec3 c = mix(col_a.rgb, col_b.rgb, smoothstep(0.3, 0.7, n1));
		c = mix(c, col_c.rgb, smoothstep(0.6, 0.8, fbm(p * 0.11 + 5.0)) * 0.5);
		c *= 0.9 + 0.2 * fbm3(p * 0.9);
		vec2 c1 = craters(p * 0.045 + seed_offset, 0.45);
		vec2 c2 = craters(p * 0.11 + seed_offset * 1.7, 0.4);
		float shape = c1.x + c2.x * 0.5;
		c *= 1.0 + clamp(shape, -1.0, 1.0) * 0.16;
		c = mix(c, col_d.rgb, max(c1.y, c2.y * 0.7) * 0.25);
		alb = c;
		rough = 0.95;
		spec = 0.1;
	}

	// --- Normal procedural por diferenças finitas ---
	float e = 0.4;
	float h0n = hgt(p);
	float hx = hgt(p + vec2(e, 0.0));
	float hz = hgt(p + vec2(0.0, e));
	vec3 wn = normalize(vec3(-(hx - h0n) / e * bump_strength, 1.0, -(hz - h0n) / e * bump_strength));

	// --- Borda do mapa: vinheta fora da área jogável + linha de energia ---
	vec2 half_sz = map_size * 0.5;
	vec2 q = abs(wp - (map_min + half_sz)) - half_sz;
	float sd = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0);
	float outside = smoothstep(0.0, edge_fade, sd);
	float inner = 1.0 - smoothstep(-16.0, 0.0, sd);
	alb *= (1.0 - 0.22 * inner);
	alb = mix(alb, alb * vec3(0.22, 0.22, 0.25), outside);
	alb *= mix(1.0, 0.3, smoothstep(edge_fade, edge_fade + 55.0, sd));
	float line = exp(-(sd * sd) / 0.25);
	float halo_e = exp(-(sd * sd) / 10.24);
	float epulse = 0.7 + 0.3 * sin(TIME * 1.5 + (wp.x + wp.y) * 0.06);
	vec3 edge_emis = col_edge.rgb * (line * 1.5 + halo_e * 0.18) * epulse;

	// --- Névoa de guerra ---
	float f = 1.0;
	if (fog_enabled) {
		vec2 fuv = (wp - map_min) / map_size;
		f = texture(fog_texture, fuv).r;
	}
	float expl = smoothstep(0.12, 0.36, f);
	float vis = smoothstep(0.62, 0.95, f);
	vec3 lit = alb;
	float g = dot(lit, vec3(0.299, 0.587, 0.114));
	vec3 explored_c = mix(lit, vec3(g), 0.55) * 0.42;
	vec3 unexplored_c = fog_tint.rgb * 0.06 + lit * 0.025;
	vec3 fogc = mix(unexplored_c, explored_c, expl);
	alb = mix(fogc, lit, vis);
	float eg = mix(0.0, 0.2, expl);
	eg = mix(eg, 1.0, vis);
	emis = emis * eg + edge_emis * mix(0.4, 1.0, vis);

	ALBEDO = alb;
	ROUGHNESS = rough;
	SPECULAR = spec * mix(mix(0.0, 0.15, expl), 1.0, vis);
	EMISSION = emis;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
