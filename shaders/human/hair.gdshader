shader_type spatial;
// Haar-Strähnen: Strähnen-Textur mit Alpha-Schnitt, Ansatz dunkler, Lagen-Verschattung,
// weiche Wrap-Beleuchtung und doppelter Kajiya-Kay-Glanz entlang der Strähnenrichtung.
// Vertex-Farbe: R Position entlang der Strähne, G Zufall je Strähne, B Lage (0 innen, 1 außen), A 0 = Kappe.
render_mode blend_mix, depth_draw_opaque, cull_disabled;

uniform vec3 hair_color : source_color = vec3(0.3, 0.18, 0.1);
uniform sampler2D strand_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float alpha_cut = 0.4;
uniform float root_dark = 0.35;
uniform float spec1 = 0.35;
uniform float spec2 = 0.25;

varying vec4 v_col;
varying vec3 v_strand;
varying float v_cap;

void vertex() {
	v_col = COLOR;
}

void fragment() {
	vec4 t = texture(strand_tex, UV);
	float cap = 1.0 - step(0.5, v_col.a);   // Haar-Kappe auf der Kopfhaut: Vertex-Alpha 0
	// Kappe: zum Rand hin ausgefranst (natürlicher Haaransatz)
	vec2 hp = floor(UV * vec2(900.0, 900.0));
	float n = fract(sin(dot(hp, vec2(12.9898, 78.233))) * 43758.5453);
	float cap_a = step(n * 0.85 + 0.1, v_col.r * 1.3);
	float a = mix(t.a, cap_a, cap);
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	float shade = mix(0.75, 1.12, t.r) * (0.9 + 0.2 * v_col.g);
	shade *= mix(1.0 - root_dark, 1.0, smoothstep(0.0, 0.35, v_col.r));
	shade *= mix(0.62, 1.0, v_col.b);
	shade = mix(shade, 0.7 + 0.25 * n, cap);
	ALBEDO = hair_color * shade;
	ROUGHNESS = 0.55;
	SPECULAR = 0.2;
	v_strand = normalize(BINORMAL);
	v_cap = cap;
	BACKLIGHT = hair_color * 0.25;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float wrapped = clamp((ndl + 0.55) / 1.55, 0.0, 1.0);
	DIFFUSE_LIGHT += wrapped * ATTENUATION * LIGHT_COLOR / PI;
	vec3 T = v_strand;
	vec3 H = normalize(VIEW + LIGHT);
	vec3 T1 = normalize(T + NORMAL * 0.08);
	vec3 T2 = normalize(T - NORMAL * 0.12);
	float th1 = dot(T1, H);
	float th2 = dot(T2, H);
	float s1 = pow(sqrt(max(1.0 - th1 * th1, 0.0)), 90.0);
	float s2 = pow(sqrt(max(1.0 - th2 * th2, 0.0)), 22.0);
	vec3 spec = (vec3(s1) * spec1 + ALBEDO * 1.8 * s2 * spec2) * (1.0 - v_cap);
	SPECULAR_LIGHT += spec * clamp(ndl * 0.8 + 0.2, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
}
