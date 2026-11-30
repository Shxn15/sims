// Asphalt mit Fahrbahnmarkierungen (Mittellinie gestrichelt, Randlinien, Zebrastreifen).
// UV.x = Abstand zur Mittellinie (m), UV.y = Strecke ab Straßenanfang (m)
// UV2.x = Strecke bis Straßenende (m, 999 = Kreuzungsfläche ohne Markierung), UV2.y = halbe Breite
// COLOR.r/g = Zebrastreifen am Anfang/Ende, COLOR.b = Stil * 0.5 (1 = Hauptstraße, 2 = Wohnstraße)
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 asphalt_color : source_color = vec3(0.30, 0.31, 0.34);
uniform vec3 paint_color : source_color = vec3(0.96, 0.96, 0.93);

varying vec3 wpos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
			mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

float band(float x, float lo, float hi) {
	float fw = max(fwidth(x), 1e-4);
	return smoothstep(lo - fw, lo + fw, x) * (1.0 - smoothstep(hi - fw, hi + fw, x));
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float n1 = vnoise(p * 0.12);
	float n2 = vnoise(p * 1.3 + 7.0);
	float n3 = vnoise(p * 7.0);
	vec3 col = asphalt_color * (0.88 + 0.14 * n1 + 0.06 * n2 + 0.05 * n3);
	float style = COLOR.b * 2.0;
	float paint = 0.0;
	if (UV2.x < 900.0 && style > 0.25) {
		float lat = UV.x;
		float s0 = UV.y;
		float s1 = UV2.x;
		float hw = UV2.y;
		// leicht hellere Fahrspuren (abgefahren)
		float track = band(abs(lat), hw * 0.28, hw * 0.42) + band(abs(lat), hw * 0.62, hw * 0.76);
		col *= 1.0 + 0.035 * track;
		bool cw_start = COLOR.r > 0.5 && s0 < 4.6;
		bool cw_end = COLOR.g > 0.5 && s1 < 4.6;
		if (cw_start || cw_end) {
			float s = cw_start ? s0 : s1;
			float inside = band(s, 1.0, 4.0) * band(abs(lat), -1.0, hw - 0.35);
			float zl = lat / 1.0 + 0.25;
			float zf = fract(zl);
			float fz = max(fwidth(zl), 1e-4);
			float stripe = smoothstep(0.0, fz, zf) * (1.0 - smoothstep(0.5 - fz, 0.5, zf));
			paint = max(paint, inside * stripe);
			// Haltelinie für die Spur, die auf die Kreuzung zufährt
			float stop_side = cw_start ? -1.0 : 1.0;
			paint = max(paint, band(s, 4.25, 4.55) * band(lat * stop_side, 0.15, hw - 0.3));
		} else {
			float ds = s0 / 6.0;
			float dash_f = fract(ds);
			float fwd = max(fwidth(ds), 1e-4);
			float dash = smoothstep(0.0, fwd, dash_f) * (1.0 - smoothstep(0.5 - fwd, 0.5, dash_f));
			paint = max(paint, band(lat, -0.07, 0.07) * dash);
			if (style < 1.5) {
				paint = max(paint, band(abs(lat), hw - 0.42, hw - 0.28));
			}
		}
		paint *= 0.86 + 0.14 * n3;
	}
	col = mix(col, paint_color, paint);
	ALBEDO = col;
	ROUGHNESS = mix(0.9, 0.72, paint);
	SPECULAR = 0.32;
}
