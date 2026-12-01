shader_type spatial;
// Wimpern und Brauen (gemalte, stilisierte Formen auf eigenen UVs, siehe tools/blender/hb_face.py).
// Kanal R = Frauen-Variante, G = Männer-Variante; male mischt stufenlos.
render_mode blend_mix, depth_draw_never, cull_disabled, depth_prepass_alpha;

uniform vec3 tint : source_color = vec3(0.1, 0.07, 0.05);
uniform sampler2D tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform float opacity = 1.0;
uniform float male = 0.0;

void fragment() {
	vec4 t = texture(tex, UV);
	float a = mix(t.r, t.g, male);
	ALBEDO = tint;
	ALPHA = clamp(a * opacity, 0.0, 1.0);
	ROUGHNESS = 0.8;
	SPECULAR = 0.1;
}
