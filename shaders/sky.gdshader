// Stilisierter Cartoon-Himmel mit Tag/Nacht-Zyklus.
// Alle Farben/Richtungen werden pro Frame vom DayNightCycle-Skript gesetzt.
shader_type sky;

uniform vec3 sun_direction = vec3(0.3, 0.8, -0.5);
uniform vec3 moon_direction = vec3(-0.3, -0.8, 0.5);

uniform vec3 zenith_color : source_color = vec3(0.16, 0.42, 0.86);
uniform vec3 horizon_color : source_color = vec3(0.64, 0.82, 0.98);
uniform vec3 ground_color : source_color = vec3(0.36, 0.42, 0.40);
uniform vec3 glow_color : source_color = vec3(1.0, 0.55, 0.25);
uniform float glow_amount : hint_range(0.0, 1.0) = 0.0;

uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.85);
uniform float sun_energy = 1.0;
uniform float sun_size = 0.03;
uniform float moon_energy = 0.0;
uniform float moon_size = 0.04;
uniform float star_energy = 0.0;

uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.5;
uniform float cloud_opacity : hint_range(0.0, 1.0) = 0.9;
uniform vec3 cloud_light : source_color = vec3(1.0);
uniform vec3 cloud_shade : source_color = vec3(0.68, 0.74, 0.86);
uniform float cloud_time = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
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
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float y = dir.y;
	float yc = max(y, 0.0);

	// Grundverlauf Horizont -> Zenit
	float grad = clamp(pow(yc, 0.5) * 1.1, 0.0, 1.0);
	vec3 col = mix(horizon_color, zenith_color, grad);

	// Leuchten am Horizont in Richtung Sonne (Sonnenauf-/untergang)
	vec2 dir_h = normalize(dir.xz + vec2(1e-5));
	vec2 sun_h = normalize(sun_direction.xz + vec2(1e-5));
	// clamp: Rundungsfehler können sonst eine negative Basis für pow() liefern -> NaN
	float toward_sun = clamp(dot(dir_h, sun_h) * 0.5 + 0.5, 0.0, 1.0);
	float band = exp(-max(y + 0.02, 0.0) * 4.5);
	col = mix(col, glow_color, glow_amount * band * (0.2 + 0.8 * pow(toward_sun, 2.5)));

	// Halo um die Sonne
	float sd = dot(dir, sun_direction);
	float sdp = max(sd, 0.0);
	col += sun_color * (pow(sdp, 10.0) * 0.18 + pow(sdp, 120.0) * 0.5) * sun_energy;

	// Unter dem Horizont
	col = mix(col, ground_color, smoothstep(0.0, -0.12, y));

	// Sterne
	if (star_energy > 0.001 && y > -0.05 && !AT_CUBEMAP_PASS) {
		vec3 sp = dir * 260.0;
		vec3 cell = floor(sp);
		float h = hash13(cell);
		if (h > 0.952) {
			vec3 jitter = vec3(hash13(cell + 1.7), hash13(cell + 3.1), hash13(cell + 5.3)) - 0.5;
			float d = length(sp - (cell + 0.5 + jitter * 0.5));
			float twinkle = 0.6 + 0.4 * sin(cloud_time * 2.3 + h * 917.0);
			float bright = (h - 0.952) / 0.048;
			float s = smoothstep(0.42, 0.0, d) * twinkle * (0.25 + bright * bright * 1.75);
			col += vec3(0.85, 0.9, 1.0) * s * star_energy * smoothstep(-0.02, 0.3, y) * 2.4;
		}
	}

	// Mond
	if (moon_energy > 0.001) {
		float md = dot(dir, moon_direction);
		float mang = acos(clamp(md, -1.0, 1.0));
		vec3 mt = normalize(cross(moon_direction, vec3(0.0, 1.0, 0.0)) + vec3(1e-4));
		vec3 mb = cross(mt, moon_direction);
		vec2 mp = vec2(dot(dir, mt), dot(dir, mb)) / moon_size;
		float crater = vnoise(mp * 2.6 + 4.0) * 0.6 + vnoise(mp * 6.0 + 11.0) * 0.4;
		vec3 moon_col = vec3(0.92, 0.94, 1.0) * (0.72 + 0.4 * crater) * 2.4;
		float disc = smoothstep(moon_size, moon_size * 0.9, mang) * smoothstep(-0.03, 0.02, y);
		col = mix(col, moon_col, disc * clamp(moon_energy, 0.0, 1.0));
		col += vec3(0.55, 0.65, 1.0) * (pow(max(md, 0.0), 400.0) * 0.5 + pow(max(md, 0.0), 30.0) * 0.06) * moon_energy;
	}

	// Sonnenscheibe (HDR-hell, damit der Bloom greift)
	float sang = acos(clamp(sd, -1.0, 1.0));
	float sdisc = smoothstep(sun_size, sun_size * 0.82, sang) * smoothstep(-0.03, 0.01, y);
	col = mix(col, sun_color * 14.0, sdisc * clamp(sun_energy, 0.0, 1.0));

	// Wolken (flache Schicht, projiziert) – nicht in die Reflexions-Cubemap (spart Rechenzeit)
	if (y > 0.0 && !AT_CUBEMAP_PASS) {
		vec2 uv = dir.xz / (y * 0.85 + 0.12) * 0.5;
		vec2 wind = vec2(cloud_time * 0.010, cloud_time * 0.0045);
		float n_base = fbm(uv + wind);
		float n_detail = fbm(uv * 2.6 - wind * 1.7);
		float shape = n_base * 0.72 + n_detail * 0.28;
		float threshold = mix(0.72, 0.36, cloud_coverage);
		float c = smoothstep(threshold, threshold + 0.16, shape);
		vec2 to_sun = normalize(sun_direction.xz + vec2(1e-4)) * 0.07;
		float shape_s = fbm(uv + wind + to_sun) * 0.72 + n_detail * 0.28;
		float lit = clamp(0.6 + (shape - shape_s) * 5.0, 0.0, 1.0);
		vec3 ccol = mix(cloud_shade, cloud_light, lit);
		// Silberrand nahe der Sonne + Abendrot auf den Wolken
		ccol += sun_color * pow(sdp, 6.0) * 0.55 * sun_energy * (1.0 - c * 0.6);
		ccol = mix(ccol, glow_color * 1.15, glow_amount * 0.5 * band);
		float fade = smoothstep(0.0, 0.14, y);
		col = mix(col, ccol, c * fade * cloud_opacity);
	}

	// Schutz: ein einziger ungültiger Wert würde über die Radiance-Map die ganze Szene schwärzen
	col = max(col, vec3(0.0));
	if (any(isnan(col)) || any(isinf(col))) {
		col = horizon_color;
	}
	COLOR = col;
}
