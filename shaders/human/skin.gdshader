shader_type spatial;
// Haut für die neuen Figuren: stufenloser Hautton, Detail-/Rötungstextur (aus CC0-MakeHuman-Haut),
// weiche Beleuchtung mit Subsurface-Näherung (Wrap-Diffuse + rötlicher Übergang), GGX-Glanz.
// Vertex-Farbe: R Wangenröte, G Lippen, B Sommersprossen-Bereich, A Bitmaske "von Kleidung verdeckt".
render_mode blend_mix, depth_draw_opaque, cull_disabled;

uniform vec3 skin_tone : source_color = vec3(0.86, 0.66, 0.53);
uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform float detail_strength = 0.75;
uniform float normal_strength = 0.35;
uniform vec3 lip_tint : source_color = vec3(0.72, 0.36, 0.38);
uniform float lip_amount = 0.35;
uniform float lip_strength = 0.8;
uniform float blush = 0.35;
uniform float freckles = 0.0;
uniform float stubble = 0.0;
uniform vec3 stubble_color : source_color = vec3(0.1, 0.07, 0.05);
uniform float roughness = 0.52;
uniform float wrap = 0.5;
uniform vec3 scatter_color : source_color = vec3(0.95, 0.35, 0.22);
uniform int hide_mask = 0;

varying float v_hidden;
varying vec4 v_col;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	int bits = int(round(COLOR.a * 15.0));
	v_hidden = ((bits & hide_mask) != 0) ? 1.0 : 0.0;
	v_col = COLOR;
}

void fragment() {
	if (v_hidden > 0.5) {
		discard;
	}
	vec4 d = texture(detail_tex, UV);
	float det = 1.0 + (d.r - 0.5) * 2.0 * detail_strength;
	float red = clamp((d.g - 0.5) * 2.0, -1.0, 1.0);
	vec3 base = skin_tone * det;
	vec3 flushed = base * vec3(1.06, 0.80, 0.78);
	base = mix(base, flushed, clamp(red * 0.9, 0.0, 1.0));
	base = mix(base, base * vec3(1.07, 0.84, 0.84), v_col.r * blush);
	// Lippen: natürliche Lippenfarbe aus dem Hautton, optional getönt
	vec3 lip_nat = base * vec3(0.95, 0.70, 0.70);
	base = mix(base, mix(lip_nat, lip_tint * det, lip_amount), v_col.g * lip_strength);
	// Sommersprossen: kleine unregelmäßige Punkte im Nasen-/Wangenbereich
	if (freckles > 0.0) {
		vec2 g = UV * 420.0;
		vec2 cell = floor(g);
		float h = hash21(cell);
		vec2 f = fract(g) - 0.5 - (vec2(hash21(cell + 7.1), hash21(cell + 3.3)) - 0.5) * 0.5;
		float r = 0.18 + 0.2 * hash21(cell + 1.7);
		float dot_ = smoothstep(r, r * 0.4, length(f)) * step(1.0 - 0.5 * freckles * v_col.b, h);
		base = mix(base, base * vec3(0.78, 0.62, 0.52), dot_ * 0.6);
	}
	// Bartschatten/Stoppeln (Maske im B-Kanal der Detailtextur)
	if (stubble > 0.0) {
		float bm = clamp((d.b - 0.0) * 1.0, 0.0, 1.0);
		vec2 sg = UV * 2600.0;
		float hs = hash21(floor(sg));
		float hair_dot = smoothstep(0.55, 0.95, hs) * 0.6 + 0.4;
		float s_amt = bm * stubble * hair_dot;
		base = mix(base, mix(base * 0.62, stubble_color, 0.35), clamp(s_amt, 0.0, 0.85));
	}
	if (!FRONT_FACING) {
		// Innenseite (z. B. Mundhöhle): dunkel, nicht wie Haut beleuchtet
		ALBEDO = vec3(0.10, 0.03, 0.03);
		ROUGHNESS = 0.9;
		SPECULAR = 0.0;
	} else {
		ALBEDO = base;
		ROUGHNESS = roughness - v_col.g * 0.18;
		SPECULAR = 0.35;
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_strength;
	}
	SSS_STRENGTH = 0.25;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lambert = clamp(ndl, 0.0, 1.0);
	float wrapped = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
	vec3 diff = vec3(lambert) + scatter_color * max(wrapped - lambert, 0.0) * 0.85;
	DIFFUSE_LIGHT += diff * ATTENUATION * LIGHT_COLOR / PI;
	// GGX-Glanz
	vec3 H = normalize(VIEW + LIGHT);
	float ndh = max(dot(NORMAL, H), 0.0);
	float ndv = max(dot(NORMAL, VIEW), 1e-3);
	float a = max(roughness * roughness, 0.02);
	float a2 = a * a;
	float dd = ndh * ndh * (a2 - 1.0) + 1.0;
	float D = a2 / (PI * dd * dd);
	float k = a * 0.5;
	float V = 0.25 / ((ndv * (1.0 - k) + k) * (lambert * (1.0 - k) + k));
	float F = 0.028 + 0.972 * pow(1.0 - max(dot(VIEW, H), 0.0), 5.0);
	SPECULAR_LIGHT += vec3(D * V * F * lambert) * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT * 0.35;
	// leichter Samt-Rand (Flaum)
	SPECULAR_LIGHT += pow(1.0 - ndv, 4.0) * wrapped * 0.05 * ATTENUATION * LIGHT_COLOR / PI;
}
