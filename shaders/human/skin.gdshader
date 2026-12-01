shader_type spatial;
// Haut der neuen Figuren (Sims-ähnlich, glatt): stufenloser Hautton, gemalte weiche Schattierung
// (gebackene Umgebungsverdeckung + Krümmung), glatte Lippenform mit Kante und Glanzlicht, Wangenröte,
// Sommersprossen, Bartschatten. Beleuchtung: Wrap-Diffuse mit warmem Übergang (Subsurface-Näherung).
// skin_detail.png: R Schattierung (0.5 neutral), G Lippen-Abstandsfeld (0.5 = Kante), B Bart, A Lippenglanz.
// Vertex-Farbe: R Wangenröte, B Sommersprossen-Bereich, A Bitmaske "von Kleidung verdeckt".
render_mode blend_mix, depth_draw_opaque, cull_disabled;

uniform vec3 skin_tone : source_color = vec3(0.93, 0.74, 0.62);
uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform float shade_strength = 0.9;
uniform vec3 shadow_tint : source_color = vec3(0.86, 0.62, 0.58);
uniform vec3 lip_tint : source_color = vec3(0.8, 0.42, 0.42);
uniform float lip_amount = 0.25;
uniform float lip_strength = 0.8;
uniform float lip_gloss = 1.0;
uniform float blush = 0.35;
uniform float freckles = 0.0;
uniform float stubble = 0.0;
uniform vec3 stubble_color : source_color = vec3(0.1, 0.07, 0.05);
uniform float roughness = 0.55;
uniform float wrap = 0.5;
uniform vec3 scatter_color : source_color = vec3(0.95, 0.4, 0.3);
uniform int hide_mask = 0;

varying float v_hidden;
varying vec4 v_col;
varying float v_lip;
varying float v_gloss;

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
	float sh = (d.r - 0.5) * 2.0;
	vec3 base = skin_tone;
	// gemalte Schattierung: Vertiefungen wärmer/rötlicher, Wölbungen etwas heller
	base *= mix(vec3(1.0), shadow_tint, clamp(-sh * shade_strength, 0.0, 1.0));
	base *= 1.0 + max(sh, 0.0) * 0.3;
	base = mix(base, base * vec3(1.05, 0.83, 0.83), v_col.r * blush);
	// Sommersprossen
	if (freckles > 0.0) {
		vec2 g = UV * 420.0;
		vec2 cell = floor(g);
		float h = hash21(cell);
		vec2 f = fract(g) - 0.5 - (vec2(hash21(cell + 7.1), hash21(cell + 3.3)) - 0.5) * 0.5;
		float r = 0.18 + 0.2 * hash21(cell + 1.7);
		float dot_ = smoothstep(r, r * 0.4, length(f)) * step(1.0 - 0.5 * freckles * v_col.b, h);
		base = mix(base, base * vec3(0.8, 0.65, 0.56), dot_ * 0.5);
	}
	// Bartschatten
	if (stubble > 0.0) {
		float hs = hash21(floor(UV * 2600.0));
		float s_amt = d.b * stubble * (smoothstep(0.55, 0.95, hs) * 0.5 + 0.5);
		base = mix(base, mix(base * 0.65, stubble_color, 0.35), clamp(s_amt, 0.0, 0.8));
	}
	// Lippen: glatte Form, leicht dunklere Kante, Glanzlicht auf der Unterlippe
	float lip = smoothstep(0.44, 0.6, d.g);
	float edge = 1.0 - smoothstep(0.0, 0.09, abs(d.g - 0.5));
	vec3 lip_c = mix(skin_tone * vec3(0.9, 0.64, 0.62), lip_tint, lip_amount);
	lip_c *= mix(vec3(1.0), shadow_tint, clamp(-sh * 0.6, 0.0, 1.0));
	lip_c *= 1.0 - edge * 0.16;
	base = mix(base, lip_c, lip * lip_strength);
	float gl = (d.a - 0.5) * 2.0;
	base = mix(base, base * 1.18 + vec3(0.03), max(gl, 0.0) * lip * 0.5 * lip_gloss);
	base *= 1.0 + min(gl, 0.0) * 0.35 * lip;
	v_lip = lip;
	v_gloss = max(gl, 0.0) * lip * lip_gloss;
	if (!FRONT_FACING) {
		ALBEDO = vec3(0.10, 0.03, 0.03);   // Mundhöhle
		ROUGHNESS = 0.9;
		SPECULAR = 0.0;
	} else {
		ALBEDO = base;
		ROUGHNESS = mix(roughness, mix(0.5, 0.32, lip_gloss), lip);
		SPECULAR = 0.35;
	}
	SSS_STRENGTH = 0.2;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lambert = clamp(ndl, 0.0, 1.0);
	float wrapped = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
	vec3 diff = vec3(lambert) + scatter_color * max(wrapped - lambert, 0.0) * 0.9;
	DIFFUSE_LIGHT += diff * ATTENUATION * LIGHT_COLOR / PI;
	vec3 H = normalize(VIEW + LIGHT);
	float ndh = max(dot(NORMAL, H), 0.0);
	float ndv = max(dot(NORMAL, VIEW), 1e-3);
	float rough = mix(roughness, 0.3, v_lip);
	float a = max(rough * rough, 0.02);
	float a2 = a * a;
	float dd = ndh * ndh * (a2 - 1.0) + 1.0;
	float D = a2 / (PI * dd * dd);
	float k = a * 0.5;
	float V = 0.25 / ((ndv * (1.0 - k) + k) * (lambert * (1.0 - k) + k));
	float F = 0.028 + 0.972 * pow(1.0 - max(dot(VIEW, H), 0.0), 5.0);
	float amount = 0.25 + 0.15 * v_lip + 0.45 * v_gloss;
	SPECULAR_LIGHT += vec3(D * V * F * lambert) * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT * amount;
	SPECULAR_LIGHT += pow(1.0 - ndv, 4.0) * wrapped * 0.04 * ATTENUATION * LIGHT_COLOR / PI;
}
