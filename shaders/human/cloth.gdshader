shader_type spatial;
// Stoff: CC0-Stofftextur (Poly Haven) als Helligkeits-Detail + Normal-/Rauheits-Map, Farbe frei wählbar,
// Muster per Shader (0 einfarbig, 1 Streifen, 2 Karo, 3 Punkte, 4 Camouflage). UV ist in Metern.
// Vertex-Farbe: R Abstand zum Saum (0..1 = 0..10 cm), G Teil (1 = Schuhsohle), B Bündchen/Schnürung.
render_mode blend_mix, depth_draw_opaque, cull_disabled;

uniform vec3 color_a : source_color = vec3(0.45, 0.5, 0.35);
uniform vec3 color_b : source_color = vec3(0.95, 0.93, 0.88);
uniform int pattern = 0;
uniform float pattern_scale = 1.0;
uniform sampler2D albedo_tex : hint_default_white, filter_linear_mipmap, repeat_enable; // als Helligkeits-Detail (sRGB-Rohwerte)
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float tiles_per_meter = 4.0;
uniform float tex_avg = 0.45;
uniform float tex_contrast = 1.0;
uniform float normal_strength = 1.0;
uniform float roughness_bias = 0.0;
uniform vec3 thread_color : source_color = vec3(0.85, 0.85, 0.82);
uniform float stitch = 1.0;
uniform float sheen = 0.25;
// Schuhe
uniform bool is_shoe = false;
uniform vec3 sole_color : source_color = vec3(0.95, 0.95, 0.93);
uniform vec3 lace_color : source_color = vec3(0.95, 0.95, 0.95);
uniform vec3 accent_color : source_color = vec3(0.75, 0.75, 0.75);
uniform vec3 outsole_color : source_color = vec3(0.35, 0.33, 0.32);

varying vec4 v_col;

void vertex() {
	v_col = COLOR;
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}

vec3 pattern_color(vec2 uv) {
	vec2 p = uv * pattern_scale;
	if (pattern == 1) {
		float s = smoothstep(0.48, 0.52, fract(p.x * 14.0)) * smoothstep(0.98, 0.94, fract(p.x * 14.0));
		return mix(color_a, color_b, s);
	} else if (pattern == 2) {
		float sx = step(0.5, fract(p.x * 9.0));
		float sy = step(0.5, fract(p.y * 9.0));
		return mix(color_a, color_b, (sx + sy) * 0.5);
	} else if (pattern == 3) {
		vec2 g = fract(p * 18.0 + vec2(0.5 * step(0.5, fract(p.y * 9.0)), 0.0)) - 0.5;
		return mix(color_a, color_b, smoothstep(0.24, 0.2, length(g)));
	} else if (pattern == 4) {
		float n1 = vnoise(p * 7.0 + 3.1) + 0.5 * vnoise(p * 15.0);
		float n2 = vnoise(p * 6.0 - 7.7) + 0.5 * vnoise(p * 13.0 + 1.0);
		vec3 c = color_a;
		c = mix(c, color_b, step(0.85, n1));
		c = mix(c, color_a * 0.55 + color_b * 0.2, step(0.9, n2));
		return c;
	}
	return color_a;
}

void fragment() {
	vec2 tuv = UV * tiles_per_meter;
	vec3 tex = texture(albedo_tex, tuv).rgb;
	float lum = dot(tex, vec3(0.3, 0.59, 0.11));
	float detail = clamp(1.0 + (lum / tex_avg - 1.0) * tex_contrast, 0.4, 1.6);
	vec3 base = pattern_color(UV) * detail;
	float rough = clamp(texture(rough_tex, tuv).r + roughness_bias, 0.25, 1.0);
	vec3 nm = texture(normal_tex, tuv).rgb;
	float nstr = normal_strength;
	if (is_shoe) {
		// Sohle (Gummi) mit Profilrille, Schnürung als Querstreifen
		float sole = step(0.5, v_col.g);
		float h = UV.y;                       // Höhe über dem Boden (m)
		float groove = smoothstep(0.0015, 0.0, abs(h - 0.018));
		vec3 sole_c = mix(outsole_color, sole_color, smoothstep(0.006, 0.009, h)) * (1.0 - 0.25 * groove);
		float laces_area = step(0.75, v_col.b);
		float bar = smoothstep(0.35, 0.45, fract(UV.x * 70.0)) * smoothstep(0.85, 0.75, fract(UV.x * 70.0));
		base = mix(base, base * 0.82, laces_area);                       // Zunge etwas dunkler
		base = mix(base, lace_color, laces_area * bar);                  // Schnürsenkel
		float heel = step(0.25, v_col.b) * (1.0 - laces_area);
		base = mix(base, accent_color, heel);
		base = mix(base, sole_c, sole);
		rough = mix(rough, 0.75, sole);
		nstr = mix(nstr, 0.15, sole);
	} else {
		// Bündchen/Kragen (Rippstrick) und Kanten etwas dunkler
		float rib = v_col.b;
		base *= 1.0 - rib * 0.08 * (0.5 + 0.5 * sin(UV.x * 900.0));
		// Steppnaht ~1.3 cm über dem Saum
		float d = v_col.r * 0.1;
		float line = smoothstep(0.0011, 0.0004, abs(d - 0.013)) * step(0.45, fract(UV.x * 140.0 + UV.y * 140.0));
		base = mix(base, thread_color, line * stitch * 0.9);
		// Saumkante leicht dunkler (Umschlag)
		base *= 1.0 - 0.12 * smoothstep(0.006, 0.0, d);
	}
	if (!FRONT_FACING) {
		base *= 0.55;
	}
	ALBEDO = base;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = nstr;
	// Stoff-Schimmer an den Rändern (Samt-Effekt)
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	EMISSION = base * pow(1.0 - ndv, 3.0) * sheen * 0.15;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float wrapped = clamp((ndl + 0.3) / 1.3, 0.0, 1.0);
	DIFFUSE_LIGHT += wrapped * ATTENUATION * LIGHT_COLOR / PI;
	vec3 H = normalize(VIEW + LIGHT);
	float ndh = max(dot(NORMAL, H), 0.0);
	float shin = mix(60.0, 8.0, ROUGHNESS);
	SPECULAR_LIGHT += pow(ndh, shin) * (1.0 - ROUGHNESS) * 0.25 * clamp(ndl, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
}
