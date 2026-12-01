shader_type spatial;
// Brauen und Wimpern (CC0-MakeHuman-Alpha-Texturen), Farbe frei wählbar, weich überblendet.
render_mode blend_mix, depth_draw_never, cull_disabled, depth_prepass_alpha;

uniform vec3 tint : source_color = vec3(0.1, 0.07, 0.05);
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float opacity = 1.0;

void fragment() {
	vec4 t = texture(tex, UV);
	ALBEDO = tint * mix(0.8, 1.1, dot(t.rgb, vec3(0.33)));
	ALPHA = t.a * opacity;
	ROUGHNESS = 0.7;
	SPECULAR = 0.15;
}
