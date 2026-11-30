// Fensterglas (durchsichtig, von beiden Seiten sichtbar), leichte Spiegelung am Rand.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 tint : source_color = vec4(0.66, 0.82, 0.94, 0.26);

void fragment() {
	float facing = abs(dot(NORMAL, VIEW));
	float fres = pow(1.0 - clamp(facing, 0.0, 1.0), 3.0);
	ALBEDO = tint.rgb;
	ALPHA = clamp(tint.a + fres * 0.5, 0.0, 0.9);
	ROUGHNESS = 0.06;
	SPECULAR = 0.75;
}
