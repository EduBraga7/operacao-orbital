// Corpos sólidos pequenos (foguete, granada, cápsula, destroços): material iluminado com cor/emissão por instância.
// instance tint: rgb = cor. emis: rgb = cor emissiva, a = intensidade.
shader_type spatial;
render_mode cull_back, shadows_disabled;

instance uniform vec4 tint = vec4(0.5, 0.5, 0.5, 1.0);
instance uniform vec4 emis = vec4(0.0, 0.0, 0.0, 0.0);

void fragment() {
	ALBEDO = tint.rgb;
	ROUGHNESS = 0.55;
	METALLIC = 0.45;
	EMISSION = emis.rgb * emis.a;
}
